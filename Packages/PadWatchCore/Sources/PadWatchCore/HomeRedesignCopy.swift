import Foundation

/// Stream slot identifiers used by the Home switcher and standby modal.
public enum HomeStreamID {
    public static let spaceX = "launch-broadcast"
    public static let nasaPlus = "nasa-plus"
}

/// Compact top-bar launch-site readout. Wind is always miles per hour.
public enum StarbaseReadout {
    /// Example: `74°F · SE 14 mph · Hwy 4 Open · 10 mi Vis`.
    /// Non-Starbase example: `67°F · N 16 mph · SLC-40 · No TFR · 10 mi Vis`.
    public static func topBarLine(
        conditions: StarbaseConditions,
        site: LaunchSite = .starbase,
        padName: String? = nil
    ) -> String {
        var parts: [String] = []
        if let weather = conditions.surface.value {
            if let temperature = weather.temperatureFahrenheit {
                parts.append(String(format: "%.0f°F", temperature))
            }
            if let wind = windReadout(surface: weather, upper: conditions.upperWinds.value) {
                parts.append(wind)
            }
        } else if let wind = windReadout(surface: nil, upper: conditions.upperWinds.value) {
            parts.append(wind)
        }
        if site.isStarbase {
            if let access = conditions.beachAccess.value {
                parts.append(access.roadLine)
            }
        } else {
            parts.append(contentsOf: nonStarbasePadAndAirspace(conditions: conditions, site: site, padName: padName))
        }
        if let weather = conditions.surface.value, weather.visibilityMiles != nil {
            parts.append("\(weather.visibilityHeadline) Vis")
        }
        return parts.isEmpty ? "Launch weather conditions" : parts.joined(separator: " · ")
    }

    /// Compact pad plus TFR status. A missing or failed FAA feed shows the pad with no airspace claim.
    public static func nonStarbasePadAndAirspace(
        conditions: StarbaseConditions,
        site: LaunchSite,
        padName: String?
    ) -> [String] {
        let pad = compactPadName(padName, site: site)
        guard !pad.isEmpty else { return [] }
        guard tfrFeedSucceeded(conditions.airspace), let airspace = conditions.airspace.value else {
            return [pad]
        }
        if airspace.activeCount == 0 {
            return [pad, "No TFR"]
        }
        return [pad, "\(airspace.activeCount) TFR"]
    }

    public static func compactPadName(_ padName: String?, site: LaunchSite) -> String {
        if let short = LaunchSiteResolver.shortPadName(padName) {
            return short
        }
        return site.shortName
    }

    private static func tfrFeedSucceeded(_ snapshot: FeedSnapshot<AirspaceStatus>) -> Bool {
        guard snapshot.value != nil else { return false }
        switch snapshot.state {
        case .fresh, .revalidated, .staleFallback:
            return true
        case .loading, .unavailable:
            return false
        }
    }

    /// Surface wind is already mph. Upper-air knots convert cleanly when surface wind is missing.
    public static func windReadout(surface: SurfaceWeather?, upper: WindProfile?) -> String? {
        if let surface, let speed = surface.windSpeedMPH {
            let direction = surface.windDirectionDegrees.map { Compass.cardinal(degrees: $0) + " " } ?? ""
            return "\(direction)\(Int(speed.rounded())) mph"
        }
        if let knots = upper?.surfaceSpeedKnots {
            let direction = upper?.surfaceDirectionDegrees.map { Compass.cardinal(degrees: $0) + " " } ?? ""
            return "\(direction)\(Units.wholeMilesPerHour(fromKnots: knots)) mph"
        }
        return nil
    }
}

/// Hero eyebrow copy for the quiet countdown block.
public enum HomeHeroCopy {
    public static func statusLabel(spaceXLive: Bool) -> String {
        spaceXLive ? "LIVE" : "NEXT LAUNCH"
    }

