import Foundation

/// Resolves the NASA+ 24/7 linear program title from the live HLS window and
/// NASA+'s public WordPress video catalog.
///
/// NASA does not publish a linear EPG, and the channel playlists have no
/// `#EXT-X-DATERANGE` titles. Linear segments reuse on-demand video IDs such as
/// `https://nasaplus.akamaized.net/output/16927-0_00071.ts`, which map 1-to-1 to
/// `meta["video-url"]` (`https://nasaplus.akamaized.net/output/16927.m3u8`).
public struct NASAPlusNowPlayingClient: Sendable {
    public static let catalogTTL: TimeInterval = 24 * 60 * 60
    public static let unknownIDRefreshCooldown: TimeInterval = 10 * 60
    public static let catalogCacheKey = "nasa.plus.video.catalog.v1"
    public static let lastUnknownRefreshKey = "nasa.plus.video.catalog.unknown-refresh.v1"
    public static let videoCatalogBaseURLString =
        "https://plus.nasa.gov/wp-json/wp/v2/video"
    public static let fallbackChannelTitle = "NASA+ 24/7 channel"
    /// Segments behind the live edge so the resolved title matches AVPlayer at program boundaries.
    public static let liveEdgeLookback = 2

    public var http: any HTTPFetching
    public var cache: any ResponseCaching
    public var now: @Sendable () -> Date
    public var catalogTTL: TimeInterval
    public var unknownIDRefreshCooldown: TimeInterval

    public init(
        session: URLSession = .shared,
        cache: any ResponseCaching,
        now: @escaping @Sendable () -> Date = { Date() },
        catalogTTL: TimeInterval = NASAPlusNowPlayingClient.catalogTTL,
        unknownIDRefreshCooldown: TimeInterval = NASAPlusNowPlayingClient.unknownIDRefreshCooldown
    ) {
        self.init(
            http: URLSessionHTTPFetcher(session: session),
            cache: cache,
            now: now,
            catalogTTL: catalogTTL,
            unknownIDRefreshCooldown: unknownIDRefreshCooldown
        )
    }

    public init(
        http: any HTTPFetching,
        cache: any ResponseCaching,
        now: @escaping @Sendable () -> Date = { Date() },
        catalogTTL: TimeInterval = NASAPlusNowPlayingClient.catalogTTL,
        unknownIDRefreshCooldown: TimeInterval = NASAPlusNowPlayingClient.unknownIDRefreshCooldown
    ) {
        self.http = http
        self.cache = cache
        self.now = now
        self.catalogTTL = catalogTTL
        self.unknownIDRefreshCooldown = unknownIDRefreshCooldown
    }

    /// Resolves the currently airing linear title, or `nil` when the playlist or
    /// catalog lookup fails. Callers should keep a previously resolved title on `nil`.
    public func nowPlayingTitle(masterPlaylistURL: URL) async -> String? {
        guard let videoID = await currentVideoID(masterPlaylistURL: masterPlaylistURL) else {
            return nil
        }
        return await title(forVideoID: videoID)
    }

    public func currentVideoID(masterPlaylistURL: URL) async -> String? {
        guard let playlist = await fetchPlaylist(masterPlaylistURL) else { return nil }
        if NASAPlusHLS.isMasterPlaylist(playlist) {
            guard let mediaURL = NASAPlusHLS.lowestBandwidthMediaPlaylistURL(
                in: playlist,
                baseURL: masterPlaylistURL
            ) else {
                return nil
            }
            guard let media = await fetchPlaylist(mediaURL) else { return nil }
            return NASAPlusHLS.preferredVideoID(in: media)
        }
        return NASAPlusHLS.preferredVideoID(in: playlist)
    }

    public func title(forVideoID videoID: String) async -> String? {
        let trimmed = videoID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let cached = cachedCatalog(),
           let title = cached.titlesByVideoID[trimmed],
           cacheIsFresh(cached) {
            return title
        }

        if let cached = cachedCatalog(),
           cached.titlesByVideoID[trimmed] == nil,
           !shouldRefreshUnknownID(cached) {
            return nil
        }

        if let refreshed = await refreshCatalog() {
            if cachedCatalog()?.titlesByVideoID[trimmed] == nil {
                markUnknownRefresh()
            }
            return refreshed.titlesByVideoID[trimmed]
        }

        return cachedCatalog()?.titlesByVideoID[trimmed]
    }

    private func cachedCatalog() -> NASAPlusVideoCatalogCache? {
        guard let entry = cache.read(key: Self.catalogCacheKey) else { return nil }
        return try? FeedCoding.decoder().decode(NASAPlusVideoCatalogCache.self, from: entry.payload)
    }

    private func cacheIsFresh(_ catalog: NASAPlusVideoCatalogCache) -> Bool {
        now().timeIntervalSince(catalog.fetchedAt) < catalogTTL
    }

