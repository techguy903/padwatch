import Foundation

/// NASA+ live-schedule ingestion helpers.
///
/// Public feeds verified against https://www.nasa.gov/live/ on 2026-12-23:
/// - `https://www.nasa.gov/live/` is a WordPress HTML listing, not JSON. Native NASA+
///   events include a `https://plus.nasa.gov/scheduled-video/...` link and the label
///   "NASA+". YouTube-only events list `youtube.com` and omit that NASA+ link
///   (Artemis III rollout / tanking / news conference on the current page).
/// - The NASA+ WordPress schedule JSON is
///   `https://plus.nasa.gov/wp-json/wp/v2/scheduled_video`. Each item is
///   `type: "scheduled_video"` with `meta.video-url` (native HLS), `meta.youtube-url`
///   (optional simulcast/replay), `meta.first_aired_date`, and `meta.end_aired_date`.
/// - Current live status: `https://plus.nasa.gov/wp-json/nasaplus/v1/live` returns
///   JSON `false` while idle. Linear and event masters:
///   `https://plus.nasa.gov/wp-json/nasaplus/v1/live-streams`.
///
/// Filtering rule: keep a `scheduled_video` whose `link` is on `plus.nasa.gov`.
/// Drop YouTube-only rows (YouTube URL with no native NASA HLS). A NASA+ event that
/// also publishes a YouTube simulcast is kept, and the catalog stores only the
/// direct HTTPS `.m3u8` from `meta.video-url`. YouTube hosts are rejected by
/// `StreamURLPolicy`.
public enum NASAPlusScheduleCatalog {
    public static let defaultRemoteCatalogURLString =
        "https://raw.githubusercontent.com/techguy903/padwatch/main/catalog/nasa-plus.json"

    public static var defaultRemoteCatalogURL: URL {
        URLLiteral.make(defaultRemoteCatalogURLString)
    }

    public static let scheduleFeedURLString =
        "https://plus.nasa.gov/wp-json/wp/v2/scheduled_video"

    public static let liveStreamsFeedURLString =
        "https://plus.nasa.gov/wp-json/nasaplus/v1/live-streams"

    public static func entries(from data: Data) throws -> [StreamCatalogEntry] {
        try StreamCatalog.entries(from: data)
    }

    /// Decode the public NASA+ `scheduled_video` JSON and keep native NASA+ events.
    public static func normalizedEntries(
        fromScheduledVideo data: Data,
        liveStreams: Data? = nil,
        now: Date = Date(),
        upcomingOnly: Bool = true
    ) throws -> [StreamCatalogEntry] {
        let posts: [NASAPlusScheduledVideo]
        do {
            posts = try JSONDecoder().decode([NASAPlusScheduledVideo].self, from: data)
        } catch {
            throw FeedError.undecodable
        }
        let streams = liveStreams.flatMap { NASAPlusLiveStream.decoded(from: $0) } ?? []
        return posts.compactMap { post in
            NASAPlusScheduleNormalizer.entry(
                from: post,
                liveStreams: streams,
                now: now,
                upcomingOnly: upcomingOnly
            )
        }
    }
}

struct NASAPlusScheduledVideo: Decodable, Equatable {
    var id: Int
    var slug: String
    var type: String?
    var link: String?
    var title: RenderedText
    var content: RenderedText?
    var meta: Meta

    struct RenderedText: Decodable, Equatable {
        var rendered: String
    }

    struct Meta: Decodable, Equatable {
        var youtubeURL: String?
        var videoURL: String?
        var firstAiredDate: String?
        var endAiredDate: String?

        enum CodingKeys: String, CodingKey {
            case youtubeURL = "youtube-url"
            case videoURL = "video-url"
            case firstAiredDate = "first_aired_date"
            case endAiredDate = "end_aired_date"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            youtubeURL = Self.string(from: container, key: .youtubeURL)
            videoURL = Self.string(from: container, key: .videoURL)
            firstAiredDate = Self.string(from: container, key: .firstAiredDate)
            endAiredDate = Self.string(from: container, key: .endAiredDate)
        }

        private static func string(from container: KeyedDecodingContainer<CodingKeys>, key: CodingKeys) -> String? {
            if let value = try? container.decodeIfPresent(String.self, forKey: key) {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            if let value = try? container.decodeIfPresent(Int.self, forKey: key) {
                return String(value)
            }
            if let value = try? container.decodeIfPresent(Bool.self, forKey: key), value == false {
                return nil
            }
            return nil
        }
    }
}

struct NASAPlusLiveStream: Equatable {
    var title: String
    var liveStreamLink: String?
    var youtubeURL: String?

