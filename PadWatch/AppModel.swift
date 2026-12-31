import Foundation
import PadWatchCore

@MainActor
final class AppModel: ObservableObject {
    @Published var launches: [Launch] = []
    @Published var hero: Launch?
    @Published var countdown: CountdownSnapshot
    @Published var conditions: StarbaseConditions
    @Published var launchSite: LaunchSite
    @Published var streams: [StreamSource] = []
    @Published var nasaPlusEvents: [StreamCatalogEntry] = []
    /// Linear NASA+ program title resolved from the 24/7 HLS window. Nil until the first successful lookup.
    @Published var nasaPlusLinearNowPlayingTitle: String?
    @Published var machine: StreamFallbackStateMachine
    @Published var catalogURL: String = ""
    @Published var scheduleState: FeedLoadState = .loading
    @Published var refreshFeedback: RefreshFeedback = .idle
    @Published var fallbackNotice: StreamFallbackNotice?

    enum RefreshFeedback: Equatable {
        case idle
        case refreshing
        case updatedJustNow
    }

    /// Default hosted catalog. Used whenever no custom override is stored.
    static let defaultRemoteCatalogURL = StreamCatalog.defaultRemoteCatalogURLString
    /// Foreground poll so a Home-screen SpaceX card can flip from STANDBY to LIVE.
    static let streamRefreshInterval: TimeInterval = ForegroundRefreshPolicy.streamRefreshInterval
    /// Foreground poll for Launch Weather Conditions and the SpaceX launch schedule.
    static let conditionsRefreshInterval: TimeInterval = ForegroundRefreshPolicy.conditionsRefreshInterval

    private let backend: Backend?
    private let clock: @Sendable () -> Date
    private let fixture: Bool
    private var ticker: Timer?
    private var streamTicker: Timer?
    private var conditionsTicker: Timer?
    private var streamsRefreshInFlight = false
    private let conditionsRefreshGate = RefreshGate()
    private let calculator = CountdownCalculator()
    private var refreshFeedbackReset: Task<Void, Never>?
    /// How long the Home Refresh control stays on `Updated just now`.
    static let refreshUpdatedHold: TimeInterval = 3

    private struct Backend {
        var http: any HTTPFetching
        var cache: any ResponseCaching
        var tokens: any TokenStoring
    }

    private enum Keys {
        static let catalogURL = "com.padwatch.streamCatalogURL"
    }

    private init(backend: Backend?, clock: @escaping @Sendable () -> Date, fixture: Bool) {
        self.backend = backend
        self.clock = clock
        self.fixture = fixture
        self.countdown = calculator.snapshot(
            launch: Launch(id: "pending", name: "Pending", provider: "", status: .tbd),
            now: clock(),
            timeZone: .autoupdatingCurrent
        )
        self.conditions = .loading
        self.launchSite = .starbase
        self.machine = StreamFallbackStateMachine(catalog: [])
    }

    static func make() -> AppModel {
        if ProcessInfo.processInfo.arguments.contains("-PadWatchUITesting")
            || Self.isUITestFixtureEnabled {
            return fixtureModel()
        }
        return live()
    }

    static func live() -> AppModel {
        let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PadWatchFeeds", isDirectory: true)
        let cache: any ResponseCaching = (try? FileResponseCache(directory: directory)) ?? MemoryResponseCache()
        let tokens = KeychainTokenStore()
        let model = AppModel(
            backend: Backend(http: URLSessionHTTPFetcher(), cache: cache, tokens: tokens),
            clock: { Date() },
            fixture: false
        )
        model.catalogURL = Self.resolvedCatalogURL(
            stored: UserDefaults.standard.string(forKey: Keys.catalogURL)
        )
        model.start()
        return model
    }

    /// UI tests skip live NASA+ playlist and catalog fetches.
    static var isUITestFixtureEnabled: Bool {
        let raw = ProcessInfo.processInfo.environment["PADWATCH_UI_TEST_FIXTURE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if raw.isEmpty { return false }
        return raw != "0" && raw.lowercased() != "false"
    }

    /// Custom `https` override when one is stored; otherwise the hosted Worker catalog.
    static func resolvedCatalogURL(stored: String?) -> String {
        let trimmed = stored?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            return defaultRemoteCatalogURL
        }
        return trimmed
    }

