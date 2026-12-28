import Foundation

public enum StreamProvider: String, Codable, Equatable, Sendable {
    case xBroadcast
    case publicPlaylist
    case nasaPlus
}

public enum StreamBadge: String, Codable, Equatable, Sendable {
    case live = "LIVE"
    case standby = "STANDBY"
}

public struct StreamSource: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String?
    public var provider: StreamProvider
    public var hlsURL: URL?
    public var standbyURL: URL?
    public var badge: StreamBadge
    /// Optional NASA+ program description used by the Home focus preview.
    public var description: String?

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        provider: StreamProvider,
        hlsURL: URL? = nil,
        standbyURL: URL? = nil,
        badge: StreamBadge,
        description: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.provider = provider
        self.hlsURL = hlsURL
        self.standbyURL = standbyURL
        self.badge = badge
        self.description = description
    }
}

public struct StreamCatalogEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var subtitle: String?
    public var provider: StreamProvider
    public var hlsURL: URL?
    public var replayOrStandbyURL: URL?
    public var mediaKey: String?
    public var initiallyLive: Bool
    /// Optional NASA+ schedule metadata. Older catalogs omit these keys.
    public var scheduledStartISO8601: String?
    public var scheduledEndISO8601: String?
    public var description: String?
    public var sourceURL: URL?

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        provider: StreamProvider,
        hlsURL: URL? = nil,
        replayOrStandbyURL: URL? = nil,
        mediaKey: String? = nil,
        initiallyLive: Bool = false,
        scheduledStartISO8601: String? = nil,
        scheduledEndISO8601: String? = nil,
        description: String? = nil,
        sourceURL: URL? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.provider = provider
        self.hlsURL = hlsURL
        self.replayOrStandbyURL = replayOrStandbyURL
        self.mediaKey = mediaKey
        self.initiallyLive = initiallyLive
        self.scheduledStartISO8601 = scheduledStartISO8601
        self.scheduledEndISO8601 = scheduledEndISO8601
        self.description = description
        self.sourceURL = sourceURL
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle)
        provider = try container.decode(StreamProvider.self, forKey: .provider)
        hlsURL = try container.decodeIfPresent(URL.self, forKey: .hlsURL)
        replayOrStandbyURL = try container.decodeIfPresent(URL.self, forKey: .replayOrStandbyURL)
        mediaKey = try container.decodeIfPresent(String.self, forKey: .mediaKey)
        initiallyLive = try container.decodeIfPresent(Bool.self, forKey: .initiallyLive) ?? false
        scheduledStartISO8601 = try container.decodeIfPresent(String.self, forKey: .scheduledStartISO8601)
        scheduledEndISO8601 = try container.decodeIfPresent(String.self, forKey: .scheduledEndISO8601)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        sourceURL = try container.decodeIfPresent(URL.self, forKey: .sourceURL)
    }
}

public enum StreamURLPolicy {
    public static func directHLS(_ url: URL?) -> URL? {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "https" else { return nil }
        let host = url.host?.lowercased() ?? ""
        let blocked = ["youtube.com", "youtu.be", "youtube-nocookie.com", "m.youtube.com"]
        if blocked.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
            return nil
        }
        return url
    }

    /// Direct HTTPS HLS only. Rejects YouTube, insecure HTTP, and non-playlist URLs.
    public static func discoveredHLS(_ url: URL?) -> URL? {
        guard let allowed = directHLS(url) else { return nil }
        let path = allowed.path.lowercased()
        let absolute = allowed.absoluteString.lowercased()
        guard path.contains(".m3u8") || absolute.contains(".m3u8") else { return nil }
        return allowed
    }

    public static func discoveredHLS(from string: String?) -> URL? {
        guard let string else { return nil }
        return discoveredHLS(URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)))
    }
}

public enum WebcastLink {
    private static let broadcastPattern = try! NSRegularExpression(
        pattern: #"(?:https?://)?(?:www\.)?(?:x|twitter)\.com/i/broadcasts/([A-Za-z0-9]+)"#,
        options: [.caseInsensitive]
    )
    private static let hlsPattern = try! NSRegularExpression(
        pattern: #"https://[^\s"'<>\\]+?\.m3u8(?:\?[^\s"'<>\\]*)?"#,
        options: [.caseInsensitive]
    )

