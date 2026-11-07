import AuthenticationServices
import CryptoKit
import SwiftUI

/// Sign in with Apple, wired to the API. The raw nonce goes to the server; Apple signs its hash.
struct AppleSignInButton: View {
    @Environment(AccountStore.self) private var account
    @State private var nonce = ""

    var body: some View {
        SignInWithAppleButton(.continue) { request in
            nonce = Self.randomNonce()
            request.requestedScopes = [.fullName]
            request.nonce = Self.sha256(nonce)
        } onCompletion: { result in
            guard case .success(let auth) = result,
                  let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                if case .failure(let error) = result, (error as? ASAuthorizationError)?.code != .canceled {
                    account.lastError = "Sign in with Apple didn't finish. Try again."
                }
                return
            }
            Task { await account.signInWithApple(identityToken: token, rawNonce: nonce, fullName: credential.fullName) }
        }
        .signInWithAppleButtonStyle(.black)
        .frame(height: 50)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    static func randomNonce() -> String {
        (0..<32).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

struct GoogleSignInButton: View {
    @Environment(AccountStore.self) private var account

    var body: some View {
        Button {
            Task { await account.signInWithGoogle() }
        } label: {
            Text("Continue with Google")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 12).fill(.white))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.lineLip, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Shown once after the first lesson for players who haven't signed in.
struct SaveProgressSheet: View {
    @Environment(AccountStore.self) private var account
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "icloud.and.arrow.up")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Theme.blue)
            Text("Save your progress")
                .font(Theme.rounded(26, .bold))
                .foregroundStyle(Theme.ink)
            Text("Sign in to keep your XP and streak if you change phones or reinstall the app.")
                .font(Theme.rounded(16, .regular))
                .foregroundStyle(Theme.inkSoft)
            Spacer(minLength: 0)
            AppleSignInButton()
            if account.canSignInWithGoogle { GoogleSignInButton() }
            #if DEBUG
            Button("Dev sign-in (local server)") { Task { await account.devSignIn() } }
                .font(Theme.rounded(15, .medium))
                .frame(maxWidth: .infinity)
            #endif
            Button("Not now") { dismiss() }
                .font(Theme.rounded(16, .medium))
                .foregroundStyle(Theme.inkSoft)
                .frame(maxWidth: .infinity)
            if let error = account.lastError {
                Text(error).font(Theme.rounded(13, .regular)).foregroundStyle(Theme.red)
            }
        }
        .padding(24)
        .onChange(of: account.isSignedIn) { _, signedIn in if signedIn { dismiss() } }
    }
}

/// The account section of Settings.
struct AccountSection: View {
    @Environment(AccountStore.self) private var account
    @State private var editingName = false
    @State private var newName = ""
    @State private var nameError: String?

    var body: some View {
        Section {
            if let user = account.user {
                LabeledContent("Username", value: user.username)
                Button("Change username") {
                    newName = user.username
                    editingName = true
                }
                LabeledContent("Signed in with", value: user.providers.map { $0.capitalized }.joined(separator: ", "))
                if !account.pending.isEmpty {
                    LabeledContent("Waiting to sync", value: "\(account.pending.count)")
                }
                Button("Sign out", role: .destructive) { Task { await account.signOut() } }
            } else if account.canSignIn {
                AppleSignInButton()
                    .listRowInsets(EdgeInsets())
                if account.canSignInWithGoogle {
                    GoogleSignInButton()
                        .listRowInsets(EdgeInsets())
                }
                #if DEBUG
                Button("Dev sign-in (local server)") { Task { await account.devSignIn() } }
                #endif
            } else {
                Text("Sign-in isn't available in this build.").foregroundStyle(.secondary)
            }
            if let error = account.lastError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text("Account")
        } footer: {
            if !account.isSignedIn {
                Text("Signing in keeps your progress safe across devices and reinstalls.")
            }
        }
        .alert("Change username", isPresented: $editingName) {
            TextField("Username", text: $newName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Save") {
                Task { nameError = await account.changeUsername(newName) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("3 to 20 letters, numbers or underscores.")
        }
        .alert("Couldn't change username", isPresented: Binding(get: { nameError != nil }, set: { if !$0 { nameError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(nameError ?? "")
        }
    }
}