    /// Inline monospaced clock such as `T-00:14:22`. Live and TBD modes still show a clock.
    public static func inlineCountdown(_ snapshot: CountdownSnapshot) -> String {
        if !snapshot.digitsText.isEmpty {
            if snapshot.digitsText.contains("d ") {
                return "\(snapshot.signText)\(snapshot.digitsText)"
            }
            if snapshot.signText.hasPrefix("T") {
                return "\(snapshot.signText)\(snapshot.digitsText)"
            }
            return "\(snapshot.signText) \(snapshot.digitsText)"
        }
        switch snapshot.mode {
        case .live:
            return "T+00:00:00"
        case .pending:
            return "T- --:--:--"
        case .tMinus:
            return "T-00:00:00"
        case .tPlus:
            return "T+00:00:00"
        }
    }
}

/// SpaceX standby modal copy. Watch Live and the SpaceX pill both use this when SpaceX is offline.
public struct SpaceXStandbyCopy: Equatable, Sendable {
    public var pill: String
    public var title: String
    public var subtitle: String
    public var countdown: String
    public var nasaLiveLine: String?
    public var watchFallbackTitle: String
    public var fallbackIsLive: Bool
    public var backTitle: String
    public var menuHint: String

    public init(
        pill: String,
        title: String,
        subtitle: String,
        countdown: String,
        nasaLiveLine: String?,
        watchFallbackTitle: String,
        fallbackIsLive: Bool,
        backTitle: String,
        menuHint: String
    ) {
        self.pill = pill
        self.title = title
        self.subtitle = subtitle
        self.countdown = countdown
        self.nasaLiveLine = nasaLiveLine
        self.watchFallbackTitle = watchFallbackTitle
        self.fallbackIsLive = fallbackIsLive
        self.backTitle = backTitle
        self.menuHint = menuHint
    }

    public static func make(
        launch: Launch?,
        countdown: CountdownSnapshot,
        nasaPlus: StreamSource?,
        nasaEvents: [StreamCatalogEntry] = [],
        linearNowPlayingTitle: String? = nil,
        now: Date = Date()
    ) -> SpaceXStandbyCopy {
        let preview = NASAPlusPreviewCopy.make(
            stream: nasaPlus,
            events: nasaEvents,
            linearNowPlayingTitle: linearNowPlayingTitle,
            now: now
        )
        let mission = launch?.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let missionName = (mission?.isEmpty == false) ? mission! : "the next launch"
        let timing: String
        if launch?.hasLiveWebcastHint == true {
            timing = "Webcast typically begins ~30 min before liftoff"
        } else if let net = countdown.netLocalText as String?, !net.isEmpty, net != "NET unavailable" {
            timing = net
        } else {
            timing = "Webcast timing will appear when the schedule loads"
        }
        let nasaLiveLine: String?
        if preview.isLive {
            nasaLiveLine = "NASA+ is live: \(preview.programTitle)"
        } else {
            nasaLiveLine = nil
        }
        return SpaceXStandbyCopy(
            pill: "SPACEX · STANDING BY",
            title: "Broadcast hasn't started yet",
            subtitle: "\(missionName) · \(timing)",
            countdown: HomeHeroCopy.inlineCountdown(countdown),
            nasaLiveLine: nasaLiveLine,
            watchFallbackTitle: preview.watchButtonTitle,
            fallbackIsLive: preview.isLive,
            backTitle: "Back to Home",
            menuHint: "Press MENU on Siri Remote anytime to return home"
        )
    }
}

/// SpaceX focus preview shown while the SpaceX pill holds Siri Remote focus.
public struct SpaceXPreview: Equatable, Sendable {
    public var isLive: Bool
    public var headline: String
    public var detail: String?
    public var hint: String

    public init(
        isLive: Bool,
        headline: String,
        detail: String?,
        hint: String
    ) {
        self.isLive = isLive
        self.headline = headline
        self.detail = detail
        self.hint = hint
    }
}

public enum SpaceXPreviewCopy {
    public static let liveHint = "Press Select to watch live"
    public static let standbyHint = "Press Select for standby info"
    public static let standbyHeadline = "Standing by"
    public static let liveFallbackTitle = "SpaceX Live Broadcast"