    static func decoded(from data: Data) -> [NASAPlusLiveStream] {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return rows.compactMap { row in
            guard let title = row["title"] as? String else { return nil }
            let link = row["live-stream-link"] as? String
            let youtube: String?
            if let value = row["youtube-url"] as? String {
                youtube = value
            } else {
                youtube = nil
            }
            return NASAPlusLiveStream(title: title, liveStreamLink: link, youtubeURL: youtube)
        }
    }
}

enum NASAPlusScheduleNormalizer {
    static func entry(
        from post: NASAPlusScheduledVideo,
        liveStreams: [NASAPlusLiveStream],
        now: Date,
        upcomingOnly: Bool
    ) -> StreamCatalogEntry? {
        guard isNativeNASAPlus(post) else { return nil }
        guard !isYouTubeOnly(post) else { return nil }

        let start = unixDate(post.meta.firstAiredDate)
        let end = unixDate(post.meta.endAiredDate)
        if upcomingOnly, let end, end < now {
            return nil
        }
        if upcomingOnly, end == nil, let start, start.addingTimeInterval(12 * 60 * 60) < now {
            return nil
        }

        let hls = nativeHLS(for: post, liveStreams: liveStreams)
        let liveNow: Bool = {
            guard hls != nil else { return false }
            if let start, let end {
                return now >= start && now <= end
            }
            if let start {
                return now >= start && now <= start.addingTimeInterval(12 * 60 * 60)
            }
            return false
        }()

        let title = htmlDecoded(post.title.rendered)
        let description = plainText(post.content?.rendered)
        return StreamCatalogEntry(
            id: "nasa-plus-\(post.slug)",
            title: title,
            subtitle: subtitle(start: start),
            provider: .nasaPlus,
            hlsURL: hls,
            replayOrStandbyURL: nil,
            mediaKey: nil,
            initiallyLive: liveNow,
            scheduledStartISO8601: start.map(iso8601),
            scheduledEndISO8601: end.map(iso8601),
            description: description,
            sourceURL: post.link.flatMap(URL.init(string:))
        )
    }

    /// Native NASA+ events are `scheduled_video` posts hosted on plus.nasa.gov.
    static func isNativeNASAPlus(_ post: NASAPlusScheduledVideo) -> Bool {
        if let type = post.type, type != "scheduled_video" {
            return false
        }
        guard let link = post.link, let url = URL(string: link), let host = url.host?.lowercased() else {
            return false
        }
        return host == "plus.nasa.gov" || host.hasSuffix(".plus.nasa.gov")
    }

    /// YouTube-only: the playable URL is YouTube, or the only published watch URL is YouTube.
    static func isYouTubeOnly(_ post: NASAPlusScheduledVideo) -> Bool {
        let video = post.meta.videoURL.flatMap(URL.init(string:))
        if StreamURLPolicy.isYouTube(video) {
            return true
        }
        let native = StreamURLPolicy.discoveredHLS(video)
        if native != nil {
            return false
        }
        if let youtube = post.meta.youtubeURL, StreamURLPolicy.isYouTube(URL(string: youtube)) {
            return true
        }
        if let link = post.link, StreamURLPolicy.isYouTube(URL(string: link)) {
            return true
        }
        return false
    }

    static func nativeHLS(for post: NASAPlusScheduledVideo, liveStreams: [NASAPlusLiveStream]) -> URL? {
        if let hls = StreamURLPolicy.discoveredHLS(from: post.meta.videoURL) {
            return hls
        }
        let title = htmlDecoded(post.title.rendered).lowercased()
        for stream in liveStreams {
            guard stream.title.lowercased() != "test" else { continue }
            guard titlesMatch(event: title, stream: stream.title.lowercased()) else { continue }
            if let hls = StreamURLPolicy.discoveredHLS(from: stream.liveStreamLink) {
                return hls
            }
        }
        return nil
    }

    private static func titlesMatch(event: String, stream: String) -> Bool {
        if stream.contains(event) || event.contains(stream) {
            return true
        }
        let eventTokens = Set(event.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        let streamTokens = Set(stream.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        let significant = eventTokens.filter { $0.count > 2 }
        return !significant.isEmpty && significant.isSubset(of: streamTokens)
    }

    private static func unixDate(_ raw: String?) -> Date? {
        guard let raw, let value = TimeInterval(raw), value > 0 else { return nil }
        return Date(timeIntervalSince1970: value)
    }

    private static func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }

    private static func subtitle(start: Date?) -> String? {
        guard let start else { return "NASA+" }
        return "NASA+ · \(iso8601(start))"
    }

    private static func htmlDecoded(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "&#8217;", with: "'")
            .replacingOccurrences(of: "&#8216;", with: "'")
            .replacingOccurrences(of: "&#8220;", with: "\"")
            .replacingOccurrences(of: "&#8221;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#038;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func plainText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let stripped = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let collapsed = htmlDecoded(stripped)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? nil : collapsed
    }
}

extension StreamURLPolicy {
    public static func isYouTube(_ url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return false }
        let blocked = ["youtube.com", "youtu.be", "youtube-nocookie.com", "m.youtube.com"]
        return blocked.contains(where: { host == $0 || host.hasSuffix(".\($0)") })
    }
}
