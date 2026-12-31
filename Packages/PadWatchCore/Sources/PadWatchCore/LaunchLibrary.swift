import Foundation

/// Launch Library 2 v2.3.0 upcoming-launch client.
///
/// Fresh responses are cached for 7 minutes, inside the requested 5–10 minute window.
/// An app that refreshes whenever the cache expires stays near 8–9 requests/hour,
/// under the 15 request/hour free tier. Detailed mode includes webcast metadata
/// (`vid_urls` / `vidURLs` and `webcast_live`). YouTube and web-player URLs are ignored.
public struct LaunchLibraryClient: Sendable {
    public static let cacheKey = "ll2.upcoming.spacex.detailed.v4"
    /// 7 minutes. Stays inside the 5–10 minute cache window.
    public static let freshTTL: TimeInterval = 7 * 60
    public static let upcomingURL = URLLiteral.make(
        "https://ll.thespacedevs.com/2.3.0/launches/upcoming/?mode=detailed&limit=25&lsp__id=121"
    )

    public var http: any HTTPFetching
    public var cache: any ResponseCaching
    public var upcomingURL: URL
    public var now: @Sendable () -> Date
    public var freshTTL: TimeInterval

    public init(
        http: any HTTPFetching,
        cache: any ResponseCaching,
        upcomingURL: URL = LaunchLibraryClient.upcomingURL,
        now: @escaping @Sendable () -> Date = { Date() },
        freshTTL: TimeInterval = LaunchLibraryClient.freshTTL
    ) {
        self.http = http
        self.cache = cache
        self.upcomingURL = upcomingURL
        self.now = now
        self.freshTTL = freshTTL
    }

    public func cached() -> FeedSnapshot<LaunchSchedule>? {
        RevalidatingLoader(cache: cache, now: now).cached(key: Self.cacheKey, ttl: freshTTL)
    }

    public func load(forceRevalidate: Bool = false) async -> FeedSnapshot<LaunchSchedule> {
        let loader = RevalidatingLoader(cache: cache, now: now)
        return await loader.load(
            key: Self.cacheKey,
            ttl: freshTTL,
            forceRevalidate: forceRevalidate
        ) {
            var request = URLRequest(url: upcomingURL)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await http.data(for: request)
            let body = try HTTP.validate(response, data: data)
            return try LaunchLibraryParser.schedule(from: body)
        }
    }
}

public enum LaunchLibraryParser {
    public static func schedule(from data: Data) throws -> LaunchSchedule {
        let decoded: LL2Response
        do {
            decoded = try JSONDecoder().decode(LL2Response.self, from: data)
        } catch {
            throw FeedError.undecodable
        }
        let launches = decoded.results.map { $0.launch }
        let orbital = LaunchFilter.sorted(launches.filter(LaunchFilter.isOrbitalSpaceX))
        return LaunchSchedule(launches: orbital)
    }
}

private struct LL2Response: Decodable {
    var results: [LL2LaunchDTO]
}

private struct LL2LaunchDTO: Decodable {
    var id: String
    var name: String
    var net: String?
    var windowStart: String?
    var windowEnd: String?
    var status: LL2StatusDTO?
    var launchServiceProvider: LL2ProviderDTO?
    var mission: LL2MissionDTO?
    var rocket: LL2RocketDTO?
    var pad: LL2PadDTO?
    var webcastLive: Bool?
    var vidURLs: [LL2VideoDTO]?
    var vidUrls: [LL2VideoDTO]?

    enum CodingKeys: String, CodingKey {
        case id, name, net, status, mission, rocket, pad
        case windowStart = "window_start"
        case windowEnd = "window_end"
        case launchServiceProvider = "launch_service_provider"
        case webcastLive = "webcast_live"
        case vidURLs
        case vidUrls = "vid_urls"
    }

    var launch: Launch {
        let videos = vidURLs ?? vidUrls ?? []
        let discovered = LaunchLibraryParser.webcast(from: videos)
        return Launch(
            id: id,
            name: name,
            provider: launchServiceProvider?.name ?? "",
            providerID: launchServiceProvider?.id,
            vehicle: rocket?.configuration?.name,
            mission: mission?.name,
            missionDescription: mission?.description,
            missionType: mission?.type,
            orbit: mission?.orbit?.abbrev ?? mission?.orbit?.name,
            pad: pad?.name,
            location: pad?.location?.name,
            padLatitude: pad?.coordinateLatitude,
            padLongitude: pad?.coordinateLongitude,
            net: net.flatMap(FeedCoding.date(from:)),
            windowStart: windowStart.flatMap(FeedCoding.date(from:)),
            windowEnd: windowEnd.flatMap(FeedCoding.date(from:)),
            status: LaunchStatus.from(id: status?.id, abbrev: status?.abbrev, name: status?.name),
            webcastExpected: webcastLive ?? false,
            webcastHLSURL: discovered.hlsURL,
            webcastBroadcastID: discovered.broadcastID,
            webcastStreamLive: discovered.live
        )
    }
}

extension LaunchLibraryParser {
    static func webcast(from videos: [LL2VideoDTO]) -> (hlsURL: URL?, broadcastID: String?, live: Bool) {
        let ranked = videos.sorted { lhs, rhs in
            let leftLive = lhs.live == true
            let rightLive = rhs.live == true
            if leftLive != rightLive { return leftLive && !rightLive }
            return (lhs.priority ?? 0) > (rhs.priority ?? 0)
        }
        var hlsURL: URL?
        var broadcastID: String?
        var live = false
        for video in ranked {
            if video.live == true { live = true }
            guard let raw = video.url?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { continue }
            if hlsURL == nil, let hls = StreamURLPolicy.discoveredHLS(from: raw) {
                hlsURL = hls
            }
            if broadcastID == nil, let identifier = WebcastLink.broadcastID(from: raw) {
                broadcastID = identifier
            }
        }
        return (hlsURL, broadcastID, live)
    }
}

struct LL2VideoDTO: Decodable {
    var url: String?
    var live: Bool?
    var priority: Int?
    var source: String?
}

private struct LL2StatusDTO: Decodable {
    var id: Int?
    var name: String?
    var abbrev: String?
}

private struct LL2ProviderDTO: Decodable {
    var id: Int?
    var name: String?
}

private struct LL2MissionDTO: Decodable {
    var name: String?
    var description: String?
    var type: String?
    var orbit: LL2OrbitDTO?
}

private struct LL2OrbitDTO: Decodable {
    var name: String?
    var abbrev: String?
}

private struct LL2RocketDTO: Decodable {
    var configuration: LL2ConfigurationDTO?
}

private struct LL2ConfigurationDTO: Decodable {
    var name: String?
}

private struct LL2PadDTO: Decodable {
    var name: String?
    var latitude: FlexibleDouble?
    var longitude: FlexibleDouble?
    var location: LL2LocationDTO?

    var coordinateLatitude: Double? { latitude?.value }
    var coordinateLongitude: Double? { longitude?.value }
}

/// Launch Library 2.2.0 may encode coordinates as JSON strings or numbers.
struct FlexibleDouble: Decodable, Equatable {
    var value: Double?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = nil
            return
        }
        if let number = try? container.decode(Double.self) {
            value = number
            return
        }
        if let integer = try? container.decode(Int.self) {
            value = Double(integer)
            return
        }
        if let string = try? container.decode(String.self) {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            value = trimmed.isEmpty ? nil : Double(trimmed)
            return
        }
        value = nil
    }
}

private struct LL2LocationDTO: Decodable {
    var name: String?
}
