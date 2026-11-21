import FirebaseAuth
import FirebaseCore
import Foundation
import GoogleSignIn
import Observation
import UIKit

/// The signed-in account, plus the queue of finished attempts waiting to reach the server.
/// Lessons never wait on the network: attempts are queued on disk and uploaded when possible.
@MainActor
@Observable
final class AccountStore {
    private(set) var user: APIUser?
    private(set) var pending: [AttemptPayload] = []
    /// The server's review queue; used instead of the on-device schedule while signed in.
    private(set) var dueReviews: [ReviewsResponse.Due] = []
    private(set) var isSyncing = false
    var lastError: String?

    private let api: APIClient
    private let progress: ProgressStore
    private let defaults: UserDefaults
    private static let userKey = "account.user.v1"

    init(progress: ProgressStore, api: APIClient = .shared, defaults: UserDefaults = .standard) {
        self.progress = progress
        self.api = api
        self.defaults = defaults
        if TokenStore.token != nil, let data = defaults.data(forKey: Self.userKey) {
            user = try? JSONDecoder().decode(APIUser.self, from: data)
        }
        pending = Self.loadPending()
    }

    var isSignedIn: Bool { user != nil }

    /// Openings due for review, most overdue first: the server's queue when signed in, else the device's.
    func dueOpeningIDs() -> [String] {
        isSignedIn ? dueReviews.map(\.openingId) : progress.dueOpeningIDs
    }
    var canSignIn: Bool { api.isConfigured && FirebaseSetup.isConfigured }
    var canSignInWithGoogle: Bool { canSignIn && FirebaseSetup.googleClientID != nil }

    // MARK: Sign-in

    /// Apple sign-in goes through Firebase Auth; our API then trusts the Firebase ID token.
    func signInWithApple(identityToken: String, rawNonce: String, fullName: PersonNameComponents?) async {
        let credential = OAuthProvider.appleCredential(withIDToken: identityToken, rawNonce: rawNonce, fullName: fullName)
        await signInWithFirebase(credential)
    }

    func signInWithGoogle() async {
        guard let clientID = FirebaseSetup.googleClientID, let presenter = Self.topViewController() else { return }
        lastError = nil
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            guard let idToken = result.user.idToken?.tokenString else { return }
            let credential = GoogleAuthProvider.credential(withIDToken: idToken,
                                                           accessToken: result.user.accessToken.tokenString)
            await signInWithFirebase(credential)
        } catch let error as GIDSignInError where error.code == .canceled {
            return
        } catch {
            lastError = "Google sign-in didn't finish. Try again."
        }
    }

    private func signInWithFirebase(_ credential: AuthCredential) async {
        lastError = nil
        do {
            let result = try await Auth.auth().signIn(with: credential)
            let idToken = try await result.user.getIDToken()
            await signIn(path: "v1/auth/firebase", extra: ["id_token": idToken])
        } catch {
            lastError = "Couldn't sign in. Check your connection and try again."
        }
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    /// Debug builds only, against a local server: signs in without Apple.
    func devSignIn(subject: String = "simulator") async {
        await signIn(path: "v1/auth/dev", extra: ["subject": subject])
    }

    private func signIn(path: String, extra: [String: String]) async {
        struct Body: Encodable {
            let fields: [String: String]
            let timeZone: String
            let device: DeviceInfo
            let guestAttempts: [AttemptPayload]

            enum CodingKeys: String, CodingKey { case timeZone, device, guestAttempts }
            struct Key: CodingKey {
                var stringValue: String
                var intValue: Int? { nil }
                init(stringValue: String) { self.stringValue = stringValue }
                init?(intValue: Int) { nil }
            }

            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: CodingKeys.self)
                try c.encode(timeZone, forKey: .timeZone)
                try c.encode(device, forKey: .device)
                try c.encode(guestAttempts, forKey: .guestAttempts)
                var extra = encoder.container(keyedBy: Key.self)
                for (k, v) in fields { try extra.encode(v, forKey: Key(stringValue: k)) }
            }
        }

        lastError = nil
        let guest = Array(pending.prefix(50))
        do {
            let response: AuthResponse = try await api.send("POST", path, body: Body(
                fields: extra, timeZone: TimeZone.current.identifier, device: .current, guestAttempts: guest),
                authorized: false)
            TokenStore.token = response.token
            setUser(response.user)
            removePending(ids: Set(guest.map(\.id)))
            if pending.isEmpty { progress.apply(server: response.progress) }
            await sync()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func signOut() async {
        if isSignedIn { try? await api.sendNoContent("DELETE", "v1/sessions/current") }
        if FirebaseSetup.isConfigured { try? Auth.auth().signOut() }
        GIDSignIn.sharedInstance.signOut()
        TokenStore.token = nil
        setUser(nil)
        dueReviews = []
    }

    func changeUsername(_ name: String) async -> String? {
        struct Body: Encodable { let username: String }
        struct Reply: Decodable { let user: APIUser }
        do {
            let reply: Reply = try await api.send("PATCH", "v1/me", body: Body(username: name))
            setUser(reply.user)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func setUser(_ newUser: APIUser?) {
        user = newUser
        if let newUser, let data = try? JSONEncoder().encode(newUser) {
            defaults.set(data, forKey: Self.userKey)
        } else {
            defaults.removeObject(forKey: Self.userKey)
        }
    }

    // MARK: Attempts

    func enqueue(_ attempt: AttemptPayload) {
        guard api.isConfigured else { return }
        pending.append(attempt)
        savePending()
        Task { await sync() }
    }

    /// Uploads queued attempts, then adopts the server's progress and review queue.
    func sync() async {
        guard isSignedIn, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            while !pending.isEmpty {
                let batch = Array(pending.prefix(50))
                struct Body: Encodable { let attempts: [AttemptPayload] }
                let reply: AttemptsResponse = try await api.send("POST", "v1/attempts", body: Body(attempts: batch))
                // Rejected attempts would fail forever, so they leave the queue too.
                removePending(ids: Set(reply.accepted + reply.duplicates + reply.rejected.map(\.id)))
                if pending.isEmpty { progress.apply(server: reply.progress) }
            }
            if pending.isEmpty {
                let snapshot: ServerProgress = try await api.send("GET", "v1/progress")
                progress.apply(server: snapshot)
            }
            let reviews: ReviewsResponse = try await api.send("GET", "v1/review?limit=20")
            dueReviews = reviews.reviews
        } catch let error as APIError where error.isUnauthorized {
            TokenStore.token = nil
            setUser(nil)
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func removePending(ids: Set<String>) {
        pending.removeAll { ids.contains($0.id) }
        savePending()
    }

    private static var pendingURL: URL {
        URL.applicationSupportDirectory.appending(path: "pending-attempts.json")
    }

    private static func loadPending() -> [AttemptPayload] {
        guard let data = try? Data(contentsOf: pendingURL) else { return [] }
        return (try? JSONDecoder().decode([AttemptPayload].self, from: data)) ?? []
    }

    private func savePending() {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(pending) { try? data.write(to: Self.pendingURL, options: .atomic) }
    }
}
