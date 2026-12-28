import Foundation

enum ReleaseLookupError: Error {
    case invalidResponse, tooLarge
}

/// Compare complete SemVer numbers, including numeric prerelease identifiers, without integer overflow.
struct ReleaseVersion: Comparable {
    private let core: [String]
    private let prerelease: [String]
    var isPrerelease: Bool { !prerelease.isEmpty }

    init?(_ text: String) {
        let version = text.hasPrefix("v") ? text.dropFirst() : text[...]
        let parts = version.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
        guard let base = parts.first, !base.isEmpty, version.utf8.count <= 128 else { return nil }
        if parts.count == 2, Self.identifiers(parts[1], prerelease: false) == nil { return nil }
        let release = base.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let numbers = release[0].split(separator: ".", omittingEmptySubsequences: false)
        guard numbers.count == 3, numbers.allSatisfy({ Self.number($0) }) else { return nil }
        core = numbers.map(String.init)
        if release.count == 2 {
            guard let identifiers = Self.identifiers(release[1], prerelease: true) else { return nil }
            self.prerelease = identifiers
        } else {
            self.prerelease = []
        }
    }

    private static func number(_ text: Substring) -> Bool {
        !text.isEmpty && (text.count == 1 || text.first != "0") && text.utf8.allSatisfy { (48...57).contains($0) }
    }

    private static func identifiers(_ text: Substring, prerelease: Bool) -> [String]? {
        let words = text.split(separator: ".", omittingEmptySubsequences: false)
        guard !words.isEmpty, words.allSatisfy({ word in
            guard !word.isEmpty, word.utf8.allSatisfy({ byte in
                byte == 45 || (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte)
            }) else { return false }
            if prerelease && word.utf8.allSatisfy({ (48...57).contains($0) }) { return number(word) }
            return true
        }) else { return nil }
        return words.map(String.init)
    }

    private static func smallerNumber(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.count == rhs.utf8.count ? lhs < rhs : lhs.utf8.count < rhs.utf8.count
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        for (a, b) in zip(lhs.core, rhs.core) where a != b { return smallerNumber(a, b) }
        if lhs.prerelease.isEmpty || rhs.prerelease.isEmpty {
            return !lhs.prerelease.isEmpty && rhs.prerelease.isEmpty
        }
        for (a, b) in zip(lhs.prerelease, rhs.prerelease) where a != b {
            let aNumeric = a.utf8.allSatisfy { (48...57).contains($0) }
            let bNumeric = b.utf8.allSatisfy { (48...57).contains($0) }
            if aNumeric != bNumeric { return aNumeric }
            return aNumeric ? smallerNumber(a, b) : a < b
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}

enum ReleaseLookup {
    static let latestPage = URL(string: "https://github.com/spongege/wickwatch/releases/latest")!
    private static let releases = "https://github.com/spongege/wickwatch/releases/tag/"
    private static let metadata = URL(string: "https://api.github.com/repos/spongege/wickwatch/releases/latest")!
    private static let limit = 512 * 1024

    // Build browser destinations from a strictly validated tag. Metadata cannot supply a host, path or credentials.
    static func page(for tag: String) -> URL? {
        guard ReleaseVersion(tag) != nil else { return nil }
        return URL(string: releases + tag)
    }

    private struct Metadata: Decodable {
        var tag_name: String
        var html_url: String
        var draft: Bool
        var prerelease: Bool
    }

    static func decode(_ data: Data) throws -> String {
        guard data.count <= limit else { throw ReleaseLookupError.tooLarge }
        let value = try JSONDecoder().decode(Metadata.self, from: data)
        guard !value.draft, !value.prerelease, let version = ReleaseVersion(value.tag_name), !version.isPrerelease,
              let expected = page(for: value.tag_name),
              expected.absoluteString == value.html_url else { throw ReleaseLookupError.invalidResponse }
        return value.tag_name
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static func latest() async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 15
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: metadata)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Wickwatch release check", forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == metadata else {
            throw ReleaseLookupError.invalidResponse
        }
        guard response.expectedContentLength <= Int64(limit) else { throw ReleaseLookupError.tooLarge }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw ReleaseLookupError.tooLarge }
            data.append(byte)
        }
        return try decode(data)
    }
}
