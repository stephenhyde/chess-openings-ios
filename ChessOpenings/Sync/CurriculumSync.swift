import Foundation

/// Downloads the curriculum when the server has a newer version and caches it on disk.
/// The cached copy is used from the next launch, so content never changes mid-session.
enum CurriculumSync {
    static var cacheURL: URL { URL.applicationSupportDirectory.appending(path: "curriculum.json") }
    private static let etagKey = "curriculum.etag"

    static func refresh(api: APIClient = .shared) async {
        guard api.isConfigured else { return }
        let hasCache = FileManager.default.fileExists(atPath: cacheURL.path)
        var headers: [String: String] = [:]
        if hasCache, let etag = UserDefaults.standard.string(forKey: etagKey) { headers["If-None-Match"] = etag }
        guard let (data, response) = try? await api.raw("GET", "v1/curriculum", authorized: false, headers: headers),
              response.statusCode == 200,
              (try? api.decode(ServerCurriculum.self, from: data)) != nil else { return }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: cacheURL, options: .atomic)
        if let etag = response.value(forHTTPHeaderField: "ETag") { UserDefaults.standard.set(etag, forKey: etagKey) }
    }
}

/// The curriculum as `GET /v1/curriculum` returns it.
struct ServerCurriculum: Decodable {
    struct ServerUnit: Decodable {
        struct ServerLesson: Decodable {
            let id: String
            let title: String
            let piece: String
            let review: Bool
            let openingIds: [String]
        }
        let id: String
        let number: Int
        let title: String
        let subtitle: String?
        var color: String? = nil
        let lessons: [ServerLesson]
    }
    struct ServerOpening: Decodable {
        let id: String
        let eco: String
        let lichessName: String
        let title: String
        let moves: [String]
        let idea: String
        var walk: [String]? = nil
        var steps: [WhyStep]? = nil
        var plans: Plans? = nil
        var transpositions: [Transposition]? = nil
        var whyDraft: Bool? = nil
    }

    let version: Int
    let units: [ServerUnit]
    let openings: [ServerOpening]
}
