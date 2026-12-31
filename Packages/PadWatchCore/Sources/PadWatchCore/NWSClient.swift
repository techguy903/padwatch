import Foundation

public struct NWSClient: Sendable {
    public static let cacheKey = "nws.starbase.surface.v1"
    public static let freshTTL: TimeInterval = 5 * 60

    public static var pointsURL: URL {
        pointsURL(latitude: StarbaseSite.latitude, longitude: StarbaseSite.longitude, precise: false)
    }

    public static var alertsURL: URL {
        alertsURL(latitude: StarbaseSite.latitude, longitude: StarbaseSite.longitude, precise: false)
    }

    public static func pointsURL(latitude: Double, longitude: Double, precise: Bool = true) -> URL {
        let lat = precise ? LaunchSite.starbase.coordinate(latitude) : StarbaseSite.coordinate(latitude)
        let lon = precise ? LaunchSite.starbase.coordinate(longitude) : StarbaseSite.coordinate(longitude)
        return URLLiteral.make("https://api.weather.gov/points/\(lat),\(lon)")
    }

    public static func alertsURL(latitude: Double, longitude: Double, precise: Bool = true) -> URL {
        let lat = precise ? LaunchSite.starbase.coordinate(latitude) : StarbaseSite.coordinate(latitude)
        let lon = precise ? LaunchSite.starbase.coordinate(longitude) : StarbaseSite.coordinate(longitude)
        var components = URLComponents(string: "https://api.weather.gov/alerts/active")!
        components.queryItems = [
            URLQueryItem(name: "point", value: "\(lat),\(lon)")
        ]
        return components.url!
    }

    public var http: any HTTPFetching
    public var cache: any ResponseCaching
    public var now: @Sendable () -> Date
    public var freshTTL: TimeInterval
    public var preferredStationID: String
    public var latitude: Double
    public var longitude: Double
    public var cacheKey: String
    public var usesPreciseCoordinates: Bool

    public init(
        http: any HTTPFetching,
        cache: any ResponseCaching,
        now: @escaping @Sendable () -> Date = { Date() },
        freshTTL: TimeInterval = NWSClient.freshTTL,
        preferredStationID: String = "KBRO"
    ) {
        self.http = http
        self.cache = cache
        self.now = now
        self.freshTTL = freshTTL
        self.preferredStationID = preferredStationID
        self.latitude = StarbaseSite.latitude
        self.longitude = StarbaseSite.longitude
        self.cacheKey = Self.cacheKey
        self.usesPreciseCoordinates = false
    }

    public init(
        site: LaunchSite,
        http: any HTTPFetching,
        cache: any ResponseCaching,
        now: @escaping @Sendable () -> Date = { Date() },
        freshTTL: TimeInterval = NWSClient.freshTTL
    ) {
        self.http = http
        self.cache = cache
        self.now = now
        self.freshTTL = freshTTL
        self.preferredStationID = site.nwsStationID ?? ""
        self.latitude = site.latitude
        self.longitude = site.longitude
        self.cacheKey = site.surfaceCacheKey
        self.usesPreciseCoordinates = true
    }

    public var pointsURL: URL {
        Self.pointsURL(latitude: latitude, longitude: longitude, precise: usesPreciseCoordinates)
    }

    public var alertsURL: URL {
        Self.alertsURL(latitude: latitude, longitude: longitude, precise: usesPreciseCoordinates)
    }

    public func cached() -> FeedSnapshot<SurfaceWeather>? {
        RevalidatingLoader(cache: cache, now: now).cached(key: cacheKey, ttl: freshTTL)
    }

    public func load(forceRevalidate: Bool = false) async -> FeedSnapshot<SurfaceWeather> {
        await RevalidatingLoader(cache: cache, now: now).load(
            key: cacheKey,
            ttl: freshTTL,
            forceRevalidate: forceRevalidate
        ) {
            try await fetch()
        }
    }

    private func fetch() async throws -> SurfaceWeather {
        if usesPreciseCoordinates, !LaunchSite.isLikelyUnitedStates(latitude: latitude, longitude: longitude) {
            throw FeedError.unparsed
        }
        let stationsURL = try await observationStationsURL()
        let stationID = try await selectStation(from: stationsURL)
        async let observationTask = observation(for: stationID)
        async let alertsTask = activeAlerts()
        let observationValue = try await observationTask
        let alertsValue = try await alertsTask
        return Self.combine(stationID: stationID, observation: observationValue, alerts: alertsValue)
    }

