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
    public var orbit: String?
    public var pad: String?
    public var location: String?
    public var net: Date?
    public var windowStart: Date?
    public var windowEnd: Date?
    public var status: LaunchStatus
    /// Informational only. Webcast pages are not opened or scraped.
    public var webcastExpected: Bool

    public init(
        id: String,
        name: String,
        provider: String,
        providerID: Int? = nil,
        vehicle: String? = nil,
        mission: String? = nil,
        orbit: String? = nil,
        pad: String? = nil,
        location: String? = nil,
        net: Date? = nil,
        windowStart: Date? = nil,
        windowEnd: Date? = nil,
        status: LaunchStatus,
        webcastExpected: Bool = false
    ) {
        self.id = id
        self.name = name
        self.provider = provider
        self.providerID = providerID
        self.vehicle = vehicle
        self.mission = mission
        self.orbit = orbit
        self.pad = pad
        self.location = location
        self.net = net
        self.windowStart = windowStart
        self.windowEnd = windowEnd
        self.status = status
        self.webcastExpected = webcastExpected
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
