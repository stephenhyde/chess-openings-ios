import Foundation
import UIKit

struct APIUser: Codable, Equatable {
    let id: String
    let username: String
    let timeZone: String
    let attStatus: String
    let providers: [String]
}

struct ServerProgress: Codable, Equatable {
    let xpTotal: Int
    let rank: String
    let nextRankXp: Int?
    let currentStreak: Int
    let longestStreak: Int
    let practicedToday: Bool
    let lastActiveDate: String?
    let streakFreezes: Int
    let completedLessons: [String: Int]
    let openingsLearned: Int
    let reviewsDue: Int
}

struct AuthResponse: Decodable {
    let token: String
    let user: APIUser
    let newUser: Bool
    let progress: ServerProgress
}

/// One finished lesson or review session, as the server stores it.
struct AttemptPayload: Codable, Identifiable, Equatable {
    struct Result: Codable, Equatable {
        let openingId: String
        let quizType: String
        let correctFirstTry: Bool
        let mistakes: Int
    }

    let id: String
    let kind: String
    let lessonId: String?
    let startedAt: String
    let completedAt: String
    let timeZone: String
    let appVersion: String
    let results: [Result]
}

struct AttemptsResponse: Decodable {
    struct Rejected: Decodable { let id: String; let reason: String }
    let accepted: [String]
    let duplicates: [String]
    let rejected: [Rejected]
    let progress: ServerProgress
}

struct ReviewsResponse: Decodable {
    struct Due: Decodable { let openingId: String; let box: Int; let dueOn: String }
    let reviews: [Due]
}

struct DeviceInfo: Codable {
    let model: String
    let osName: String
    let osVersion: String
    let appVersion: String
    let idfv: String?

    @MainActor static var current: DeviceInfo {
        var systemInfo = utsname()
        uname(&systemInfo)
        let model = withUnsafeBytes(of: &systemInfo.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "0") (\(info?["CFBundleVersion"] as? String ?? "0"))"
        return DeviceInfo(model: model, osName: UIDevice.current.systemName, osVersion: UIDevice.current.systemVersion,
                          appVersion: version, idfv: UIDevice.current.identifierForVendor?.uuidString)
    }
}

enum ISO8601 {
    static func string(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: date)
    }
}