    static func fixtureModel() -> AppModel {
        let now = Date()
        let net = now.addingTimeInterval(2 * 60 * 60)
        let launch = Launch(
            id: "fixture-launch",
            name: "Orbital Test Flight",
            provider: "Public schedule",
            vehicle: "Orbital Vehicle",
            mission: "UI fixture",
            orbit: "LEO",
            pad: "Orbital Launch Pad",
            location: "Starbase, TX",
            net: net,
            windowStart: net.addingTimeInterval(-15 * 60),
            windowEnd: net.addingTimeInterval(60 * 60),
            status: .go
        )
        let followOn = Launch(
            id: "fixture-upcoming-1",
            name: "USSF-494",
            provider: "SpaceX",
            vehicle: "Falcon 9",
            mission: "USSF-494",
            missionDescription: "A classified mission for the United States Space Force, with a batch of Starshield satellites for the SDN Backbone program.",
            missionType: "Government/Top Secret",
            orbit: "LEO",
            pad: "SLC-4E",
            location: "Vandenberg SFB, CA",
            net: now.addingTimeInterval(8 * 24 * 60 * 60 + 2 * 60 * 60),
            status: .go
        )
        let later = Launch(
            id: "fixture-upcoming-2",
            name: "USSF-xxx (\"R-10\")",
            provider: "SpaceX",
            vehicle: "Falcon 9",
            mission: "USSF-xxx",
            missionDescription: "Note: USSF designation TBD.\n\nA classified mission for the United States Space Force, with a batch of Starshield satellites for the SDN Backbone program.",
            missionType: "Government/Top Secret",
            orbit: "LEO",
            pad: "SLC-4E",
            location: "Vandenberg SFB, CA",
            net: now.addingTimeInterval(9 * 24 * 60 * 60 + 5 * 60 * 60),
            status: .tbd
        )
        let model = AppModel(backend: nil, clock: { Date() }, fixture: true)
        model.launches = [launch, followOn, later]
        model.hero = launch
        model.launchSite = LaunchSiteResolver.site(for: launch)
        model.scheduleState = .fresh
        model.conditions = StarbaseConditions(
            surface: FeedSnapshot(
                value: SurfaceWeather(
                    stationID: "KBRO",
                    summary: "Partly Cloudy",
                    temperatureFahrenheit: 78,
                    windSpeedMPH: 9,
                    windDirectionDegrees: 100,
                    humidityPercent: 64,
                    visibilityMiles: 10,
                    alerts: []
                ),
                lastUpdated: now.addingTimeInterval(-120),
                state: .fresh,
                message: nil
            ),
            upperWinds: FeedSnapshot(
                value: WindProfile(surfaceSpeedKnots: 8, surfaceGustKnots: 11, surfaceDirectionDegrees: 110, upperLevels: [
                    WindLevel(id: "850", label: "850 hPa", speedKnots: 18, directionDegrees: 250)
                ]),
                lastUpdated: now.addingTimeInterval(-120),
                state: .fresh,
                message: nil
            ),
            beachAccess: FeedSnapshot(
                value: BeachAccess(beach: .closed, road: .open, headline: "Beach Closed", windows: ["Today 9:15 AM to 9:00 PM"]),
                lastUpdated: now.addingTimeInterval(-120),
                state: .fresh,
                message: nil
            ),
            airspace: FeedSnapshot(
                value: AirspaceStatus(activeCount: 1, launchHazardActive: true, summary: "1 launch-area TFR", notices: [
                    TFRNotice(id: "fixture", kind: .spaceOperations, title: "SPACE OPERATIONS", detail: "Starbase area")
                ]),
                lastUpdated: now.addingTimeInterval(-120),
                state: .staleFallback,
                message: "Showing cached data"
            )
        )
        let streams = [
            StreamSource(id: "launch-broadcast", title: "SpaceX", subtitle: nil, provider: .xBroadcast, badge: .standby),
            StreamSource(
                id: "nasa-plus",
                title: "NASA+",
                subtitle: "U.S. Spacewalk 102",
                provider: .nasaPlus,
                hlsURL: URL(string: "https://ee119c17e6ed643893ff6ae377fe0693.7wzuvg.channel-assembly.mediatailor.us-east-1.amazonaws.com/v1/channel/NASAPrime/NASAPlus.m3u8"),
                badge: .live,
                description: "ISS Exterior Maintenance · Started 42 min ago"
            )
        ]
        model.streams = streams
        model.nasaPlusEvents = [
            StreamCatalogEntry(
                id: "nasa-plus-u-s-spacewalk-102",
                title: "U.S. Spacewalk 102",
                subtitle: "NASA+",
                provider: .nasaPlus,
                scheduledStartISO8601: ISO8601DateFormatter().string(from: now.addingTimeInterval(20 * 24 * 60 * 60)),
                description: "ISS exterior maintenance spacewalk. Extra schedule notes stay off the card."
            )
        ]
        model.machine = StreamFallbackStateMachine(catalog: streams)
        model.nasaPlusLinearNowPlayingTitle = "Cosmic Dawn: The Untold Story of the James Webb Space Telescope"
        model.tick()
        model.startTicker()
        return model
    }

