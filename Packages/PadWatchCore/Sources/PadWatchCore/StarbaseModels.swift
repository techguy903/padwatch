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
    public var visibilityMiles: Double?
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
        visibilityMiles: Double? = nil,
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
        self.visibilityMiles = visibilityMiles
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

    public var visibilityHeadline: String {
        guard let visibilityMiles else { return "Unavailable" }
        if visibilityMiles >= 10 {
            return String(format: "%.0f mi", visibilityMiles.rounded())
        }
        return String(format: "%.1f mi", visibilityMiles)
    }

    public var visibilityStatusLine: String {
        guard let visibilityMiles else { return "NWS KBRO" }
        switch visibilityMiles {
        case 10...: return "Clear view"
        case 6..<10: return "Good visibility"
        case 3..<6: return "Reduced"
        default: return "Low visibility"
        }
    }

    /// Native SF Symbol for the Surface card. Nil when the condition is unavailable.
    public func sfSymbolName(isDaytime: Bool = true) -> String? {
        SurfaceWeatherSymbol.name(for: summary, isDaytime: isDaytime)
    }
}

/// Maps NWS / Starbase surface condition text onto native tvOS weather symbols.
public enum SurfaceWeatherSymbol {
    public static func name(for condition: String?, isDaytime: Bool = true) -> String? {
        guard let condition else { return nil }
        let trimmed = condition.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.caseInsensitiveCompare("Condition unavailable") != .orderedSame else {
            return nil
        }
        let haystack = trimmed.lowercased()
        let daytime = isDaytime && !haystack.contains("night")

        if containsAny(haystack, ["thunder", "tstorm", "t-storm", "storm"]) {
            return "cloud.bolt.rain.fill"
        }
        if containsAny(haystack, ["drizzle", "light rain"]) {
            return "cloud.drizzle.fill"
        }
        if containsAny(haystack, ["rain", "shower"]) {
            return "cloud.rain.fill"
        }
        if containsAny(haystack, ["fog", "haze", "mist"]) {
            return "cloud.fog.fill"
        }
        if containsAny(haystack, ["partly cloudy", "partly sunny", "mostly clear", "mostly sunny"]) {
            return daytime ? "cloud.sun.fill" : "cloud.moon.fill"
        }
        if containsAny(haystack, ["overcast", "mostly cloudy", "cloudy"]) {
            return "cloud.fill"
        }
        if containsAny(haystack, ["sunny", "clear", "fair"]) {
            return daytime ? "sun.max.fill" : "moon.stars.fill"
        }
        if containsAny(haystack, ["windy", "breezy", "wind"]) {
            return "wind"
        }
        return daytime ? "cloud.sun.fill" : "cloud.moon.fill"
    }

    /// Local daytime window used when the observation text has no night cue.
    public static func isDaytime(at date: Date, timeZone: TimeZone) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let hour = calendar.component(.hour, from: date)
        return hour >= 6 && hour < 20
    }

    private static func containsAny(_ haystack: String, _ needles: [String]) -> Bool {
        needles.contains { haystack.contains($0) }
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
        return "\(label) \(direction)\(Units.wholeMilesPerHour(fromKnots: speedKnots)) mph"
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
        let gust = surfaceGustKnots.map { " / \(Units.wholeMilesPerHour(fromKnots: $0)) mph gust" } ?? ""
        return "\(direction)\(Units.wholeMilesPerHour(fromKnots: surfaceSpeedKnots)) mph\(gust)"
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
        "Beach \(beach.label)"
    }

    public var roadLine: String {
        switch road {
        case .open: return "Hwy 4 Open"
        case .closed: return "Hwy 4 Closed"
        case .restricted: return "Hwy 4 Delayed"
        case .unknown: return "Hwy 4 Unknown"
        }
    }

    public var compactWindowLine: String? {
        guard let window = windows.first?.trimmingCharacters(in: .whitespacesAndNewlines), !window.isEmpty else {
            return nil
        }
        return BeachWindowFormatter.compact(window)
    }
}

enum BeachWindowFormatter {
    static func compact(_ window: String) -> String {
        let parts = window.components(separatedBy: " to ")
        guard parts.count == 2,
              let start = parse(parts[0]),
              let end = parse(parts[1], fallbackDate: start.dateLabel) else {
            return window
                .replacingOccurrences(of: "Dec. ", with: "Dec ")
                .replacingOccurrences(of: " to ", with: "–")
        }
        let startTime = compactTime(start.time)
        let endTime = compactTime(end.time)
        if start.dateLabel == end.dateLabel {
            return "\(start.dateLabel), \(startTime)–\(endTime)"
        }
        return "\(start.dateLabel), \(startTime)–\(end.dateLabel), \(endTime)"
    }

    private struct Parsed {
        var dateLabel: String
        var time: String
    }

    private static func parse(_ raw: String, fallbackDate: String? = nil) -> Parsed? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokens = trimmed.split(separator: " ").map(String.init)
        guard tokens.count >= 2 else { return nil }
        let period = tokens[tokens.count - 1].uppercased()
        guard period == "AM" || period == "PM" else { return nil }
        let time = "\(tokens[tokens.count - 2]) \(period)"
        let dateTokens = Array(tokens.dropLast(2))
        if dateTokens.isEmpty {
            guard let fallbackDate else { return nil }
            return Parsed(dateLabel: fallbackDate, time: time)
        }
        return Parsed(dateLabel: compactDate(dateTokens), time: time)
    }

    private static func compactDate(_ tokens: [String]) -> String {
        if tokens.count == 1 { return tokens[0] }
        let month = tokens[0].replacingOccurrences(of: ".", with: "")
        let day = tokens[1].replacingOccurrences(of: ",", with: "")
        return "\(month) \(day)"
    }

    private static func compactTime(_ time: String) -> String {
        let parts = time.split(separator: " ")
        guard parts.count == 2 else { return time }
        let clock = String(parts[0])
        let period = String(parts[1])
        if clock.hasSuffix(":00") {
            return "\(clock.dropLast(3)) \(period)"
        }
        return "\(clock) \(period)"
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