    private func shouldRefreshUnknownID(_ catalog: NASAPlusVideoCatalogCache) -> Bool {
        if !cacheIsFresh(catalog) { return true }
        guard let entry = cache.read(key: Self.lastUnknownRefreshKey),
              let stamp = try? FeedCoding.decoder().decode(Date.self, from: entry.payload) else {
            return true
        }
        return now().timeIntervalSince(stamp) >= unknownIDRefreshCooldown
    }

    private func markUnknownRefresh() {
        guard let payload = try? FeedCoding.encoder().encode(now()) else { return }
        cache.write(key: Self.lastUnknownRefreshKey, entry: CachedEntry(fetchedAt: now(), payload: payload))
    }

    private func refreshCatalog() async -> NASAPlusVideoCatalogCache? {
        do {
            let titles = try await fetchCatalogTitles()
            guard !titles.isEmpty else { return cachedCatalog() }
            let catalog = NASAPlusVideoCatalogCache(fetchedAt: now(), titlesByVideoID: titles)
            if let payload = try? FeedCoding.encoder().encode(catalog) {
                cache.write(key: Self.catalogCacheKey, entry: CachedEntry(fetchedAt: catalog.fetchedAt, payload: payload))
            }
            return catalog
        } catch {
            return nil
        }
    }

    private func fetchCatalogTitles() async throws -> [String: String] {
        var titles: [String: String] = [:]
        var page = 1
        var totalPages = 1
        while page <= totalPages {
            let url = Self.catalogPageURL(page: page)
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await http.data(for: request)
            let body = try HTTP.validate(response, data: data)
            let pageTitles = try NASAPlusVideoCatalogParser.titlesByVideoID(from: body)
            for (id, title) in pageTitles {
                titles[id] = title
            }
            if let headerPages = Self.totalPages(from: response) {
                totalPages = headerPages
            } else if pageTitles.count < 100 {
                break
            } else {
                totalPages = page + 1
            }
            page += 1
            if page > 20 { break }
        }
        return titles
    }

    private func fetchPlaylist(_ url: URL) async -> String? {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await http.data(for: request)
            let body = try HTTP.validate(response, data: data)
            return String(data: body, encoding: .utf8)
        } catch {
            return nil
        }
    }

    static func catalogPageURL(page: Int) -> URL {
        var components = URLComponents(string: videoCatalogBaseURLString) ?? URLComponents()
        components.queryItems = [
            URLQueryItem(name: "per_page", value: "100"),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "_fields", value: "id,title,meta")
        ]
        return components.url ?? URLLiteral.make(videoCatalogBaseURLString)
    }

    static func totalPages(from response: HTTPURLResponse) -> Int? {
        let raw = response.value(forHTTPHeaderField: "X-WP-TotalPages")
            ?? response.value(forHTTPHeaderField: "x-wp-totalpages")
        guard let raw, let value = Int(raw), value > 0 else { return nil }
        return value
    }
}

struct NASAPlusVideoCatalogCache: Codable, Equatable, Sendable {
    var fetchedAt: Date
    var titlesByVideoID: [String: String]
}

public enum NASAPlusHLS {
    public static func isMasterPlaylist(_ playlist: String) -> Bool {
        playlist.contains("#EXT-X-STREAM-INF")
    }

    /// Lowest-bandwidth video rendition. Audio-only variants are skipped when a
    /// `RESOLUTION` stream exists so segment IDs stay on the `.ts` video window.
    public static func lowestBandwidthMediaPlaylistURL(in master: String, baseURL: URL) -> URL? {
        var bestVideo: (bandwidth: Int, uri: String)?
        var bestAny: (bandwidth: Int, uri: String)?
        let lines = master.split(whereSeparator: \.isNewline).map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var index = 0
        while index < lines.count {
            let line = lines[index]
            if line.hasPrefix("#EXT-X-STREAM-INF:") {
                let bandwidth = bandwidth(from: line) ?? Int.max
                let hasResolution = line.localizedCaseInsensitiveContains("RESOLUTION=")
                var uriIndex = index + 1
                while uriIndex < lines.count, lines[uriIndex].isEmpty || lines[uriIndex].hasPrefix("#") {
                    uriIndex += 1
                }
                if uriIndex < lines.count {
                    let uri = lines[uriIndex]
                    if bestAny == nil || bandwidth < bestAny!.bandwidth {
                        bestAny = (bandwidth, uri)
                    }
                    if hasResolution, bestVideo == nil || bandwidth < bestVideo!.bandwidth {
                        bestVideo = (bandwidth, uri)
                    }
                    index = uriIndex
                }
            }
            index += 1
        }
        let chosen = bestVideo ?? bestAny
        guard let uri = chosen?.uri else { return nil }
        return URL(string: uri, relativeTo: baseURL)?.absoluteURL
    }

