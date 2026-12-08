import Foundation

/// A source that didn't answer, or answered with an error. `message` is English; the app
/// translates it like the web app translates server messages.
public struct SourceError: LocalizedError, Sendable, Equatable {
    public let message: String
    public let status: Int?

    public init(_ message: String, status: Int? = nil) {
        self.message = message
        self.status = status
    }

    public var errorDescription: String? { message }
}

enum HTTP {
    static let userAgent = "Tunes/1.0 (personal music player)"

    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpAdditionalHeaders = ["User-Agent": userAgent]
        config.requestCachePolicy = .useProtocolCachePolicy
        return URLSession(configuration: config)
    }()

    static func get<T: Decodable>(_ url: URL, as type: T.Type = T.self, timeout: TimeInterval = 12) async throws -> T {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw SourceError("\(url.host() ?? "The server") returned \(status)", status: status)
        }
        return try decoder.decode(T.self, from: data)
    }

    /// Every source answers in snake_case.
    static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }
}

/// encodeURIComponent: everything but letters, digits and `-_.!~*'()` is escaped,
/// so `&`, `+` and `=` inside a search can't break the query string.
func enc(_ s: String) -> String {
    s.addingPercentEncoding(withAllowedCharacters: uriComponent) ?? ""
}

private let uriComponent = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")

/// A URL from a string built here; the parts that come from outside are already escaped.
func url(_ s: String) -> URL {
    guard let u = URL(string: s) else { preconditionFailure("Bad URL built: \(s)") }
    return u
}

/// Links from the sources' own data are written by uploaders: only plain web addresses are
/// kept, never javascript: or data:.
func webURL(_ s: String?) -> String? {
    guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty,
          t.wholeMatch(of: /(?i)https?:\/\/\S+/) != nil else { return nil }
    return t
}

/// A year from a date string such as "2024-05-01T…".
func year(from date: String?) -> Int? {
    guard let date, date.count >= 4 else { return nil }
    return Int(date.prefix(4))
}