    func start() {
        startTicker()
        startStreamTicker()
        startConditionsTicker()
        Task { await refresh(showingFeedback: false) }
    }

    /// Resume stream, conditions, and schedule polling when the Apple TV returns to the foreground.
    func resumePolling() {
        guard !fixture else { return }
        startStreamTicker()
        startConditionsTicker()
        Task { await refreshStreams() }
        Task { await refreshConditionsAndLaunches() }
    }

    /// Pause foreground stream, conditions, and schedule polls while the app is inactive.
    func pausePolling() {
        streamTicker?.invalidate()
        streamTicker = nil
        conditionsTicker?.invalidate()
        conditionsTicker = nil
    }

    /// Resume stream polling when the Apple TV returns to the foreground.
    func handleBecameActive() {
        resumePolling()
    }

    /// Pause the launch-day stream poll while the app is inactive.
    func handleBecameInactive() {
        pausePolling()
    }

    /// Manual Home Refresh. Bypasses the stream catalog's 60-second disk cache
    /// and drives the Refresh button through `refreshing` → `updatedJustNow`.
    func refresh() async {
        await refresh(showingFeedback: true)
    }

    private func refresh(showingFeedback: Bool) async {
        if showingFeedback {
            guard refreshFeedback != .refreshing else { return }
            refreshFeedbackReset?.cancel()
            refreshFeedback = .refreshing
        }

        if fixture {
            if showingFeedback {
                try? await Task.sleep(nanoseconds: 350_000_000)
                finishRefreshFeedback()
            }
            return
        }

        await refreshConditionsAndLaunches(
            forceRevalidateConditions: true,
            forceRevalidateLaunches: true
        )
        await refreshStreams(forceRevalidate: showingFeedback)

        if showingFeedback {
            finishRefreshFeedback()
        }
    }

