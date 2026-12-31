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
        let windsSnapshot = winds.cached() ?? .loading
        return StarbaseConditions(
            surface: Self.applyingOpenMeteoBackstop(surface: surface.cached() ?? .loading, winds: windsSnapshot),
            upperWinds: windsSnapshot,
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
            let windsValue = await windSnapshot
            let surfaceValue = await surfaceSnapshot
            return await StarbaseConditions(
                surface: Self.applyingOpenMeteoBackstop(surface: surfaceValue, winds: windsValue),
                upperWinds: windsValue,
                beachAccess: beachSnapshot,
                airspace: airspaceSnapshot
            )
        }
        let windsValue = await windSnapshot
        let surfaceValue = await surfaceSnapshot
        return await StarbaseConditions(
            surface: Self.applyingOpenMeteoBackstop(surface: surfaceValue, winds: windsValue),
            upperWinds: windsValue,
            beachAccess: skippedBeach,
            airspace: airspaceSnapshot
        )
    }

    /// Fill still-nil surface temperature, wind, or visibility from Open-Meteo current values.
    /// Also synthesizes a surface snapshot when NWS fails entirely but Open-Meteo has live data.
    public static func applyingOpenMeteoBackstop(
        surface: FeedSnapshot<SurfaceWeather>,
        winds: FeedSnapshot<WindProfile>
    ) -> FeedSnapshot<SurfaceWeather> {
        guard let profile = winds.value else { return surface }
        if var weather = surface.value {
            weather = filling(weather, from: profile)
            return FeedSnapshot(
                value: weather,
                lastUpdated: surface.lastUpdated,
                state: surface.state,
                message: surface.message
            )
        }
        guard hasOpenMeteoSurface(profile) else { return surface }
        let synthesized = filling(
            SurfaceWeather(stationID: "Open-Meteo", summary: ""),
            from: profile
        )
        return FeedSnapshot(
            value: synthesized,
            lastUpdated: winds.lastUpdated,
            state: winds.state == .loading ? .revalidated : winds.state,
            message: winds.message
        )
    }

    static func filling(_ weather: SurfaceWeather, from profile: WindProfile) -> SurfaceWeather {
        var filled = weather
        if filled.temperatureFahrenheit == nil, let celsius = profile.surfaceTemperatureCelsius {
            filled.temperatureFahrenheit = Units.fahrenheit(fromCelsius: celsius)
        }
        if filled.windSpeedMPH == nil, let knots = profile.surfaceSpeedKnots {
            filled.windSpeedMPH = Units.milesPerHour(fromKnots: knots)
            filled.windDirectionDegrees = profile.surfaceDirectionDegrees
            filled.windGustMPH = profile.surfaceGustKnots.map(Units.milesPerHour(fromKnots:))
        }
        if filled.visibilityMiles == nil, let meters = profile.surfaceVisibilityMeters {
            filled.visibilityMiles = Units.statuteMiles(fromMeters: meters)
        }
        if filled.observedAt == nil {
            filled.observedAt = profile.observedAt
        }
        return filled
    }

    private static func hasOpenMeteoSurface(_ profile: WindProfile) -> Bool {
        profile.surfaceTemperatureCelsius != nil
            || profile.surfaceSpeedKnots != nil
            || profile.surfaceVisibilityMeters != nil
    }

    private var skippedBeach: FeedSnapshot<BeachAccess> {
        FeedSnapshot(value: nil, lastUpdated: nil, state: .fresh, message: nil)
    }

    private func beachSnapshot(cached: Bool) -> FeedSnapshot<BeachAccess> {
        guard site.isStarbase else { return skippedBeach }
        return beach.cached() ?? .loading
    }
}
