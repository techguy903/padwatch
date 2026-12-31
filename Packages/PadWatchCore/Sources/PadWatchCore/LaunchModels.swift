import Foundation

public enum LaunchStatus: String, Codable, Equatable, Sendable {
    case go
    case hold
    case scrubbed
    case tbd
    case inFlight
    case success
    case failure
    case unknown

    public var pillText: String {
        switch self {
        case .go: return "GO"
        case .hold: return "HOLD"
        case .scrubbed: return "SCRUBBED"
        case .tbd: return "TBD"
        case .inFlight: return "IN FLIGHT"
        case .success: return "SUCCESS"
        case .failure: return "FAILURE"
        case .unknown: return "UNKNOWN"
        }
    }

    public static func from(id: Int?, abbrev: String?, name: String?) -> LaunchStatus {
        let blob = "\(abbrev ?? "") \(name ?? "")".lowercased()
        if blob.contains("scrub") { return .scrubbed }
        switch id {
        case 1: return .go
        case 2, 8: return .tbd
        case 3: return .success
        case 4, 7: return .failure
        case 5: return .hold
        case 6: return .inFlight
        default:
            if blob.contains("hold") { return .hold }
            if blob.contains("in flight") || blob.contains("inflight") { return .inFlight }
            if blob.contains("success") { return .success }
            if blob.contains("fail") { return .failure }
            if blob == " go" || blob.hasPrefix("go ") || blob.contains(" go") { return .go }
            return .unknown
        }
    }
}

public struct Launch: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var provider: String
    public var providerID: Int?
    public var vehicle: String?
    public var mission: String?
    /// Launch Library `mission.description`. Older cached snapshots omit this key.
    public var missionDescription: String?
    /// Launch Library `mission.type`. Older cached snapshots omit this key.
    public var missionType: String?
    public var orbit: String?
    public var pad: String?
    public var location: String?
    /// Launch Library pad latitude. Missing on older cached schedules.
    public var padLatitude: Double?
    /// Launch Library pad longitude. Missing on older cached schedules.
    public var padLongitude: Double?
    public var net: Date?
    public var windowStart: Date?
    public var windowEnd: Date?
    public var status: LaunchStatus
    /// True when Launch Library reports `webcast_live`.
    public var webcastExpected: Bool
    /// Direct HTTPS HLS playlist discovered on the launch webcast metadata, if any.
    public var webcastHLSURL: URL?
    /// X broadcast id from `x.com/i/broadcasts/<id>` or `twitter.com/i/broadcasts/<id>`.
    public var webcastBroadcastID: String?
    /// True when a listed webcast is marked live, even if `webcast_live` is absent.
    public var webcastStreamLive: Bool

    public init(
        id: String,
        name: String,
        provider: String,
        providerID: Int? = nil,
        vehicle: String? = nil,
        mission: String? = nil,
        missionDescription: String? = nil,
        missionType: String? = nil,
        orbit: String? = nil,
        pad: String? = nil,
        location: String? = nil,
        padLatitude: Double? = nil,
        padLongitude: Double? = nil,
        net: Date? = nil,
        windowStart: Date? = nil,
        windowEnd: Date? = nil,
        status: LaunchStatus,
        webcastExpected: Bool = false,
        webcastHLSURL: URL? = nil,
        webcastBroadcastID: String? = nil,
        webcastStreamLive: Bool = false
    ) {
        self.id = id
        self.name = name
        self.provider = provider
        self.providerID = providerID
        self.vehicle = vehicle
        self.mission = mission
        self.missionDescription = missionDescription
        self.missionType = missionType
        self.orbit = orbit
        self.pad = pad
        self.location = location
        self.padLatitude = padLatitude
        self.padLongitude = padLongitude
        self.net = net
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.status = status
        self.webcastExpected = webcastExpected
        self.webcastHLSURL = webcastHLSURL
        self.webcastBroadcastID = webcastBroadcastID
        self.webcastStreamLive = webcastStreamLive
    }

    public var hasLiveWebcastHint: Bool {
        webcastExpected || webcastStreamLive
    }

    /// Compact mission purpose for the Home Upcoming card subtitle.
    /// Distills Launch Library boilerplate into a short purpose phrase, then
    /// falls back to `missionType · orbit`.
    public var missionSummary: String? {
        MissionPurpose.summary(
            description: missionDescription,
            type: missionType,
            orbit: orbit
        )
    }

    enum CodingKeys: String, CodingKey {
        case id, name, provider, providerID, vehicle, mission, missionDescription, missionType, orbit, pad, location
        case padLatitude, padLongitude
        case net, windowStart, windowEnd, status
        case webcastExpected, webcastHLSURL, webcastBroadcastID, webcastStreamLive
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        provider = try container.decode(String.self, forKey: .provider)
        providerID = try container.decodeIfPresent(Int.self, forKey: .providerID)
        vehicle = try container.decodeIfPresent(String.self, forKey: .vehicle)
        mission = try container.decodeIfPresent(String.self, forKey: .mission)
        missionDescription = try container.decodeIfPresent(String.self, forKey: .missionDescription)
        missionType = try container.decodeIfPresent(String.self, forKey: .missionType)
        orbit = try container.decodeIfPresent(String.self, forKey: .orbit)
        pad = try container.decodeIfPresent(String.self, forKey: .pad)
        location = try container.decodeIfPresent(String.self, forKey: .location)
        padLatitude = try container.decodeIfPresent(Double.self, forKey: .padLatitude)
        padLongitude = try container.decodeIfPresent(Double.self, forKey: .padLongitude)
        net = try container.decodeIfPresent(Date.self, forKey: .net)
        windowStart = try container.decodeIfPresent(Date.self, forKey: .windowStart)
        windowEnd = try container.decodeIfPresent(Date.self, forKey: .windowEnd)
        status = try container.decode(LaunchStatus.self, forKey: .status)
        webcastExpected = try container.decodeIfPresent(Bool.self, forKey: .webcastExpected) ?? false
        webcastHLSURL = try container.decodeIfPresent(URL.self, forKey: .webcastHLSURL)
        webcastBroadcastID = try container.decodeIfPresent(String.self, forKey: .webcastBroadcastID)
        webcastStreamLive = try container.decodeIfPresent(Bool.self, forKey: .webcastStreamLive) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(provider, forKey: .provider)
        try container.encodeIfPresent(providerID, forKey: .providerID)
        try container.encodeIfPresent(vehicle, forKey: .vehicle)
        try container.encodeIfPresent(mission, forKey: .mission)
        try container.encodeIfPresent(missionDescription, forKey: .missionDescription)
        try container.encodeIfPresent(missionType, forKey: .missionType)
        try container.encodeIfPresent(orbit, forKey: .orbit)
        try container.encodeIfPresent(pad, forKey: .pad)
        try container.encodeIfPresent(location, forKey: .location)
        try container.encodeIfPresent(padLatitude, forKey: .padLatitude)
        try container.encodeIfPresent(padLongitude, forKey: .padLongitude)
        try container.encodeIfPresent(net, forKey: .net)
        try container.encodeIfPresent(windowStart, forKey: .windowStart)
        try container.encodeIfPresent(windowEnd, forKey: .windowEnd)
        try container.encode(status, forKey: .status)
        try container.encode(webcastExpected, forKey: .webcastExpected)
        try container.encodeIfPresent(webcastHLSURL, forKey: .webcastHLSURL)
        try container.encodeIfPresent(webcastBroadcastID, forKey: .webcastBroadcastID)
        try container.encode(webcastStreamLive, forKey: .webcastStreamLive)
    }
}

