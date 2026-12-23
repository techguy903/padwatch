import Foundation

public struct WeatherAlert: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var event: String
    public var severity: String?
    public var headline: String?

    public init(id: String, event: String, severity: String? = nil, headline: String? = nil) {
        self.id = id
        self.event = event
        self.severity = severity
        self.headline = headline
    }
}

public struct SurfaceWeather: Codable, Equatable, Sendable {
    public var stationID: String
    public var summary: String
    public var temperatureFahrenheit: Double?
    public var windSpeedMPH: Double?
    public var windGustMPH: Double?
    public var windDirectionDegrees: Double?
    public var humidityPercent: Double?
    public var alerts: [WeatherAlert]
    public var observedAt: Date?

    public init(
        stationID: String,
        summary: String,
        temperatureFahrenheit: Double? = nil,
        windSpeedMPH: Double? = nil,
        windGustMPH: Double? = nil,
        windDirectionDegrees: Double? = nil,
        humidityPercent: Double? = nil,
        alerts: [WeatherAlert] = [],
        observedAt: Date? = nil
    ) {
        self.stationID = stationID
        self.summary = summary
        self.temperatureFahrenheit = temperatureFahrenheit
        self.windSpeedMPH = windSpeedMPH
        self.windGustMPH = windGustMPH
        self.windDirectionDegrees = windDirectionDegrees
        self.humidityPercent = humidityPercent
        self.alerts = alerts
        self.observedAt = observedAt
    }

    public var windLine: String {
        guard let windSpeedMPH else { return "Wind unavailable" }
        let direction = windDirectionDegrees.map { Compass.cardinal(degrees: $0) }
        let speed = String(format: "%.0f mph", windSpeedMPH)
        let gust = windGustMPH.map { String(format: " gust %.0f", $0) } ?? ""
        if let direction {
            return "\(direction) \(speed)\(gust)"
        }
        return "\(speed)\(gust)"
    }

    public var temperatureHeadline: String {
        guard let temperatureFahrenheit else { return "Temperature unavailable" }
        return String(format: "%.0f°F", temperatureFahrenheit)
    }

    public var conditionLine: String {
        summary.isEmpty ? "Condition unavailable" : summary
    }

    public var humidityLine: String {
        guard let humidityPercent else { return "Humidity unavailable" }
        return String(format: "Humidity %.0f%%", humidityPercent)
    }

    public var temperatureLine: String {
        guard let temperatureFahrenheit else { return summary.isEmpty ? "Temperature unavailable" : summary }
        let temp = String(format: "%.0f°F", temperatureFahrenheit)
        if summary.isEmpty { return temp }
        return "\(temp) · \(summary)"
    }

    public var alertLine: String {
        if alerts.isEmpty { return "No active alerts" }
        return alerts.map(\.event).joined(separator: ", ")
    }
}

public struct WindLevel: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var speedKnots: Double?
    public var directionDegrees: Double?

    public init(id: String, label: String, speedKnots: Double? = nil, directionDegrees: Double? = nil) {
        self.id = id
        self.label = label
        self.speedKnots = speedKnots
        self.directionDegrees = directionDegrees
    }

    public var line: String {
        guard let speedKnots else { return "\(label) —" }
        let direction = directionDegrees.map { Compass.cardinal(degrees: $0) + " " } ?? ""
        return "\(label) \(direction)\(String(format: "%.0f kt", speedKnots))"
    }
}

public struct WindProfile: Codable, Equatable, Sendable {
    public var surfaceSpeedKnots: Double?
    public var surfaceGustKnots: Double?
    public var surfaceDirectionDegrees: Double?
    public var upperLevels: [WindLevel]
    public var observedAt: Date?

    public init(
        surfaceSpeedKnots: Double? = nil,
        surfaceGustKnots: Double? = nil,
        surfaceDirectionDegrees: Double? = nil,
        upperLevels: [WindLevel] = [],
        observedAt: Date? = nil
    ) {
        self.surfaceSpeedKnots = surfaceSpeedKnots
        self.surfaceGustKnots = surfaceGustKnots
        self.surfaceDirectionDegrees = surfaceDirectionDegrees
        self.upperLevels = upperLevels
        self.observedAt = observedAt
    }

    public var surfaceLine: String {
        guard let surfaceSpeedKnots else { return "Surface wind unavailable" }
        let direction = surfaceDirectionDegrees.map { Compass.cardinal(degrees: $0) + " " } ?? ""
        let gust = surfaceGustKnots.map { String(format: " / %.0f kt gust", $0) } ?? ""
        return "\(direction)\(String(format: "%.0f kt", surfaceSpeedKnots))\(gust)"
    }
}

public enum AccessState: String, Codable, Equatable, Sendable {
    case open
    case closed
    case restricted
    case unknown

    public var label: String {
        switch self {
        case .open: return "Open"
        case .closed: return "Closed"
        case .restricted: return "Restricted"
        case .unknown: return "Unknown"
        }
    }
}

public struct BeachAccess: Codable, Equatable, Sendable {
    public var beach: AccessState
    public var road: AccessState
    public var headline: String
    public var windows: [String]
    public var detail: String?

    public init(
        beach: AccessState,
        road: AccessState,
        headline: String,
        windows: [String] = [],
        detail: String? = nil
    ) {
        self.beach = beach
        self.road = road
        self.headline = headline
        self.windows = windows
        self.detail = detail
    }

    public var isEmptyParse: Bool {
        beach == .unknown && road == .unknown && windows.isEmpty && headline.isEmpty && detail == nil
    }

    public var summaryLine: String {
        if headline.isEmpty {
            return "Beach \(beach.label.lowercased()) · Road \(road.label.lowercased())"
        }
        return headline
    }
}

public enum TFRKind: String, Codable, Equatable, Sendable {
    case spaceOperations
    case hazards
    case security
    case other

    public static func from(type: String?) -> TFRKind {
        switch (type ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "SPACE OPERATIONS": return .spaceOperations
        case "HAZARDS": return .hazards
        case "SECURITY": return .security
        default: return .other
        }
    }
}

public struct TFRNotice: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var kind: TFRKind
    public var title: String
    public var detail: String

    public init(id: String, kind: TFRKind, title: String, detail: String) {
        self.id = id
        self.kind = kind
        self.title = title
        self.detail = detail
    }
}

public struct AirspaceStatus: Codable, Equatable, Sendable {
    public var activeCount: Int
    public var launchHazardActive: Bool
    public var summary: String
    public var notices: [TFRNotice]

    public init(activeCount: Int, launchHazardActive: Bool, summary: String, notices: [TFRNotice]) {
        self.activeCount = activeCount
        self.launchHazardActive = launchHazardActive
        self.summary = summary
        self.notices = notices
    }
}

public struct StarbaseConditions: Equatable, Sendable {
    public var surface: FeedSnapshot<SurfaceWeather>
    public var upperWinds: FeedSnapshot<WindProfile>
    public var beachAccess: FeedSnapshot<BeachAccess>
    public var airspace: FeedSnapshot<AirspaceStatus>

    public init(
        surface: FeedSnapshot<SurfaceWeather>,
        upperWinds: FeedSnapshot<WindProfile>,
        beachAccess: FeedSnapshot<BeachAccess>,
        airspace: FeedSnapshot<AirspaceStatus>
    ) {
        self.surface = surface
        self.upperWinds = upperWinds
        self.beachAccess = beachAccess
        self.airspace = airspace
    }

    public static var loading: StarbaseConditions {
        StarbaseConditions(
            surface: .loading,
            upperWinds: .loading,
            beachAccess: .loading,
            airspace: .loading
        )
    }
}