    public static func broadcastID(from raw: String?) -> String? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = broadcastPattern.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let idRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        let identifier = String(text[idRange])
        return identifier.isEmpty ? nil : identifier
    }

    public static func scan(_ text: String) -> (hlsURL: URL?, broadcastID: String?) {
        (firstHLS(in: text), firstBroadcastID(in: text))
    }

    public static func firstHLS(in text: String) -> URL? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = hlsPattern.matches(in: text, options: [], range: range)
        for match in matches {
            guard let matchRange = Range(match.range, in: text) else { continue }
            if let url = StreamURLPolicy.discoveredHLS(from: String(text[matchRange])) {
                return url
            }
        }
        return nil
    }

    public static func firstBroadcastID(in text: String) -> String? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = broadcastPattern.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let idRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        let identifier = String(text[idRange])
        return identifier.isEmpty ? nil : identifier
    }
}

public enum StreamCatalog {
    /// Hosted catalog fetched by every Apple TV unless a custom override is stored.
    /// The Cloudflare Worker serves this JSON with `Cache-Control: no-store, max-age=0`.
    public static let defaultRemoteCatalogURLString =
        "https://padwatch-catalog.alexbeard903.workers.dev/streams.json"

    public static var defaultRemoteCatalogURL: URL {
        URLLiteral.make(defaultRemoteCatalogURLString)
    }

    public static func bundled() throws -> [StreamCatalogEntry] {
        guard let url = Bundle.module.url(forResource: "DefaultStreams", withExtension: "json") else {
            throw FeedError.emptyBody
        }
        return try entries(from: Data(contentsOf: url))
    }

    public static func entries(from data: Data) throws -> [StreamCatalogEntry] {
        let document: Document
        do {
            document = try JSONDecoder().decode(Document.self, from: data)
        } catch {
            throw FeedError.undecodable
        }
        return document.entries
    }

    public static func source(from entry: StreamCatalogEntry, resolvedLiveURL: URL?) -> StreamSource {
        let resolved = StreamURLPolicy.directHLS(resolvedLiveURL)
        let configured = StreamURLPolicy.directHLS(entry.hlsURL)
        let standby = StreamURLPolicy.directHLS(entry.replayOrStandbyURL)
        let live = resolved ?? configured
        let badge: StreamBadge = (resolved != nil || (entry.initiallyLive && configured != nil)) ? .live : .standby
        return StreamSource(
            id: entry.id,
            title: entry.title,
            subtitle: entry.subtitle,
            provider: entry.provider,
            hlsURL: live,
            standbyURL: standby,
            badge: badge,
            description: entry.description
        )
    }

    private struct Document: Decodable {
        var entries: [StreamCatalogEntry]
    }
}

public struct StreamFeedClient: Sendable {
    public static let cacheKey = "streams.catalog.v1"
    /// Short enough that a launch-day catalog edit reaches a foreground Apple TV within about a minute.
    /// Worker `Cache-Control: no-store, max-age=0` keeps intermediaries from serving a stale catalog;
    /// this TTL is the on-device disk cache, and `forceRevalidate` still bypasses it.
    public static let freshTTL: TimeInterval = 60

    public var http: any HTTPFetching
    public var cache: any ResponseCaching
    public var remoteURL: URL?
    public var now: @Sendable () -> Date
    public var freshTTL: TimeInterval

    public init(
        http: any HTTPFetching,
        cache: any ResponseCaching,
        remoteURL: URL? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        freshTTL: TimeInterval = StreamFeedClient.freshTTL
    ) {
        self.http = http
        self.cache = cache
        self.remoteURL = remoteURL
        self.now = now
        self.freshTTL = freshTTL
    }

    public func load(forceRevalidate: Bool = false) async -> [StreamCatalogEntry] {
        let bundled = (try? StreamCatalog.bundled()) ?? []
        guard let remoteURL, StreamURLPolicy.directHLS(remoteURL) != nil else {
            return bundled
        }
        let snapshot: FeedSnapshot<[StreamCatalogEntry]> = await RevalidatingLoader(cache: cache, now: now)
            .load(key: Self.cacheKey, ttl: freshTTL, forceRevalidate: forceRevalidate) {
                var request = URLRequest(url: remoteURL)
                // Bypass URLSession's HTTP cache so Worker `no-store` responses are fetched live
                // whenever the 60s disk TTL expires or a manual refresh asks to revalidate.
                request.cachePolicy = .reloadIgnoringLocalCacheData
                request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
                let (data, response) = try await http.data(for: request)
                let body = try HTTP.validate(response, data: data)
                let entries = try StreamCatalog.entries(from: body)
                if entries.isEmpty { throw FeedError.unparsed }
                return entries
            }
        if let entries = snapshot.value, !entries.isEmpty {
            return entries
        }
        return bundled
    }
}

/// Tracks a continuous waiting/stalled interval and fires once at `timeout`.
public struct RebufferWatch: Equatable, Sendable {
    public static let timeout: TimeInterval = 15
    public private(set) var waitingSince: Date?