    private func finishRefreshFeedback() {
        refreshFeedback = .updatedJustNow
        refreshFeedbackReset?.cancel()
        refreshFeedbackReset = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(Self.refreshUpdatedHold * 1_000_000_000))
            guard !Task.isCancelled else { return }
            if refreshFeedback == .updatedJustNow {
                refreshFeedback = .idle
            }
        }
    }

    /// Reloads Launch Weather Conditions and the SpaceX launch schedule.
    /// Overlapping calls return immediately so a 5-minute tick and a foreground
    /// resume cannot stack. Cache TTLs still skip the network on a quick app switch.
    /// Automatic 5-minute ticks force-revalidate the four condition feeds so a
    /// timer that fires 1–2s before `fetchedAt + 300s` still hits the network.
    /// Launch Library stays on its 7-minute TTL unless the user asked for a refresh.
    func refreshConditionsAndLaunches(
        forceRevalidateConditions: Bool = false,
        forceRevalidateLaunches: Bool = false
    ) async {
        guard let backend, !fixture else { return }
        guard conditionsRefreshGate.begin() else { return }
        defer { conditionsRefreshGate.end() }

        let launchClient = LaunchLibraryClient(http: backend.http, cache: backend.cache, now: clock)
        if let cached = launchClient.cached() {
            apply(schedule: cached)
        }
        apply(schedule: await launchClient.load(forceRevalidate: forceRevalidateLaunches))

        let site = LaunchSiteResolver.site(for: hero)
        if site.id != launchSite.id {
            conditions = .loading
        }
        launchSite = site
        let client = StarbaseConditionsClient.forSite(site, http: backend.http, cache: backend.cache, now: clock)
        conditions = merging(cached: client.cached(), into: conditions)
        conditions = await client.load(forceRevalidate: forceRevalidateConditions)
    }

    func refreshStreams(forceRevalidate: Bool = false) async {
        guard let backend, !fixture else { return }
        if streamsRefreshInFlight {
            guard forceRevalidate else { return }
            while streamsRefreshInFlight {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
        }
        streamsRefreshInFlight = true
        defer { streamsRefreshInFlight = false }

        let remote = URL(string: catalogURL.trimmingCharacters(in: .whitespacesAndNewlines))
            ?? StreamCatalog.defaultRemoteCatalogURL
        let feed = StreamFeedClient(http: backend.http, cache: backend.cache, remoteURL: remote, now: clock)
        let resolver = XBroadcastResolver(http: backend.http, tokenStore: backend.tokens)
        let discovery = SpaceXLiveDiscoveryClient(http: backend.http, tokenStore: backend.tokens, resolver: resolver)
        let discoveredLiveURL = await discovery.liveHLSURL(hero: hero)
        let entries = await feed.load(forceRevalidate: forceRevalidate)
        var sources: [StreamSource] = []
        for entry in entries {
            var resolved = entry.provider == .xBroadcast ? await resolver.resolve(mediaKey: entry.mediaKey) : nil
            if resolved == nil, entry.id == "launch-broadcast" || entry.provider == .xBroadcast {
                resolved = discoveredLiveURL
            }
            sources.append(StreamCatalog.source(from: entry, resolvedLiveURL: resolved))
        }
        streams = sources
        var updated = machine
        updated.replaceCatalog(sources)
        machine = updated
        nasaPlusEvents = await NASAPlusScheduleFeedClient(http: backend.http).load()
        await refreshNASAPlusNowPlaying()
    }

    /// Resolves the 24/7 NASA+ program title from the linear HLS window.
    /// Live Worker-selected events already publish `stream.subtitle`, so this lookup
    /// runs when that subtitle is empty. Transient failures keep the last good title.
    private func refreshNASAPlusNowPlaying() async {
        guard let backend, !fixture, !Self.isUITestFixtureEnabled else { return }
        guard let nasa = streams.first(where: { $0.id == HomeStreamID.nasaPlus }) else { return }
        if let subtitle = nasa.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines),
           !subtitle.isEmpty,
           subtitle.caseInsensitiveCompare("NASA+") != .orderedSame {
            return
        }
        guard let masterURL = StreamURLPolicy.directHLS(nasa.hlsURL) else { return }
        let client = NASAPlusNowPlayingClient(http: backend.http, cache: backend.cache, now: clock)
        if let title = await client.nowPlayingTitle(masterPlaylistURL: masterURL) {
            nasaPlusLinearNowPlayingTitle = title
        }
    }

    func watchPreferred() {
        if let live = streams.first(where: { $0.badge == .live }) {
            activateStream(live.id)
        } else if let first = streams.first {
            activateStream(first.id)
        }
    }

    func activateStream(_ id: String) {
        guard let source = streams.first(where: { $0.id == id }) ?? machine.catalog.first(where: { $0.id == id }) else { return }
        fallbackNotice = nil
        var updated = machine
        updated.activate(source)
        machine = updated
    }

    func notePlaybackFailure() {
        var updated = machine
        fallbackNotice = updated.playbackFailed()
        machine = updated
    }

    func notePlaybackEnded() {
        var updated = machine
        fallbackNotice = updated.playbackEnded()
        machine = updated
    }

    func notePlaybackStalled() {
        var updated = machine
        fallbackNotice = updated.stallTimedOut()
        machine = updated
    }

    func switchToBackup() {
        fallbackNotice = nil
        var updated = machine
        updated.switchToBackup()
        machine = updated
    }

    func clearFallbackNotice() {
        fallbackNotice = nil
    }

    private func startTicker() {
        ticker?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        tick()
    }

    private func startStreamTicker() {
        guard !fixture else { return }
        streamTicker?.invalidate()
        let timer = Timer(timeInterval: Self.streamRefreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refreshStreams()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        streamTicker = timer
    }

    private func startConditionsTicker() {
        guard !fixture else { return }
        conditionsTicker?.invalidate()
        let timer = Timer(timeInterval: Self.conditionsRefreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refreshConditionsAndLaunches(forceRevalidateConditions: true)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        conditionsTicker = timer
    }

    private func tick() {
        guard let hero else { return }
        countdown = calculator.snapshot(launch: hero, now: clock(), timeZone: .autoupdatingCurrent)
    }

    private func apply(schedule: FeedSnapshot<LaunchSchedule>) {
        if let launches = schedule.value?.launches {
            self.launches = launches
            hero = HeroSelection.hero(in: launches, now: clock())
        }
        scheduleState = schedule.state
        launchSite = LaunchSiteResolver.site(for: hero)
        tick()
    }

    private func merging(cached: StarbaseConditions, into current: StarbaseConditions) -> StarbaseConditions {
        StarbaseConditions(
            surface: cached.surface.value == nil ? current.surface : cached.surface,
            upperWinds: cached.upperWinds.value == nil ? current.upperWinds : cached.upperWinds,
            beachAccess: cached.beachAccess.value == nil ? current.beachAccess : cached.beachAccess,
            airspace: cached.airspace.value == nil ? current.airspace : cached.airspace
        )
    }
}