    public static func make(
        stream: StreamSource?,
        launch: Launch?,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> SpaceXPreview {
        let isLive = stream?.badge == .live
        if isLive {
            return SpaceXPreview(
                isLive: true,
                headline: "Now playing: \(liveTitle(stream: stream, launch: launch))",
                detail: nil,
                hint: liveHint
            )
        }
        return SpaceXPreview(
            isLive: false,
            headline: standbyHeadline,
            detail: nextUpLine(launch: launch, timeZone: timeZone),
            hint: standbyHint
        )
    }

    /// Live Worker `subtitle` first, then the next or active launch name.
    private static func liveTitle(stream: StreamSource?, launch: Launch?) -> String {
        if let subtitle = sanitized(stream?.subtitle) {
            return subtitle
        }
        if let name = sanitized(launch?.name) {
            return name
        }
        return liveFallbackTitle
    }

    /// `Next up: <mission name> · <local time>` when the loaded schedule has a launch.
    private static func nextUpLine(launch: Launch?, timeZone: TimeZone) -> String? {
        guard let name = sanitized(launch?.name) else { return nil }
        if let net = launch?.net {
            return "Next up: \(name) · \(HomeUpcomingCopy.localWhen(net, timeZone: timeZone))"
        }
        return "Next up: \(name)"
    }

    private static func sanitized(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// NASA+ focus preview shown while the NASA+ pill holds Siri Remote focus.
public struct NASAPlusPreview: Equatable, Sendable {
    public var isLive: Bool
    public var programTitle: String
    public var nowPlayingLine: String
    public var detail: String
    public var upNextLine: String?
    public var hint: String
    public var watchButtonTitle: String

    public init(
        isLive: Bool,
        programTitle: String,
        nowPlayingLine: String,
        detail: String,
        upNextLine: String?,
        hint: String,
        watchButtonTitle: String
    ) {
        self.isLive = isLive
        self.programTitle = programTitle
        self.nowPlayingLine = nowPlayingLine
        self.detail = detail
        self.upNextLine = upNextLine
        self.hint = hint
        self.watchButtonTitle = watchButtonTitle
    }
}

public enum NASAPlusPreviewCopy {
    public static let eyebrow = "NOW PLAYING ON NASA+"
    public static let selectHint = "Press Select to switch stream"
    public static let linearFallbackTitle = NASAPlusNowPlayingClient.fallbackChannelTitle

    public static func make(
        stream: StreamSource?,
        events: [StreamCatalogEntry] = [],
        linearNowPlayingTitle: String? = nil,
        now: Date = Date(),
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> NASAPlusPreview {
        let isLive = stream?.badge == .live
        let liveEvent = currentlyLiveEvent(stream: stream, events: events, now: now)
        let programTitle = programTitle(
            stream: stream,
            liveEvent: liveEvent,
            linearNowPlayingTitle: linearNowPlayingTitle
        )
        let detail = detailLine(
            stream: stream,
            liveEvent: liveEvent,
            isLive: isLive,
            now: now
        )
        let nextLine = upNextLine(events: events, now: now, timeZone: timeZone)
        let watchTitle: String
        if isLive, isNamedProgram(programTitle) {
            watchTitle = "Watch \(programTitle) Live"
        } else if isLive {
            watchTitle = "Watch NASA+ Live"
        } else {
            watchTitle = "Watch NASA+"
        }
        return NASAPlusPreview(
            isLive: isLive,
            programTitle: programTitle,
            nowPlayingLine: "Now playing: \(programTitle)",
            detail: detail,
            upNextLine: nextLine,
            hint: selectHint,
            watchButtonTitle: watchTitle
        )
    }

    private static func programTitle(
        stream: StreamSource?,
        liveEvent: StreamCatalogEntry?,
        linearNowPlayingTitle: String?
    ) -> String {
        if let subtitle = sanitized(stream?.subtitle), subtitle.caseInsensitiveCompare("NASA+") != .orderedSame {
            return subtitle
        }
        if let title = sanitized(liveEvent?.title) {
            return title
        }
        if let linear = sanitized(linearNowPlayingTitle) {
            return linear
        }
        if stream?.badge == .live {
            return linearFallbackTitle
        }
        if let title = sanitized(stream?.title) {
            return title
        }
        return "NASA+"
    }

    private static func isNamedProgram(_ title: String) -> Bool {
        title.caseInsensitiveCompare("NASA+") != .orderedSame
            && title.caseInsensitiveCompare(linearFallbackTitle) != .orderedSame
    }

    private static func detailLine(
        stream: StreamSource?,
        liveEvent: StreamCatalogEntry?,
        isLive: Bool,
        now: Date
    ) -> String {
        let liveSubtitle = sanitized(stream?.subtitle)
        if liveSubtitle != nil || liveEvent != nil {
            if let description = sanitized(stream?.description) ?? sanitized(liveEvent?.description) {
                return description
            }
            if let started = liveEvent.flatMap({ isoDate($0.scheduledStartISO8601) }) {
                return "Started \(relativeAge(from: started, now: now))"
            }
        }
        if isLive {
            return ""
        }
        return "NASA+ is standing by"
    }

    /// Currently airing NASA+ event. Future rows stay out of Now Playing.
    private static func currentlyLiveEvent(
        stream: StreamSource?,
        events: [StreamCatalogEntry],
        now: Date
    ) -> StreamCatalogEntry? {
        if let subtitle = sanitized(stream?.subtitle), subtitle.caseInsensitiveCompare("NASA+") != .orderedSame {
            if let match = events.first(where: {
                $0.title.caseInsensitiveCompare(subtitle) == .orderedSame && isCurrentlyLive($0, now: now)
            }) {
                return match
            }
        }
        return events.first { isCurrentlyLive($0, now: now) }
    }

    private static func isCurrentlyLive(_ entry: StreamCatalogEntry, now: Date) -> Bool {
        guard let start = isoDate(entry.scheduledStartISO8601) else { return entry.initiallyLive }
        let end = isoDate(entry.scheduledEndISO8601) ?? start.addingTimeInterval(12 * 60 * 60)
        return now >= start && now <= end
    }

    private static func upNextLine(
        events: [StreamCatalogEntry],
        now: Date,
        timeZone: TimeZone
    ) -> String? {
        let upcoming = events.compactMap { entry -> (Date, StreamCatalogEntry)? in
            guard let start = isoDate(entry.scheduledStartISO8601), start > now else { return nil }
            if let end = isoDate(entry.scheduledEndISO8601), end < now { return nil }
            return (start, entry)
        }
        .sorted { lhs, rhs in
            if lhs.0 != rhs.0 { return lhs.0 < rhs.0 }
            return lhs.1.id < rhs.1.id
        }
        guard let next = upcoming.first else { return nil }
        let title = sanitized(next.1.title) ?? "NASA+"
        return "Up next: \(title) · \(HomeUpcomingCopy.localWhen(next.0, timeZone: timeZone))"
    }

    private static func sanitized(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func isoDate(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: raw) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: raw)
    }

    private static func relativeAge(from start: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start).rounded()))
        let minutes = seconds / 60
        if minutes < 1 { return "just now" }
        if minutes < 60 { return "\(minutes) min ago" }
        let hours = minutes / 60
        if hours < 24 { return hours == 1 ? "1 hr ago" : "\(hours) hr ago" }
        let days = hours / 24
        return days == 1 ? "1 day ago" : "\(days) days ago"
    }

}

