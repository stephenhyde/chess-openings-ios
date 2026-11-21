import Foundation

struct APIError: LocalizedError {
    let status: Int
    let code: String
    let message: String

    var errorDescription: String? { message }
    var isUnauthorized: Bool { status == 401 }
}

/// Whether this build talks to the Rails API at all. Set by the `BACKEND_ENABLED` build setting
/// (Info.plist key `BackendEnabled`). v1 ships with it off: lessons come from the bundled
/// Openings.json and progress, streak and the review schedule live only on the device.
/// Flip it to YES to bring back sign-in, server progress and curriculum downloads.
enum Backend {
    static var isEnabled: Bool {
        (Bundle.main.object(forInfoDictionaryKey: "BackendEnabled") as? String)?.uppercased() == "YES"
    }
}

/// Talks to the Rails API. The base URL comes from the `APIBaseURL` Info.plist key (set per build
/// configuration); an empty value, or the backend switched off, means the app runs offline only.
final class APIClient {
    static let shared = APIClient()

    let baseURL: URL?
    private let urlSession: URLSession

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()

    init(baseURL: URL? = APIClient.configuredBaseURL, urlSession: URLSession = .shared) {
        self.baseURL = baseURL
        self.urlSession = urlSession
    }

    static var configuredBaseURL: URL? {
        guard Backend.isEnabled,
              let value = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String, !value.isEmpty else { return nil }
        return URL(string: value)
    }

    var isConfigured: Bool { baseURL != nil }

    func send<Response: Decodable>(_ method: String, _ path: String, body: (any Encodable)? = nil,
                                   authorized: Bool = true) async throws -> Response {
        let (data, _) = try await raw(method, path, body: body, authorized: authorized)
        return try decoder.decode(Response.self, from: data)
    }

    func sendNoContent(_ method: String, _ path: String, body: (any Encodable)? = nil) async throws {
        _ = try await raw(method, path, body: body, authorized: true)
    }

    /// Returns the body and response so callers can read headers such as ETag; a 304 comes back as-is.
    @discardableResult
    func raw(_ method: String, _ path: String, body: (any Encodable)? = nil, authorized: Bool,
             headers: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        guard let baseURL else { throw APIError(status: 0, code: "offline", message: "No server configured.") }
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw APIError(status: 0, code: "bad_path", message: "Bad request path.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        if authorized, let token = TokenStore.token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try encoder.encode(body)
        }

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError(status: 0, code: "bad_response", message: "Unexpected response.")
        }
        if (200..<300).contains(http.statusCode) || http.statusCode == 304 { return (data, http) }

        struct Envelope: Decodable { struct Body: Decodable { let code: String; let message: String }; let error: Body }
        let parsed = try? decoder.decode(Envelope.self, from: data)
        throw APIError(status: http.statusCode, code: parsed?.error.code ?? "http_\(http.statusCode)",
                       message: parsed?.error.message ?? "Something went wrong.")
    }

    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try decoder.decode(type, from: data)
    }

    static let userAgent: String = {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "ChessOpenings/\(version) (\(build); iOS \(ProcessInfo.processInfo.operatingSystemVersionString))"
    }()
}

struct Empty: Codable {}
