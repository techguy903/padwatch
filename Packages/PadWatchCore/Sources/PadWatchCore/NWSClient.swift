import Foundation

public struct NWSClient: Sendable {
    public static let cacheKey = "nws.starbase.surface.v1"
    public static let freshTTL: TimeInterval = 5 * 60
    /// Skip a station whose latest observation is older than this.
    public static let observationMaxAge: TimeInterval = 2 * 60 * 60
    public static let maxCandidateStations = 5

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

    /// Preferred station first when it is listed or looks like a valid ID, then nearest stations, capped at 5.
    public static func candidateStationIDs(
        preferredStationID: String,
        identifiers: [String],
        limit: Int = maxCandidateStations
    ) -> [String] {
        var seen = Set<String>()
        var result: [String] = []

        func append(_ raw: String) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard isValidStationID(trimmed) else { return }
            let key = trimmed.uppercased()
            guard seen.insert(key).inserted else { return }
            result.append(trimmed)
        }

        let preferred = preferredStationID.trimmingCharacters(in: .whitespacesAndNewlines)
        if isValidStationID(preferred) {
            if let listed = identifiers.first(where: { $0.caseInsensitiveCompare(preferred) == .orderedSame }) {
                append(listed)
            } else {
                append(preferred)
            }
        }
        for identifier in identifiers {
            append(identifier)
            if result.count >= max(limit, 0) { break }
        }
        return Array(result.prefix(max(limit, 0)))
    }

    public static func isValidStationID(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (3...6).contains(trimmed.count) else { return false }
        return trimmed.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }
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
        let candidates = try await candidateStations(from: stationsURL)
        guard !candidates.isEmpty else { throw FeedError.unparsed }

        async let alertsTask = activeAlerts()
        var merged: SurfaceWeather?
        for stationID in candidates {
            do {
                let observation = try await observation(for: stationID)
                if isStale(observation) { continue }
                let weather = Self.combine(stationID: stationID, observation: observation, alerts: [])
                if let current = merged {
                    merged = Self.filling(current, from: weather)
                } else {
                    merged = weather
                }
                if let merged, Self.hasTemperatureWindAndVisibility(merged) {
                    break
                }
            } catch {
                continue
            }
        }

        let alertsValue = try await alertsTask
        guard var weather = merged else { throw FeedError.unparsed }
        weather.alerts = alertsValue
        return weather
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

    private func candidateStations(from url: URL) async throws -> [String] {
        var request = URLRequest(url: url)
        request.setValue("application/geo+json, application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http.data(for: request)
        let body = try HTTP.validate(response, data: data)
        let stations = try JSONDecoder().decode(StationsDocument.self, from: body)
        let identifiers = stations.features.map(\.properties.stationIdentifier).filter { !$0.isEmpty }
        return Self.candidateStationIDs(preferredStationID: preferredStationID, identifiers: identifiers)
    }

    fileprivate func observation(for stationID: String) async throws -> ObservationProperties {
        let url = URLLiteral.make("https://api.weather.gov/stations/\(stationID)/observations/latest")
        var request = URLRequest(url: url)
        request.setValue("application/geo+json, application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http.data(for: request)
        let body = try HTTP.validate(response, data: data)
        return try JSONDecoder().decode(ObservationDocument.self, from: body).properties
    }

    fileprivate func isStale(_ observation: ObservationProperties) -> Bool {
        guard let stamp = observation.timestamp.flatMap(FeedCoding.date(from:)) else { return false }
        return now().timeIntervalSince(stamp) > Self.observationMaxAge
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
        let structuredCelsius = observation.temperature?.value
        let recoveredCelsius = structuredCelsius ?? observation.rawMessage.flatMap(METARParser.temperatureCelsius(from:))
        return SurfaceWeather(
            stationID: stationID,
            summary: summary,
            temperatureFahrenheit: recoveredCelsius.map(Units.fahrenheit(fromCelsius:)),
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

    /// Keep valid primary fields and fill still-missing temperature, wind, visibility, and condition.
    /// Wind speed, direction, and gust stay together from the same station.
    static func filling(_ primary: SurfaceWeather, from next: SurfaceWeather) -> SurfaceWeather {
        var merged = primary
        if merged.temperatureFahrenheit == nil {
            merged.temperatureFahrenheit = next.temperatureFahrenheit
        }
        if merged.windSpeedMPH == nil, next.windSpeedMPH != nil {
            merged.windSpeedMPH = next.windSpeedMPH
            merged.windDirectionDegrees = next.windDirectionDegrees
            merged.windGustMPH = next.windGustMPH
        }
        if merged.visibilityMiles == nil {
            merged.visibilityMiles = next.visibilityMiles
        }
        if merged.summary.isEmpty, !next.summary.isEmpty {
            merged.summary = next.summary
        }
        if merged.humidityPercent == nil {
            merged.humidityPercent = next.humidityPercent
        }
        if merged.observedAt == nil {
            merged.observedAt = next.observedAt
        }
        return merged
    }

    static func hasTemperatureWindAndVisibility(_ weather: SurfaceWeather) -> Bool {
        weather.temperatureFahrenheit != nil
            && weather.windSpeedMPH != nil
            && weather.visibilityMiles != nil
    }
}

/// Parses METAR temperature from NWS `rawMessage` when structured fields are QC-null.
enum METARParser {
    static func temperatureCelsius(from rawMessage: String) -> Double? {
        let raw = rawMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if let precise = remarkTenthsCelsius(raw) {
            return precise
        }
        return bodyWholeCelsius(raw)
    }

    /// `T01950115` in RMK: tenths of °C. Sign digit 1 means negative. `T0000` is a valid 0°C.
    private static func remarkTenthsCelsius(_ raw: String) -> Double? {
        let haystack: String
        if let range = raw.range(of: " RMK ") {
            haystack = String(raw[range.upperBound...])
        } else {
            haystack = raw
        }
        guard let match = haystack.range(of: #"T([01])(\d{3})(?:[01]\d{3})?"#, options: .regularExpression) else {
            return nil
        }
        let token = String(haystack[match])
        let digits = token.dropFirst()
        guard digits.count >= 4 else { return nil }
        let signChar = digits[digits.startIndex]
        let tenthsStart = digits.index(digits.startIndex, offsetBy: 1)
        let tenthsEnd = digits.index(tenthsStart, offsetBy: 3)
        guard let tenths = Int(digits[tenthsStart..<tenthsEnd]) else { return nil }
        let magnitude = Double(tenths) / 10.0
        return signChar == "1" ? -magnitude : magnitude
    }

    /// Body group such as `20/12`, `M02/M05`, or `00/M01`. Zero is a valid temperature.
    private static func bodyWholeCelsius(_ raw: String) -> Double? {
        let body: String
        if let range = raw.range(of: " RMK ") {
            body = String(raw[..<range.lowerBound])
        } else {
            body = raw
        }
        guard let match = body.range(of: #"(?:^|\s)(M?\d{2})/(M?\d{2}|//)(?:\s|$)"#, options: .regularExpression) else {
            return nil
        }
        let token = body[match].trimmingCharacters(in: .whitespacesAndNewlines)
        let temperature = token.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return parseSignedWholeCelsius(temperature)
    }

    private static func parseSignedWholeCelsius(_ token: String) -> Double? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("M") {
            guard let value = Double(trimmed.dropFirst()) else { return nil }
            return -value
        }
        return Double(trimmed)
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
    var rawMessage: String?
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
