import Foundation

/// Active launch site used for weather, winds, airspace, and Home copy.
public struct LaunchSite: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var displayName: String
    public var shortName: String
    public var latitude: Double
    public var longitude: Double
    public var nwsStationID: String?
    public var isStarbase: Bool

    public init(
        id: String,
        displayName: String,
        shortName: String,
        latitude: Double,
        longitude: Double,
        nwsStationID: String? = nil,
        isStarbase: Bool = false
    ) {
        self.id = id
        self.displayName = displayName
        self.shortName = shortName
        self.latitude = latitude
        self.longitude = longitude
        self.nwsStationID = nwsStationID
        self.isStarbase = isStarbase
    }

    public static let starbase = LaunchSite(
        id: "starbase",
        displayName: "Starbase, TX",
        shortName: "Starbase",
        latitude: 25.9972,
        longitude: -97.1561,
        nwsStationID: "KBRO",
        isStarbase: true
    )

    public static let capeCanaveral = LaunchSite(
        id: "cape-canaveral",
        displayName: "Cape Canaveral, FL",
        shortName: "Cape Canaveral",
        latitude: 28.5619,
        longitude: -80.5774,
        nwsStationID: "KXMR",
        isStarbase: false
    )

    public static let kennedy = LaunchSite(
        id: "kennedy",
        displayName: "Kennedy Space Center, FL",
        shortName: "KSC",
        latitude: 28.6084,
        longitude: -80.6043,
        nwsStationID: "KTTS",
        isStarbase: false
    )

    public static let vandenberg = LaunchSite(
        id: "vandenberg",
        displayName: "Vandenberg, CA",
        shortName: "Vandenberg",
        latitude: 34.6320,
        longitude: -120.6110,
        nwsStationID: "KVBG",
        isStarbase: false
    )

    public static let knownPresets: [LaunchSite] = [
        .starbase, .capeCanaveral, .kennedy, .vandenberg
    ]

    public var timeZoneIdentifier: String {
        if isStarbase { return "America/Chicago" }
        if longitude <= -100 { return "America/Los_Angeles" }
        if longitude <= -85 { return "America/Chicago" }
        return "America/New_York"
    }

    public var timeZone: TimeZone {
        TimeZone(identifier: timeZoneIdentifier) ?? .gmt
    }

    public var surfaceCacheKey: String { "nws.surface.\(id)" }
    public var windsCacheKey: String { "openmeteo.winds.\(id)" }
    public var airspaceCacheKey: String { "faa.tfr.\(id)" }

    public var tfrPlaceTerms: [String] {
        switch id {
        case Self.starbase.id:
            return ["starbase", "boca chica", "brownsville", "south padre", "port isabel"]
        case Self.capeCanaveral.id:
            return ["cape canaveral", "cocoa beach", "port canaveral", "cape canaveral sfs"]
        case Self.kennedy.id:
            return ["kennedy", "merritt island", "titusville", "ksc", "lc-39"]
        case Self.vandenberg.id:
            return ["vandenberg", "lompoc", "point arguello", "vandenberg sfb"]
        default:
            let tokens = [shortName, displayName]
                .map { $0.lowercased() }
                .filter { !$0.isEmpty }
            return tokens
        }
    }

    /// Decimal degrees for request URLs. Uses four places so pad coordinates stay distinct.
    public func coordinate(_ value: Double) -> String {
        String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    public var isLikelyUnitedStates: Bool {
        Self.isLikelyUnitedStates(latitude: latitude, longitude: longitude)
    }

    public static func isLikelyUnitedStates(latitude: Double, longitude: Double) -> Bool {
        (18.0...72.0).contains(latitude) && (-180.0...(-65.0)).contains(longitude)
    }
}

public enum LaunchSiteResolver {
    /// About 12 miles. Tight enough that SLC-40 and LC-39A stay separate sites.
    public static let presetMatchDegrees = 0.18

    /// Resolves the hero launch to a known pad, a generic coordinate site, or Starbase.
    public static func site(for launch: Launch?) -> LaunchSite {
        guard let launch else { return .starbase }
        if let named = matchByName(launch) {
            return named
        }
        if let latitude = launch.padLatitude, let longitude = launch.padLongitude {
            if let nearest = nearestPreset(latitude: latitude, longitude: longitude) {
                return nearest
            }
            return generic(launch: launch, latitude: latitude, longitude: longitude)
        }
        return .starbase
    }