    private func observationStationsURL() async throws -> URL {
        var request = URLRequest(url: pointsURL)
        request.setValue("application/geo+json, application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http.data(for: request)
        let body = try HTTP.validate(response, data: data)
        let points = try JSONDecoder().decode(PointsDocument.self, from: body)
        guard let url = URL(string: points.properties.observationStations) else {
            throw FeedError.undecodable
        }
        return url
    }

    private func selectStation(from url: URL) async throws -> String {
        var request = URLRequest(url: url)
        request.setValue("application/geo+json, application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http.data(for: request)
        let body = try HTTP.validate(response, data: data)
        let stations = try JSONDecoder().decode(StationsDocument.self, from: body)
        let identifiers = stations.features.map(\.properties.stationIdentifier).filter { !$0.isEmpty }
        if !preferredStationID.isEmpty,
           let preferred = identifiers.first(where: { $0.caseInsensitiveCompare(preferredStationID) == .orderedSame }) {
            return preferred
        }
        guard let first = identifiers.first else { throw FeedError.unparsed }
        return first
    }

    private func observation(for stationID: String) async throws -> ObservationProperties {
        let url = URLLiteral.make("https://api.weather.gov/stations/\(stationID)/observations/latest")
        var request = URLRequest(url: url)
        request.setValue("application/geo+json, application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http.data(for: request)
        let body = try HTTP.validate(response, data: data)
        return try JSONDecoder().decode(ObservationDocument.self, from: body).properties
    }

    private func activeAlerts() async throws -> [WeatherAlert] {
        var request = URLRequest(url: alertsURL)
        request.setValue("application/geo+json, application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http.data(for: request)
        let body = try HTTP.validate(response, data: data)
        let document = try JSONDecoder().decode(AlertsDocument.self, from: body)
        return document.features.enumerated().compactMap { index, feature in
            let event = feature.properties.event?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !event.isEmpty else { return nil }
            return WeatherAlert(
                id: feature.properties.id ?? "alert-\(index)",
                event: event,
                severity: feature.properties.severity,
                headline: feature.properties.headline
            )
        }
    }

    fileprivate static func combine(stationID: String, observation: ObservationProperties, alerts: [WeatherAlert]) -> SurfaceWeather {
        let summary = observation.textDescription?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return SurfaceWeather(
            stationID: stationID,
            summary: summary,
            temperatureFahrenheit: observation.temperature?.value.map(Units.fahrenheit(fromCelsius:)),
            windSpeedMPH: observation.windSpeed.flatMap { quantity in
                quantity.value.flatMap { Units.milesPerHour(value: $0, unitCode: quantity.unitCode) }
            },
            windGustMPH: observation.windGust.flatMap { quantity in
                quantity.value.flatMap { Units.milesPerHour(value: $0, unitCode: quantity.unitCode) }
            },
            windDirectionDegrees: observation.windDirection?.value,
            humidityPercent: observation.relativeHumidity?.value,
            visibilityMiles: observation.visibility.flatMap { quantity in
                quantity.value.flatMap { Units.statuteMiles(value: $0, unitCode: quantity.unitCode) }
            },
            alerts: alerts,
            observedAt: observation.timestamp.flatMap(FeedCoding.date(from:))
        )
    }
}

private struct PointsDocument: Decodable {
    struct Properties: Decodable {
        var observationStations: String
    }

    var properties: Properties
}

private struct StationsDocument: Decodable {
    struct Feature: Decodable {
        struct Properties: Decodable {
            var stationIdentifier: String
        }

        var properties: Properties
    }

    var features: [Feature]
}

private struct QuantityDTO: Decodable {
    var unitCode: String?
    var value: Double?
}

private struct ObservationDocument: Decodable {
    var properties: ObservationProperties
}

private struct ObservationProperties: Decodable {
    var timestamp: String?
    var textDescription: String?
    var temperature: QuantityDTO?
    var windSpeed: QuantityDTO?
    var windGust: QuantityDTO?
    var windDirection: QuantityDTO?
    var relativeHumidity: QuantityDTO?
    var visibility: QuantityDTO?
}

private struct AlertsDocument: Decodable {
    struct Feature: Decodable {
        struct Properties: Decodable {
            var id: String?
            var event: String?
            var severity: String?
            var headline: String?
        }

        var properties: Properties
    }

    var features: [Feature]
}