/// One card in the Home Upcoming row.
public struct HomeUpcomingItem: Equatable, Identifiable, Sendable {
    public var id: String
    public var eyebrow: String
    public var title: String
    /// Compact mission purpose or NASA+ blurb shown under the title.
    public var subtitle: String?

    public init(id: String, eyebrow: String, title: String, subtitle: String? = nil) {
        self.id = id
        self.eyebrow = eyebrow
        self.title = title
        self.subtitle = subtitle
    }
}

public enum HomeUpcomingCopy {
    /// `SPACEX · Friday, January 8 · 5:02 PM CST`, `NASA+ · Saturday, January 9 · 8:45 PM CST`, or `SPACEX · TBD`.
    public static func eyebrow(
        provider: String,
        net: Date?,
        now _: Date,
        timeZone: TimeZone = .autoupdatingCurrent
    ) -> String {
        let label = provider.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let net else { return "\(label) · TBD" }
        return "\(label) · \(localWhen(net, timeZone: timeZone))"
    }

    /// Viewer-local weekday, date, and clock such as `Friday, January 8 · 5:02 PM CST`.
    public static func localWhen(_ date: Date, timeZone: TimeZone) -> String {
        let weekday = DateFormatter()
        weekday.locale = Locale(identifier: "en_US_POSIX")
        weekday.timeZone = timeZone
        weekday.dateFormat = "EEEE, MMMM d"

        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US_POSIX")
        time.timeZone = timeZone
        time.dateFormat = "h:mm a zzz"

        return "\(weekday.string(from: date)) · \(time.string(from: date))"
    }

