import Foundation

public struct SpaceXLiveDiscovery: Equatable, Sendable {
    public var hlsURL: URL?
    public var broadcastID: String?
    public var isLive: Bool

    public init(hlsURL: URL? = nil, broadcastID: String? = nil, isLive: Bool = false) {
        self.hlsURL = StreamURLPolicy.discoveredHLS(hlsURL)
        let trimmed = broadcastID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.broadcastID = trimmed.isEmpty ? nil : trimmed
        self.isLive = isLive && (self.hlsURL != nil || self.broadcastID != nil)
    }

    public static let idle = SpaceXLiveDiscovery()
}

/// Finds a live SpaceX direct-HLS stream without opening YouTube or a web player.
///
/// Order: hero Launch Library webcast metadata, then SpaceX launch-page / webcast
/// metadata, then `XBroadcastResolver` when a broadcast id is found and a token exists.
public struct SpaceXLiveDiscoveryClient: Sendable {
    public static let launchesPageURL = URLLiteral.make("https://www.spacex.com/launches/")
    public static let upcomingTilesURL = URLLiteral.make(
        "https://content.spacex.com/api/spacex-website/launches-page-tiles/upcoming"
    )

    public var http: any HTTPFetching
    public var tokenStore: any TokenStoring
    public var resolver: XBroadcastResolver
    public var launchesPageURL: URL
    public var upcomingTilesURL: URL

    public init(
        http: any HTTPFetching,
        tokenStore: any TokenStoring,
        resolver: XBroadcastResolver? = nil,
        launchesPageURL: URL = SpaceXLiveDiscoveryClient.launchesPageURL,
        upcomingTilesURL: URL = SpaceXLiveDiscoveryClient.upcomingTilesURL
    ) {
        self.http = http
        self.tokenStore = tokenStore
        self.resolver = resolver ?? XBroadcastResolver(http: http, tokenStore: tokenStore)
        self.launchesPageURL = launchesPageURL
        self.upcomingTilesURL = upcomingTilesURL
    }

    public static func missionURL(id: String) -> URL {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))
        let encoded = id.addingPercentEncoding(withAllowedCharacters: allowed) ?? id
        return URLLiteral.make("https://content.spacex.com/api/spacex-website/missions/\(encoded)")
    }

    /// Playable direct HLS, or nil when the launch is not live or no token can resolve X.
    public func liveHLSURL(hero: Launch?) async -> URL? {
        let discovered = await discover(hero: hero)
        guard discovered.isLive else { return nil }
        if let hls = StreamURLPolicy.discoveredHLS(discovered.hlsURL) {
            return hls
        }
        guard let broadcastID = discovered.broadcastID else { return nil }
        return StreamURLPolicy.directHLS(await resolver.resolve(mediaKey: broadcastID))
    }

    public func discover(hero: Launch?) async -> SpaceXLiveDiscovery {
        let heroMeta = metadata(from: hero)
        if let heroMeta, heroMeta.isLive, heroMeta.hlsURL != nil {
            return heroMeta
        }

        let page = await spacexMetadata()
        if page.isLive, page.hlsURL != nil {
            return page
        }
        if let heroMeta, heroMeta.isLive {
            if page.broadcastID != nil, heroMeta.broadcastID == nil {
                return SpaceXLiveDiscovery(hlsURL: heroMeta.hlsURL, broadcastID: page.broadcastID, isLive: true)
            }
            return heroMeta
        }
        if page.isLive {
            return page
        }
        return heroMeta ?? .idle
    }

    public func metadata(from launch: Launch?) -> SpaceXLiveDiscovery? {
        guard let launch else { return nil }
        let discovery = SpaceXLiveDiscovery(
            hlsURL: launch.webcastHLSURL,
            broadcastID: launch.webcastBroadcastID,
            isLive: launch.hasLiveWebcastHint
        )
        if discovery.hlsURL == nil && discovery.broadcastID == nil { return nil }
        return discovery
    }

    public static func parseLaunchPage(_ data: Data) -> SpaceXLiveDiscovery {
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let scanned = WebcastLink.scan(text)
        return SpaceXLiveDiscovery(
            hlsURL: scanned.hlsURL,
            broadcastID: scanned.broadcastID,
            isLive: scanned.hlsURL != nil
        )
    }

    public static func parseUpcomingTiles(_ data: Data) -> (isLive: Bool, missionID: String?) {
        guard let tiles = try? JSONDecoder().decode([SpaceXLaunchTile].self, from: data) else {
            return (false, nil)
        }
        if let live = tiles.first(where: { $0.isLive == true }) {
            let link = live.link?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (true, link.isEmpty ? nil : link)
        }
        return (false, nil)
    }

    public static func parseMission(_ data: Data, isLive: Bool) -> SpaceXLiveDiscovery {
        let text = String(data: data, encoding: .utf8) ?? ""
        let scanned = WebcastLink.scan(text)
        var broadcastID = scanned.broadcastID
        if broadcastID == nil, let mission = try? JSONDecoder().decode(SpaceXMission.self, from: data) {
            broadcastID = mission.webcasts?
                .compactMap { $0.videoId?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
        }
        return SpaceXLiveDiscovery(hlsURL: scanned.hlsURL, broadcastID: broadcastID, isLive: isLive)
    }

    private func spacexMetadata() async -> SpaceXLiveDiscovery {
        async let pageTask = fetch(launchesPageURL, accept: "text/html,application/xhtml+xml,application/json")
        async let tilesTask = fetch(upcomingTilesURL, accept: "application/json")
        let pageData = await pageTask
        let tilesData = await tilesTask

        if let pageData {
            let page = Self.parseLaunchPage(pageData)
            if page.hlsURL != nil {
                return SpaceXLiveDiscovery(hlsURL: page.hlsURL, broadcastID: page.broadcastID, isLive: true)
            }
        }

        let tiles = tilesData.map(Self.parseUpcomingTiles) ?? (isLive: false, missionID: nil)
        if tiles.isLive, let missionID = tiles.missionID,
           let missionData = await fetch(Self.missionURL(id: missionID), accept: "application/json") {
            let mission = Self.parseMission(missionData, isLive: true)
            if mission.hlsURL != nil || mission.broadcastID != nil {
                return mission
            }
        }

        if let pageData {
            let page = Self.parseLaunchPage(pageData)
            if page.broadcastID != nil {
                return SpaceXLiveDiscovery(
                    hlsURL: page.hlsURL,
                    broadcastID: page.broadcastID,
                    isLive: tiles.isLive
                )
            }
        }
        return .idle
    }

    private func fetch(_ url: URL, accept: String) async -> Data? {
        var request = URLRequest(url: url)
        request.setValue(accept, forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await http.data(for: request)
            return try HTTP.validate(response, data: data)
        } catch {
            return nil
        }
    }
}

private struct SpaceXLaunchTile: Decodable {
    var link: String?
    var isLive: Bool?
}

private struct SpaceXMission: Decodable {
    var webcasts: [SpaceXWebcast]?
}

private struct SpaceXWebcast: Decodable {
    var videoId: String?
}
