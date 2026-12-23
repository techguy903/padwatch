import Foundation

/// Loads the four Starbase feeds independently. One failure cannot clear the others.
public struct StarbaseConditionsClient: Sendable {
    public var surface: NWSClient
    public var winds: OpenMeteoClient
    public var beach: BeachAccessClient
    public var airspace: TFRClient

    public init(surface: NWSClient, winds: OpenMeteoClient, beach: BeachAccessClient, airspace: TFRClient) {
        self.surface = surface
        self.winds = winds
        self.beach = beach
        self.airspace = airspace
    }

    public func cached() -> StarbaseConditions {
        StarbaseConditions(
            surface: surface.cached() ?? .loading,
            upperWinds: winds.cached() ?? .loading,
            beachAccess: beach.cached() ?? .loading,
            airspace: airspace.cached() ?? .loading
        )
    }

    public func load(forceRevalidate: Bool = false) async -> StarbaseConditions {
        async let surfaceSnapshot = surface.load(forceRevalidate: forceRevalidate)
        async let windSnapshot = winds.load(forceRevalidate: forceRevalidate)
        async let beachSnapshot = beach.load(forceRevalidate: forceRevalidate)
        async let airspaceSnapshot = airspace.load(forceRevalidate: forceRevalidate)
        return await StarbaseConditions(
            surface: surfaceSnapshot,
            upperWinds: windSnapshot,
            beachAccess: beachSnapshot,
            airspace: airspaceSnapshot
        )
    }
}
