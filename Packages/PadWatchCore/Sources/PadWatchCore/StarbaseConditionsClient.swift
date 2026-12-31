import Foundation

/// Loads the four Starbase feeds independently. One failure cannot clear the others.
public struct StarbaseConditionsClient: Sendable {
    public var surface: NWSClient
    public var winds: OpenMeteoClient
    public var beach: BeachAccessClient
    public var airspace: TFRClient
    public var site: LaunchSite

    public init(surface: NWSClient, winds: OpenMeteoClient, beach: BeachAccessClient, airspace: TFRClient) {
        self.surface = surface
        self.winds = winds
        self.beach = beach
        self.airspace = airspace
        self.site = .starbase
    }

    public init(
        site: LaunchSite,
        surface: NWSClient,
        winds: OpenMeteoClient,
        beach: BeachAccessClient,
        airspace: TFRClient
    ) {
        self.site = site
        self.surface = surface
        self.winds = winds
        self.beach = beach
        self.airspace = airspace
    }

    /// Builds site-scoped clients so Florida or California weather never reads a Starbase cache entry.
    public static func forSite(
        _ site: LaunchSite,
        http: any HTTPFetching,
        cache: any ResponseCaching,
        now: @escaping @Sendable () -> Date = { Date() }
    ) -> StarbaseConditionsClient {
        StarbaseConditionsClient(
            site: site,
            surface: NWSClient(site: site, http: http, cache: cache, now: now),
            winds: OpenMeteoClient(site: site, http: http, cache: cache, now: now),
            beach: BeachAccessClient(http: http, cache: cache, now: now),
            airspace: TFRClient(site: site, http: http, cache: cache, now: now)
        )
    }

    public func cached() -> StarbaseConditions {
        StarbaseConditions(
            surface: surface.cached() ?? .loading,
            upperWinds: winds.cached() ?? .loading,
            beachAccess: beachSnapshot(cached: true),
            airspace: airspace.cached() ?? .loading
        )
    }

    public func load(forceRevalidate: Bool = false) async -> StarbaseConditions {
        async let surfaceSnapshot = surface.load(forceRevalidate: forceRevalidate)
        async let windSnapshot = winds.load(forceRevalidate: forceRevalidate)
        async let airspaceSnapshot = airspace.load(forceRevalidate: forceRevalidate)
        if site.isStarbase {
            async let beachSnapshot = beach.load(forceRevalidate: forceRevalidate)
            return await StarbaseConditions(
                surface: surfaceSnapshot,
                upperWinds: windSnapshot,
                beachAccess: beachSnapshot,
                airspace: airspaceSnapshot
            )
        }
        return await StarbaseConditions(
            surface: surfaceSnapshot,
            upperWinds: windSnapshot,
            beachAccess: skippedBeach,
            airspace: airspaceSnapshot
        )
    }

    private var skippedBeach: FeedSnapshot<BeachAccess> {
        FeedSnapshot(value: nil, lastUpdated: nil, state: .fresh, message: nil)
    }

    private func beachSnapshot(cached: Bool) -> FeedSnapshot<BeachAccess> {
        guard site.isStarbase else { return skippedBeach }
        return beach.cached() ?? .loading
    }
}