    public init() {}

    /// Returns true the first time `isWaiting` has stayed true for `timeout`.
    /// A non-waiting sample clears the interval. The clock resets after a hit so a later stall can arm again.
    public mutating func observe(isWaiting: Bool, now: Date, timeout: TimeInterval = RebufferWatch.timeout) -> Bool {
        guard isWaiting else {
            waitingSince = nil
            return false
        }
        guard let waitingSince else {
            self.waitingSince = now
            return false
        }
        guard now.timeIntervalSince(waitingSince) >= timeout else { return false }
        self.waitingSince = nil
        return true
    }
}

public enum SlateReason: String, Codable, Equatable, Sendable {
    case playbackFailed
    case playbackEnded
    case noLiveStream
}

public enum StreamPhase: Equatable, Sendable {
    case liveHLS(StreamSource)
    case replayOrStandby(StreamSource)
    case countdownSlate(SlateReason)
}

public struct StreamFallbackStateMachine: Equatable, Sendable {
    public private(set) var catalog: [StreamSource]
    public private(set) var index: Int
    public private(set) var phase: StreamPhase

    public init(catalog: [StreamSource], index: Int = 0) {
        self.catalog = catalog
        if catalog.isEmpty {
            self.index = 0
            self.phase = .countdownSlate(.noLiveStream)
            return
        }
        let clamped = min(max(0, index), catalog.count - 1)
        self.index = clamped
        self.phase = Self.phase(for: catalog[clamped])
    }

    public var current: StreamSource? {
        catalog.indices.contains(index) ? catalog[index] : nil
    }

    /// Another catalog entry that is live with a playable direct HLS URL.
    public var liveFallback: StreamSource? {
        let currentID = current?.id
        return catalog.first { source in
            source.id != currentID
                && source.badge == .live
                && StreamURLPolicy.directHLS(source.hlsURL) != nil
        }
    }

    public static func phase(for source: StreamSource) -> StreamPhase {
        if source.badge == .live, StreamURLPolicy.directHLS(source.hlsURL) != nil {
            return .liveHLS(source)
        }
        if StreamURLPolicy.directHLS(source.standbyURL) != nil || StreamURLPolicy.directHLS(source.hlsURL) != nil {
            return .replayOrStandby(source)
        }
        return .countdownSlate(.noLiveStream)
    }

    public mutating func activate(_ source: StreamSource) {
        if let existing = catalog.firstIndex(where: { $0.id == source.id }) {
            catalog[existing] = source
            index = existing
        } else {
            catalog.append(source)
            index = catalog.count - 1
        }
        phase = Self.phase(for: source)
    }

    @discardableResult
    public mutating func playbackFailed() -> StreamFallbackNotice? {
        advanceAfterFailure(reason: .playbackFailed)
    }

    @discardableResult
    public mutating func playbackEnded() -> StreamFallbackNotice? {
        advanceAfterFailure(reason: .playbackEnded)
    }

    /// A rebuffer that outlasts `RebufferWatch.timeout` leaves the spinner for the fallback slate,
    /// then automatically hands off when another playable source is configured.
    @discardableResult
    public mutating func stallTimedOut() -> StreamFallbackNotice? {
        let from = current
        switch phase {
        case .liveHLS, .replayOrStandby:
            phase = .countdownSlate(.playbackFailed)
        case .countdownSlate:
            return nil
        }
        return autoSwitchIfNeeded(from: from, reason: .playbackFailed)
    }

    /// Moves to the next configured source. The automatic failure path demotes within the current source first.
    public mutating func switchToBackup() {
        guard catalog.count > 1 else {
            phase = .countdownSlate(.noLiveStream)
            return
        }
        index = (index + 1) % catalog.count
        phase = Self.phase(for: catalog[index])
    }

    public mutating func replaceCatalog(_ catalog: [StreamSource]) {
        let currentID = self.catalog.indices.contains(index) ? self.catalog[index].id : nil
        let previous = phase
        self.catalog = catalog
        if let currentID, let newIndex = catalog.firstIndex(where: { $0.id == currentID }) {
            index = newIndex
            if case .countdownSlate = previous {
                phase = Self.phase(for: catalog[newIndex])
            }
        } else if catalog.isEmpty {
            index = 0
            phase = .countdownSlate(.noLiveStream)
        } else {
            index = 0
            phase = Self.phase(for: catalog[0])
        }
    }

