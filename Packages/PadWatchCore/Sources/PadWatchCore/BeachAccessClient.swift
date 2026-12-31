import Foundation

public struct BeachAccessClient: Sendable {
    public static let cacheKey = "starbase.beach-road.v1"
    public static let freshTTL: TimeInterval = 5 * 60
    public static let pageURL = URLLiteral.make("https://starbase.texas.gov/beach-road-access")

    public var http: any HTTPFetching
    public var cache: any ResponseCaching
    public var pageURL: URL
    public var now: @Sendable () -> Date
    public var freshTTL: TimeInterval

    public init(
        http: any HTTPFetching,
        cache: any ResponseCaching,
        pageURL: URL = BeachAccessClient.pageURL,
        now: @escaping @Sendable () -> Date = { Date() },
        freshTTL: TimeInterval = BeachAccessClient.freshTTL
    ) {
        self.http = http
        self.cache = cache
        self.pageURL = pageURL
        self.now = now
        self.freshTTL = freshTTL
    }

    public func cached() -> FeedSnapshot<BeachAccess>? {
        RevalidatingLoader(cache: cache, now: now).cached(key: Self.cacheKey, ttl: freshTTL)
    }

    public func load(forceRevalidate: Bool = false) async -> FeedSnapshot<BeachAccess> {
        await RevalidatingLoader(cache: cache, now: now).load(
            key: Self.cacheKey,
            ttl: freshTTL,
            forceRevalidate: forceRevalidate
        ) {
            var request = URLRequest(url: pageURL)
            request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
            let (data, response) = try await http.data(for: request)
            let body = try HTTP.validate(response, data: data)
            let parsed = BeachAccessParser.parse(html: body)
            if parsed.isEmptyParse { throw FeedError.unparsed }
            return parsed
        }
    }
}

public enum BeachAccessParser {
    public static func parse(html data: Data) -> BeachAccess {
        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return BeachAccess(beach: .unknown, road: .unknown, headline: "")
        }
        let withoutScripts = strip(html, tag: "script")
        let withoutStyles = strip(withoutScripts, tag: "style")
        let text = collapse(decodeEntities(stripTags(withoutStyles)))
        return parse(text: text)
    }

    static func parse(text: String) -> BeachAccess {
        let lowered = text.lowercased()
        let beach: AccessState
        let headline: String
        if let match = beachStatusMatch(in: text) {
            beach = match.state
            headline = match.headline
        } else if lowered.contains("temporarily closing boca chica beach") {
            beach = .closed
            headline = "Boca Chica Beach is temporarily closed"
        } else {
            beach = .unknown
            headline = ""
        }

        let road = roadState(in: text)
        let windows = closureWindows(in: text)
        let detail = orderDetail(in: text)
        return BeachAccess(beach: beach, road: road, headline: headline, windows: windows, detail: detail)
    }

    /// Matches `Boca Chica Beach is [currently|now] open|closed`, preserving the
    /// original headline casing from the page.
    private static func beachStatusMatch(in text: String) -> (state: AccessState, headline: String)? {
        guard let expression = try? NSRegularExpression(
            pattern: #"boca chica beach is (?:currently |now )?(closed|open)"#,
            options: [.caseInsensitive]
        ) else {
            return nil
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = expression.firstMatch(in: text, range: nsRange),
              let fullRange = Range(match.range, in: text),
              match.numberOfRanges > 1,
              let statusRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        let status = text[statusRange].lowercased()
        let state: AccessState = status == "closed" ? .closed : .open
        let headline = String(text[fullRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (state, headline)
    }

    private static func roadState(in text: String) -> AccessState {
        let lowered = text.lowercased()
        guard let range = lowered.range(of: "road updates") else {
            if lowered.contains("no road delay") { return .open }
            return .unknown
        }
        let slice = lowered[range.upperBound...].prefix(600)
        let roadText = String(slice)
        if roadText.contains("no road delay") { return .open }
        if roadText.contains("highway 4") && roadText.contains("clos") { return .closed }
        if roadText.contains("road") && roadText.contains("clos") { return .closed }
        if roadText.contains("delay") { return .restricted }
        return .unknown
    }

    private static func closureWindows(in text: String) -> [String] {
        guard let expression = try? NSRegularExpression(pattern: "Primary:\\s*(.+?)(?=\\s+Primary:|\\s+Road Updates|$)", options: [.caseInsensitive]) else {
            return []
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return expression.matches(in: text, range: nsRange).compactMap { match in
            guard match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: text) else { return nil }
            let window = text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            return window.isEmpty ? nil : window
        }
    }

    private static func orderDetail(in text: String) -> String? {
        guard let expression = try? NSRegularExpression(pattern: "Order No\\.\\s*[A-Za-z0-9-]+", options: [.caseInsensitive]) else {
            return nil
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = expression.firstMatch(in: text, range: nsRange), let range = Range(match.range, in: text) else {
            return nil
        }
        return "City order \(text[range])"
    }

    private static func strip(_ html: String, tag: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: "<\(tag)\\b[^>]*>.*?</\(tag)>", options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return html
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        return expression.stringByReplacingMatches(in: html, range: range, withTemplate: " ")
    }

    private static func stripTags(_ html: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: "<[^>]+>", options: []) else { return html }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        return expression.stringByReplacingMatches(in: html, range: range, withTemplate: " ")
    }

    private static func decodeEntities(_ text: String) -> String {
        var result = text
        let named = [
            "&nbsp;": " ",
            "&quot;": "\"",
            "&apos;": "'",
            "&#x27;": "'",
            "&#39;": "'",
            "&lt;": "<",
            "&gt;": ">",
            "&amp;": "&"
        ]
        for (entity, value) in named {
            result = result.replacingOccurrences(of: entity, with: value)
        }
        return result
    }

    private static func collapse(_ text: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: "\\s+", options: []) else {
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return expression.stringByReplacingMatches(in: text, range: range, withTemplate: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