    public static func mediaSegmentURLs(in playlist: String) -> [String] {
        playlist.split(whereSeparator: \.isNewline).compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#") else { return nil }
            return line
        }
    }

    public static func videoID(fromSegment uri: String) -> String? {
        let pattern = #"output/(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(uri.startIndex..<uri.endIndex, in: uri)
        guard let match = regex.firstMatch(in: uri, options: [], range: range),
              match.numberOfRanges > 1,
              let idRange = Range(match.range(at: 1), in: uri) else {
            return nil
        }
        let identifier = String(uri[idRange])
        return identifier.isEmpty ? nil : identifier
    }

    /// Prefer a segment ~2–3 behind the newest so the title matches AVPlayer at program boundaries.
    public static func preferredVideoID(
        in mediaPlaylist: String,
        lookback: Int = NASAPlusNowPlayingClient.liveEdgeLookback
    ) -> String? {
        let segments = mediaSegmentURLs(in: mediaPlaylist)
        guard !segments.isEmpty else { return nil }
        let newest = segments.count - 1
        let preferred = max(0, newest - max(lookback, 0))
        if let id = videoID(fromSegment: segments[preferred]) {
            return id
        }
        for index in stride(from: preferred, through: 0, by: -1) {
            if let id = videoID(fromSegment: segments[index]) {
                return id
            }
        }
        for index in (preferred + 1)..<segments.count {
            if let id = videoID(fromSegment: segments[index]) {
                return id
            }
        }
        return nil
    }

    static func bandwidth(from streamInf: String) -> Int? {
        let pattern = #"BANDWIDTH=(\d+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(streamInf.startIndex..<streamInf.endIndex, in: streamInf)
        guard let match = regex.firstMatch(in: streamInf, options: [], range: range),
              match.numberOfRanges > 1,
              let valueRange = Range(match.range(at: 1), in: streamInf) else {
            return nil
        }
        return Int(streamInf[valueRange])
    }
}

public enum NASAPlusVideoCatalogParser {
    public static func titlesByVideoID(from data: Data) throws -> [String: String] {
        let posts: [NASAPlusCatalogVideo]
        do {
            posts = try JSONDecoder().decode([NASAPlusCatalogVideo].self, from: data)
        } catch {
            throw FeedError.undecodable
        }
        var titles: [String: String] = [:]
        for post in posts {
            guard let videoID = NASAPlusHLS.videoID(fromSegment: post.meta.videoURL ?? "") else {
                continue
            }
            let title = HTMLEntities.decode(post.title.rendered)
            guard !title.isEmpty else { continue }
            titles[videoID] = title
        }
        return titles
    }
}

struct NASAPlusCatalogVideo: Decodable, Equatable {
    var id: Int
    var title: RenderedText
    var meta: Meta

    struct RenderedText: Decodable, Equatable {
        var rendered: String
    }

    struct Meta: Decodable, Equatable {
        var videoURL: String?

        enum CodingKeys: String, CodingKey {
            case videoURL = "video-url"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let value = try? container.decodeIfPresent(String.self, forKey: .videoURL) {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                videoURL = trimmed.isEmpty ? nil : trimmed
            } else {
                videoURL = nil
            }
        }
    }
}

public enum HTMLEntities {
    private static let named: [String: String] = [
        "amp": "&",
        "lt": "<",
        "gt": ">",
        "quot": "\"",
        "apos": "'",
        "nbsp": " ",
        "ndash": "\u{2013}",
        "mdash": "\u{2014}",
        "rsquo": "\u{2019}",
        "lsquo": "\u{2018}",
        "rdquo": "\u{201D}",
        "ldquo": "\u{201C}",
        "hellip": "\u{2026}"
    ]

    public static func decode(_ raw: String) -> String {
        var output = ""
        output.reserveCapacity(raw.count)
        var index = raw.startIndex
        while index < raw.endIndex {
            if raw[index] == "&", let decoded = decodeEntity(in: raw, startingAt: index) {
                output.append(decoded.value)
                index = decoded.end
            } else {
                output.append(raw[index])
                index = raw.index(after: index)
            }
        }
        return output
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeEntity(
        in raw: String,
        startingAt start: String.Index
    ) -> (value: String, end: String.Index)? {
        guard let semicolon = raw[start...].firstIndex(of: ";") else { return nil }
        let entityStart = raw.index(after: start)
        guard entityStart < semicolon else { return nil }
        let body = String(raw[entityStart..<semicolon])
        let end = raw.index(after: semicolon)
        if body.hasPrefix("#x") || body.hasPrefix("#X") {
            let hex = String(body.dropFirst(2))
            if let value = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(value) {
                return (String(Character(scalar)), end)
            }
            return nil
        }
        if body.hasPrefix("#") {
            let digits = String(body.dropFirst())
            if let value = UInt32(digits), let scalar = Unicode.Scalar(value) {
                return (String(Character(scalar)), end)
            }
            return nil
        }
        if let named = named[body.lowercased()] {
            return (named, end)
        }
        return nil
    }
}
