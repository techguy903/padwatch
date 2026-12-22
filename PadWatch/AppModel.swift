import Foundation
import PadWatchCore

@MainActor
final class AppModel: ObservableObject {
    @Published var launches: [Launch] = []
    @Published var hero: Launch?
    @Published var countdown: CountdownSnapshot
    @Published var conditions: StarbaseConditions
    @Published var streams: [StreamSource] = []
    @Published var machine: StreamFallbackStateMachine
    @Published var tokenSaved = false
    @Published var statusMessage: String?
    @Published var catalogURL: String = ""
    @Published var scheduleState: FeedLoadState = .loading

    private let backend: Backend?
    private let clock: @Sendable () -> Date
    private let fixture: Bool
    private var ticker: Timer?
    private let calculator = CountdownCalculator()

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
            timeZone: StarbaseSite.timeZone
        )
        self.conditions = .loading
        self.machine = StreamFallbackStateMachine(catalog: [])
    }

    static func make() -> AppModel {
        if ProcessInfo.processInfo.arguments.contains("-PadWatchUITesting") {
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
        model.catalogURL = UserDefaults.standard.string(forKey: Keys.catalogURL) ?? ""
        let saved = try? tokens.loadBearerToken()
        model.tokenSaved = !(saved ?? "").isEmpty
        model.start()
        return model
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
        let model = AppModel(backend: nil, clock: { Date() }, fixture: true)
        model.launches = [launch]
        model.hero = launch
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
                value: BeachAccess(beach: .closed, road: .open, headline: "Beach closed · Road open", windows: ["Today 9:15 AM to 9:00 PM"]),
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
            StreamSource(id: "launch-broadcast", title: "Launch Broadcast", subtitle: "Configured live broadcast", provider: .xBroadcast, badge: .standby),
            StreamSource(id: "nasa-plus", title: "NASA+", subtitle: "Official public HLS", provider: .nasaPlus, badge: .standby)
        ]
        model.streams = streams
        model.machine = StreamFallbackStateMachine(catalog: streams)
        model.tick()
        model.startTicker()
        return model
    }

    func start() {
        startTicker()
        Task { await refresh() }
    }

    func refresh() async {
        guard let backend, !fixture else { return }
        let launchClient = LaunchLibraryClient(http: backend.http, cache: backend.cache, now: clock)
        if let cached = launchClient.cached() {
            apply(schedule: cached)
        }
        apply(schedule: await launchClient.load())

        let starbase = makeStarbaseClient(backend)
        conditions = merging(cached: starbase.cached(), into: conditions)
        conditions = await starbase.load()
        await refreshStreams()
    }

    func refreshStreams() async {
        guard let backend, !fixture else { return }
        let remote = URL(string: catalogURL.trimmingCharacters(in: .whitespacesAndNewlines))
        let feed = StreamFeedClient(http: backend.http, cache: backend.cache, remoteURL: remote, now: clock)
        let resolver = XBroadcastResolver(http: backend.http, tokenStore: backend.tokens)
        let discovery = SpaceXLiveDiscoveryClient(http: backend.http, tokenStore: backend.tokens, resolver: resolver)
        let discoveredLiveURL = await discovery.liveHLSURL(hero: hero)
        let entries = await feed.load()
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
    }

    func saveToken(_ raw: String) {
        guard let tokens = backend?.tokens else {
            statusMessage = "Token storage is unavailable in this session."
            return
        }
        do {
            try tokens.saveBearerToken(raw)
            let current = try tokens.loadBearerToken()
            tokenSaved = !(current ?? "").isEmpty
            statusMessage = tokenSaved ? "Token saved in the Keychain on this Apple TV." : "Token removed."
            Task { await refreshStreams() }
        } catch {
            statusMessage = "The Keychain could not store the token."
        }
    }

    func deleteToken() {
        saveToken("")
    }

    func saveCatalogURL(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https" else {
                statusMessage = "The stream catalog URL has to be https."
                return
            }
        }
        catalogURL = trimmed
        UserDefaults.standard.set(trimmed, forKey: Keys.catalogURL)
        statusMessage = trimmed.isEmpty ? "Using the built-in stream catalog." : "Stream catalog URL saved."
        Task { await refreshStreams() }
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
        var updated = machine
        updated.activate(source)
        machine = updated
    }

    func notePlaybackFailure() {
        var updated = machine
        updated.playbackFailed()
        machine = updated
    }

    func notePlaybackEnded() {
        var updated = machine
        updated.playbackEnded()
        machine = updated
    }

    func notePlaybackStalled() {
        var updated = machine
        updated.stallTimedOut()
        machine = updated
    }

    func switchToBackup() {
        var updated = machine
        updated.switchToBackup()
        machine = updated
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

    private func tick() {
        guard let hero else { return }
        countdown = calculator.snapshot(launch: hero, now: clock(), timeZone: StarbaseSite.timeZone)
    }

    private func apply(schedule: FeedSnapshot<LaunchSchedule>) {
        if let launches = schedule.value?.launches {
            self.launches = launches
            hero = HeroSelection.hero(in: launches, now: clock())
        }
        scheduleState = schedule.state
        if schedule.state == .staleFallback {
            statusMessage = "Showing the cached launch schedule."
        }
        tick()
    }

    private func makeStarbaseClient(_ backend: Backend) -> StarbaseConditionsClient {
        StarbaseConditionsClient(
            surface: NWSClient(http: backend.http, cache: backend.cache, now: clock),
            winds: OpenMeteoClient(http: backend.http, cache: backend.cache, now: clock),
            beach: BeachAccessClient(http: backend.http, cache: backend.cache, now: clock),
            airspace: TFRClient(http: backend.http, cache: backend.cache, now: clock)
        )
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