    private mutating func demote(reason: SlateReason) {
        switch phase {
        case .liveHLS(let source):
            if StreamURLPolicy.directHLS(source.standbyURL) != nil {
                phase = .replayOrStandby(source)
            } else {
                phase = .countdownSlate(reason)
            }
        case .replayOrStandby:
            phase = .countdownSlate(reason)
        case .countdownSlate:
            break
        }
    }

    /// Demotes within the current source first. When that lands on a slate and
    /// another catalog entry can play, hand off automatically and describe it.
    private mutating func advanceAfterFailure(reason: SlateReason) -> StreamFallbackNotice? {
        let from = current
        demote(reason: reason)
        return autoSwitchIfNeeded(from: from, reason: reason)
    }

    private mutating func autoSwitchIfNeeded(from: StreamSource?, reason: SlateReason) -> StreamFallbackNotice? {
        guard case .countdownSlate = phase else { return nil }
        guard let from, catalog.count > 1 else { return nil }
        let start = index
        var next = (index + 1) % catalog.count
        while next != start {
            let candidate = catalog[next]
            let candidatePhase = Self.phase(for: candidate)
            if case .countdownSlate = candidatePhase {
                next = (next + 1) % catalog.count
                continue
            }
            index = next
            phase = candidatePhase
            return StreamFallbackNotice.make(from: from, to: candidate, reason: reason)
        }
        return nil
    }
}

/// Compact player toast copy for an automatic fallback handoff.
public struct StreamFallbackNotice: Equatable, Sendable {
    public var fromTitle: String
    public var toTitle: String
    public var reason: SlateReason
    public var message: String

    public init(fromTitle: String, toTitle: String, reason: SlateReason, message: String) {
        self.fromTitle = fromTitle
        self.toTitle = toTitle
        self.reason = reason
        self.message = message
    }

    /// Builds toast copy for an automatic handoff. Manual selection and
    /// `.noLiveStream` produce no notice.
    public static func make(from: StreamSource, to: StreamSource, reason: SlateReason) -> StreamFallbackNotice? {
        let fromTitle = sanitizedTitle(from.title)
        let toTitle = sanitizedTitle(to.title)
        guard let fromTitle, let toTitle else { return nil }
        let message: String
        switch reason {
        case .playbackEnded:
            message = "\(fromTitle) webcast ended · Switched to \(toTitle)"
        case .playbackFailed:
            message = "\(fromTitle) unavailable · Switched to \(toTitle)"
        case .noLiveStream:
            return nil
        }
        return StreamFallbackNotice(fromTitle: fromTitle, toTitle: toTitle, reason: reason, message: message)
    }

    private static func sanitizedTitle(_ title: String) -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

public struct XBroadcastResolver: Sendable {
    public var http: any HTTPFetching
    public var tokenStore: any TokenStoring
    public var urlForMediaKey: @Sendable (String) -> URL

    public init(
        http: any HTTPFetching,
        tokenStore: any TokenStoring,
        urlForMediaKey: @escaping @Sendable (String) -> URL = { mediaKey in
            XBroadcastResolver.defaultURL(mediaKey: mediaKey)
        }
    ) {
        self.http = http
        self.tokenStore = tokenStore
        self.urlForMediaKey = urlForMediaKey
    }

    public static func defaultURL(mediaKey: String) -> URL {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        let encoded = mediaKey.addingPercentEncoding(withAllowedCharacters: allowed) ?? mediaKey
        return URLLiteral.make("https://api.x.com/1.1/live_video_stream/status/\(encoded).json")
    }

    /// Resolves a configured media key through the official API. Does nothing unless a bearer token is stored.
    /// The token is sent only as an Authorization header and is never included in the returned URL.
    public func resolve(mediaKey: String?) async -> URL? {
        let key = mediaKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !key.isEmpty else { return nil }
        guard let token = try? tokenStore.loadBearerToken()?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty else {
            return nil
        }
        var request = URLRequest(url: urlForMediaKey(key))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await http.data(for: request)
            guard (200 ..< 300).contains(response.statusCode) else { return nil }
            return XBroadcastParser.hlsURL(from: data)
        } catch {
            return nil
        }
    }
}

public enum XBroadcastParser {
    public static func hlsURL(from data: Data) -> URL? {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let found = findURL(in: json) {
            return StreamURLPolicy.directHLS(found)
        }
        return nil
    }

    private static func findURL(in value: Any) -> URL? {
        if let dictionary = value as? [String: Any] {
            if let source = dictionary["source"] as? [String: Any], let location = source["location"] as? String, let url = URL(string: location) {
                return url
            }
            for key in ["playback_url", "hls_url", "location"] {
                if let string = dictionary[key] as? String, let url = URL(string: string) {
                    return url
                }
            }
        }
        return nil
    }
}