/// Shared compact-summary helpers for Launch Library mission text and NASA+ blurbs.
public enum MissionPurpose {
    /// Target length for a distilled Upcoming purpose phrase.
    public static let conciseLimit = 65
    /// Hard cap used when trimming a long first sentence at a word or clause.
    public static let trimLimit = 70

    /// Distilled purpose phrase from `description`, falling back to `[type, orbit]`.
    public static func summary(description: String?, type: String?, orbit: String?) -> String? {
        if let phrase = concisePhrase(from: description) {
            return phrase
        }
        let parts = [type, orbit].compactMap(nonEmpty)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// First sentence of `description` after stripping leading `Note:` lines.
    /// Falls back to `[type, orbit]` joined by ` · ` when the description is missing.
    public static func firstSentence(from raw: String?) -> String? {
        guard let cleaned = cleanedBody(from: raw) else { return nil }
        return sentence(in: cleaned)
    }

    /// Turns a Launch Library or NASA+ blurb into a short, scannable purpose phrase.
    public static func concisePhrase(from raw: String?) -> String? {
        guard let sentence = firstSentence(from: raw) else { return nil }
        if let mapped = mappedPurpose(in: sentence) {
            return mapped
        }
        let stripped = stripFillers(from: sentence)
        let trimmed = dropTrailingPunctuation(stripped)
        guard !trimmed.isEmpty else { return nil }
        return clip(trimmed, limit: trimLimit)
    }

    private static func cleanedBody(from raw: String?) -> String? {
        guard let raw else { return nil }
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var lines = normalized.components(separatedBy: "\n")
        while let first = lines.first {
            let trimmed = first.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                lines.removeFirst()
                continue
            }
            if trimmed.lowercased().hasPrefix("note:") {
                lines.removeFirst()
                continue
            }
            break
        }
        let collapsed = lines
            .joined(separator: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? nil : collapsed
    }

    private static func sentence(in text: String) -> String {
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "." || character == "!" || character == "?" {
                let nextIndex = index + 1
                if nextIndex >= characters.count {
                    return String(characters[0...index]).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if characters[nextIndex].isWhitespace, !isAbbreviation(endingAt: index, in: characters) {
                    return String(characters[0...index]).trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            index += 1
        }
        return text
    }

    /// Avoids splitting on initials and short titles such as `U.S.` or `Dr.`.
    private static func isAbbreviation(endingAt periodIndex: Int, in characters: [Character]) -> Bool {
        guard periodIndex > 0, characters[periodIndex] == "." else { return false }
        var start = periodIndex - 1
        while start >= 0, characters[start].isLetter {
            start -= 1
        }
        let token = String(characters[(start + 1)..<periodIndex])
        guard !token.isEmpty else { return false }
        if token.count == 1 { return true }
        let known: Set<String> = ["dr", "mr", "mrs", "ms", "prof", "sr", "jr", "st", "vs", "etc", "approx"]
        return known.contains(token.lowercased())
    }

    private static func mappedPurpose(in sentence: String) -> String? {
        let haystack = sentence.lowercased()
        if haystack.contains("starshield") {
            return "Space Force Starshield satellites"
        }
        if haystack.contains("amazon leo") || haystack.contains("project kuiper") || haystack.contains("kuiper systems") {
            return "Low Earth Orbit broadband internet satellites"
        }
        if haystack.contains("starlink") {
            return "Starlink broadband satellites"
        }
        if haystack.contains("national reconnaissance office")
            || haystack.contains("nrol")
            || (haystack.contains("reconnaissance") && haystack.contains("satellite")) {
            return "NRO reconnaissance satellites"
        }
        return nil
    }

    private static func stripFillers(from sentence: String) -> String {
        var text = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = [
            "a mission to ",
            "launch of ",
            "this mission will ",
            "this launch will ",
            "the mission will ",
            "the launch will "
        ]
        var changed = true
        while changed {
            changed = false
            let lowered = text.lowercased()
            if lowered.hasPrefix("note:") {
                if let range = text.range(of: ".") {
                    text = String(text[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                    changed = true
                    continue
                }
            }
            for prefix in prefixes where lowered.hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                changed = true
                break
            }
        }
        return capitalizeFirst(text)
    }

    private static func dropTrailingPunctuation(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while let last = trimmed.last, last == "." || last == "!" || last == "?" {
            trimmed.removeLast()
            trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    private static func clip(_ text: String, limit: Int) -> String {
        guard text.count > limit else { return text }
        let window = String(text.prefix(limit))
        if let clause = lastBoundary(in: window, marks: [",", ";", "—", "–", "-"]) {
            return dropTrailingPunctuation(clause)
        }
        if let space = window.lastIndex(of: " ") {
            let clipped = String(window[..<space]).trimmingCharacters(in: .whitespacesAndNewlines)
            if clipped.count >= 24 {
                return dropTrailingPunctuation(clipped)
            }
        }
        return dropTrailingPunctuation(window)
    }

    private static func lastBoundary(in window: String, marks: [Character]) -> String? {
        var index = window.endIndex
        while index > window.startIndex {
            index = window.index(before: index)
            if marks.contains(window[index]) {
                let candidate = String(window[..<index]).trimmingCharacters(in: .whitespacesAndNewlines)
                if candidate.count >= 24 {
                    return candidate
                }
            }
        }
        return nil
    }

    private static func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

public struct LaunchSchedule: Codable, Equatable, Sendable {
    public var launches: [Launch]

    public init(launches: [Launch]) {
        self.launches = launches
    }
}

public enum LaunchFilter {
    /// Keeps SpaceX launches that are not explicitly suborbital.
    /// A missing orbit stays in the list because upcoming records often omit it.
    /// Explicit suborbital orbits are dropped.
    public static func isOrbitalSpaceX(_ launch: Launch) -> Bool {
        let provider = launch.provider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isSpaceX = provider == "spacex" || launch.providerID == 121
        guard isSpaceX else { return false }
        guard let orbit = launch.orbit?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !orbit.isEmpty else {
            return true
        }
        if orbit == "sub" || orbit == "so" || orbit.contains("suborbital") {
            return false
        }
        return true
    }

    public static func sorted(_ launches: [Launch]) -> [Launch] {
        launches.sorted { lhs, rhs in
            switch (lhs.net, rhs.net) {
            case let (left?, right?):
                if left != right { return left < right }
                return lhs.name < rhs.name
            case (nil, .some):
                return false
            case (.some, nil):
                return true
            case (nil, nil):
                return lhs.name < rhs.name
            }
        }
    }
}

public enum HeroSelection {
    /// Prefers an in-flight launch, then the soonest future NET, then the most recent past NET.
    public static func hero(in launches: [Launch], now: Date) -> Launch? {
        let inFlight = launches
            .filter { $0.status == .inFlight }
            .sorted { ($0.net ?? .distantPast) > ($1.net ?? .distantPast) }
        if let current = inFlight.first { return current }

        let dated = launches.compactMap { launch -> (Launch, Date)? in
            guard let net = launch.net else { return nil }
            return (launch, net)
        }
        if let upcoming = dated.filter({ $0.1 >= now }).sorted(by: { $0.1 < $1.1 }).first?.0 {
            return upcoming
        }
        if let recent = dated.sorted(by: { $0.1 > $1.1 }).first?.0 {
            return recent
        }
        return launches.first
    }
}

public struct CountdownSnapshot: Equatable, Sendable {
    public enum Mode: String, Equatable, Sendable {
        case tMinus
        case live
        case tPlus
        case pending
    }

    public var mode: Mode
    public var days: Int
    public var hours: Int
    public var minutes: Int
    public var seconds: Int
    public var signText: String
    public var digitsText: String
    public var heroText: String
    public var netLocalText: String
    public var netUTCText: String

    public init(
        mode: Mode,
        days: Int,
        hours: Int,
        minutes: Int,
        seconds: Int,
        signText: String,
        digitsText: String,
        heroText: String,
        netLocalText: String,
        netUTCText: String
    ) {
        self.mode = mode
        self.days = days
        self.hours = hours
        self.minutes = minutes
        self.seconds = seconds
        self.signText = signText
        self.digitsText = digitsText
        self.heroText = heroText
        self.netLocalText = netLocalText
        self.netUTCText = netUTCText
    }
}

public struct CountdownCalculator: Sendable {
    public init() {}

    public func snapshot(launch: Launch, now: Date, timeZone: TimeZone) -> CountdownSnapshot {
        if launch.status == .inFlight {
            return make(mode: .live, net: launch.net, now: now, timeZone: timeZone)
        }
        if launch.status == .go, let net = launch.net, now >= net {
            if let windowEnd = launch.windowEnd, now <= windowEnd {
                return make(mode: .live, net: net, now: now, timeZone: timeZone)
            }
        }
        guard let net = launch.net else {
            return make(mode: .pending, net: nil, now: now, timeZone: timeZone)
        }
        if now < net {
            return make(mode: .tMinus, net: net, now: now, timeZone: timeZone)
        }
        return make(mode: .tPlus, net: net, now: now, timeZone: timeZone)
    }

    private func make(mode: CountdownSnapshot.Mode, net: Date?, now: Date, timeZone: TimeZone) -> CountdownSnapshot {
        let components = components(from: net, now: now, mode: mode)
        let sign: String
        let digits: String
        switch mode {
        case .live:
            sign = "LIVE"
            digits = ""
        case .pending:
            sign = "TBD"
            digits = ""
        case .tMinus, .tPlus:
            sign = mode == .tMinus ? "T-" : "T+"
            if components.days > 0 {
                digits = String(format: "%dd %02d:%02d:%02d", components.days, components.hours, components.minutes, components.seconds)
            } else {
                digits = String(format: "%02d:%02d:%02d", components.hours, components.minutes, components.seconds)
            }
        }
        let hero = digits.isEmpty ? sign : "\(sign) \(digits)"
        return CountdownSnapshot(
            mode: mode,
            days: components.days,
            hours: components.hours,
            minutes: components.minutes,
            seconds: components.seconds,
            signText: sign,
            digitsText: digits,
            heroText: hero,
            netLocalText: format(net, timeZone: timeZone),
            netUTCText: format(net, timeZone: TimeZone(secondsFromGMT: 0) ?? .gmt)
        )
    }

    private func components(from net: Date?, now: Date, mode: CountdownSnapshot.Mode) -> (days: Int, hours: Int, minutes: Int, seconds: Int) {
        guard let net, mode == .tMinus || mode == .tPlus else {
            return (0, 0, 0, 0)
        }
        let interval = abs(now.timeIntervalSince(net))
        let total = max(0, Int(interval.rounded(.down)))
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        let seconds = total % 60
        return (days, hours, minutes, seconds)
    }

    private func format(_ date: Date?, timeZone: TimeZone) -> String {
        guard let date else { return "NET unavailable" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "MMM d, yyyy  h:mm:ss a zzz"
        return formatter.string(from: date)
    }
}