    public static func matchByName(_ launch: Launch) -> LaunchSite? {
        let blob = "\(launch.pad ?? "") \(launch.location ?? "")".lowercased()
        guard !blob.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        if blob.contains("starbase") || blob.contains("boca chica") {
            return .starbase
        }
        if blob.contains("kennedy") || blob.contains("ksc") || blob.contains("lc-39")
            || blob.contains("39a") || blob.contains("39b") || blob.contains("launch complex 39") {
            return .kennedy
        }
        if blob.contains("cape canaveral") || blob.contains("slc-40") || blob.contains("slc-41")
            || blob.contains("space launch complex 40") || blob.contains("space launch complex 41") {
            return .capeCanaveral
        }
        if blob.contains("vandenberg") || blob.contains("slc-4") || blob.contains("space launch complex 4") {
            return .vandenberg
        }
        return nil
    }

    public static func nearestPreset(latitude: Double, longitude: Double) -> LaunchSite? {
        let ranked = LaunchSite.knownPresets.map { site -> (LaunchSite, Double) in
            let distance = hypot(latitude - site.latitude, longitude - site.longitude)
            return (site, distance)
        }
        .sorted { $0.1 < $1.1 }
        guard let best = ranked.first, best.1 <= presetMatchDegrees else { return nil }
        return best.0
    }

    public static func generic(launch: Launch, latitude: Double, longitude: Double) -> LaunchSite {
        let display = displayName(from: launch)
        let short = shortName(from: display)
        let id = String(
            format: "pad-%.3f-%.3f",
            locale: Locale(identifier: "en_US_POSIX"),
            latitude,
            longitude
        )
        return LaunchSite(
            id: id,
            displayName: display,
            shortName: short,
            latitude: latitude,
            longitude: longitude,
            nwsStationID: nil,
            isStarbase: false
        )
    }

    public static func displayName(from launch: Launch) -> String {
        if let location = sanitized(launch.location) {
            return shortenedLocation(location)
        }
        if let pad = sanitized(launch.pad) {
            return pad
        }
        return "Launch site"
    }

    public static func shortPadName(_ pad: String?) -> String? {
        guard let pad = sanitized(pad) else { return nil }
        let lowered = pad.lowercased()
        if lowered.contains("space launch complex 40") || lowered == "slc-40" { return "SLC-40" }
        if lowered.contains("space launch complex 41") || lowered == "slc-41" { return "SLC-41" }
        if lowered.contains("space launch complex 4e") || lowered.contains("slc-4e") { return "SLC-4E" }
        if lowered.contains("launch complex 39a") || lowered.contains("lc-39a") { return "LC-39A" }
        if lowered.contains("launch complex 39b") || lowered.contains("lc-39b") { return "LC-39B" }
        if lowered.contains("orbital launch pad") || lowered.contains("pad 2") { return pad }
        return pad
    }

    private static func shortenedLocation(_ location: String) -> String {
        location
            .replacingOccurrences(of: ", USA", with: "")
            .replacingOccurrences(of: " SFS", with: "")
            .replacingOccurrences(of: " SFB", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func shortName(from display: String) -> String {
        display.split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? display
    }

    private static func sanitized(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// Home and HUD copy for the Launch Weather Conditions section.
public enum LaunchWeatherConditionsCopy {
    public static let sectionTitle = "Launch Weather Conditions"

    public static func heading(site: LaunchSite) -> String {
        "\(sectionTitle) · \(site.displayName)"
    }

    public static func thirdTileTitle(site: LaunchSite) -> String {
        site.isStarbase ? "Beach & road" : "Airspace & pad"
    }

    public static func thirdTileValue(
        site: LaunchSite,
        pad: String?,
        beach: BeachAccess?,
        airspace: AirspaceStatus?,
        fallback: String
    ) -> String {
        if site.isStarbase {
            return beach?.summaryLine ?? fallback
        }
        if let short = LaunchSiteResolver.shortPadName(pad) {
            return short
        }
        return airspace?.summary ?? fallback
    }

    public static func thirdTileLines(
        site: LaunchSite,
        beach: BeachAccess?,
        airspace: AirspaceStatus?
    ) -> [String] {
        if site.isStarbase {
            guard let beach else { return [] }
            var lines = [beach.roadLine]
            if let window = beach.compactWindowLine {
                lines.append(window)
            }
            return lines
        }
        var lines: [String] = []
        if let summary = airspace?.summary, !summary.isEmpty {
            lines.append(summary)
        }
        if let detail = airspace?.notices.first?.detail, !detail.isEmpty {
            lines.append(detail)
        }
        return lines
    }
}
