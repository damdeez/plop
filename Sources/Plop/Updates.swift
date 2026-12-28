import Foundation

/// Looks up the latest release on GitHub. This is the only thing in Plop that goes online,
/// and it only happens when someone asks for it. Nothing about the notes is sent.
enum Updates {
    enum Result: Equatable {
        case upToDate
        case available(version: String)
    }

    struct UnexpectedReply: LocalizedError {
        var errorDescription: String? { "GitHub didn't say what the latest version is. Try again later." }
    }

    static let page = URL(string: "https://github.com/damdeez/plop/releases/latest")!
    private static let latestRelease = URL(string: "https://api.github.com/repos/damdeez/plop/releases/latest")!

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static func check() async throws -> Result {
        // Ephemeral, so no cookies or cache are kept.
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let request = URLRequest(url: latestRelease, timeoutInterval: 15)
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UnexpectedReply() }
        return try result(from: data, currentVersion: currentVersion)
    }

    static func result(from data: Data, currentVersion: String) throws -> Result {
        struct Release: Decodable {
            let tag: String
            enum CodingKeys: String, CodingKey { case tag = "tag_name" }
        }
        guard let release = try? JSONDecoder().decode(Release.self, from: data),
            let latest = numbers(in: release.tag)
        else { throw UnexpectedReply() }
        let current = numbers(in: currentVersion) ?? []
        guard current.lexicographicallyPrecedes(latest) else { return .upToDate }
        return .available(version: latest.map(String.init).joined(separator: "."))
    }

    /// `v0.10.1` as `[0, 10, 1]`, so that 0.10 counts as newer than 0.9.
    private static func numbers(in version: String) -> [Int]? {
        let parts = version.trimmingPrefix("v").split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }
        return numbers.count == parts.count ? numbers : nil
    }
}