    public static func items(
        launches: [Launch],
        nasaEvents: [StreamCatalogEntry],
        now: Date,
        timeZone: TimeZone = .autoupdatingCurrent,
        limit: Int = 2
    ) -> [HomeUpcomingItem] {
        var rows: [(Date, HomeUpcomingItem)] = []
        for launch in launches {
            let date = launch.net ?? .distantFuture
            rows.append((
                date,
                HomeUpcomingItem(
                    id: "spacex-\(launch.id)",
                    eyebrow: eyebrow(provider: "SpaceX", net: launch.net, now: now, timeZone: timeZone),
                    title: launch.name,
                    subtitle: launch.missionSummary
                )
            ))
        }
        for event in nasaEvents {
            let start = NASAPlusPreviewCopy.isoDate(event.scheduledStartISO8601)
            if let end = NASAPlusPreviewCopy.isoDate(event.scheduledEndISO8601), end < now {
                continue
            }
            if start == nil, event.initiallyLive {
                continue
            }
            if let start, start < now, !event.initiallyLive {
                continue
            }
            rows.append((
                start ?? .distantFuture,
                HomeUpcomingItem(
                    id: event.id,
                    eyebrow: eyebrow(provider: "NASA+", net: start, now: now, timeZone: timeZone),
                    title: event.title,
                    subtitle: nasaSummary(event)
                )
            ))
        }
        let sorted = rows.sorted { lhs, rhs in
            if lhs.0 != rhs.0 { return lhs.0 < rhs.0 }
            return lhs.1.id < rhs.1.id
        }
        return Array(sorted.prefix(max(limit, 0)).map(\.1))
    }

    /// NASA+ cards reuse the same short subtitle slot as SpaceX mission purpose.
    static func nasaSummary(_ event: StreamCatalogEntry) -> String? {
        if let description = MissionPurpose.concisePhrase(from: event.description) {
            return description
        }
        guard let subtitle = event.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines), !subtitle.isEmpty else {
            return nil
        }
        if subtitle.caseInsensitiveCompare("NASA+") == .orderedSame {
            return nil
        }
        if subtitle.contains("T"), subtitle.contains(":") {
            return nil
        }
        return MissionPurpose.concisePhrase(from: subtitle)
    }
}

/// Loads the public NASA+ schedule catalog used for Home upcoming cards and the focus preview.
public struct NASAPlusScheduleFeedClient: Sendable {
    public var http: any HTTPFetching
    public var remoteURL: URL

    public init(
        http: any HTTPFetching,
        remoteURL: URL = NASAPlusScheduleCatalog.defaultRemoteCatalogURL
    ) {
        self.http = http
        self.remoteURL = remoteURL
    }

    public func load() async -> [StreamCatalogEntry] {
        var request = URLRequest(url: remoteURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, response) = try await http.data(for: request)
            let body = try HTTP.validate(response, data: data)
            return try NASAPlusScheduleCatalog.entries(from: body)
        } catch {
            return []
        }
    }
}
