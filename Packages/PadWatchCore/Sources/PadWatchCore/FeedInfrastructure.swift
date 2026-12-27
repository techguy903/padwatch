import Foundation

/// Starbase / KBRO reference point used by every free public feed.
public enum StarbaseSite {
    public static let latitude = 25.997
    public static let longitude = -97.157
    public static let timeZoneIdentifier = "America/Chicago"

    public static var timeZone: TimeZone {
        TimeZone(identifier: timeZoneIdentifier) ?? TimeZone(secondsFromGMT: -6 * 3600)!
    }

    /// Decimal degrees with a fixed POSIX format so request URLs do not pick up a locale comma.
    public static func coordinate(_ value: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}

public enum FeedError: Error, Equatable, Sendable {
    case badStatus(Int)
    case emptyBody
    case undecodable
    case unparsed
}

public enum HTTP {
    public static let userAgent = "LiftoffTV/1.0 (https://github.com/techguy903/padwatch; unofficial)"

    public static func validate(_ response: HTTPURLResponse, data: Data) throws -> Data {
        guard (200 ..< 300).contains(response.statusCode) else {
            throw FeedError.badStatus(response.statusCode)
        }
        guard !data.isEmpty else { throw FeedError.emptyBody }
        return data
    }
}

public protocol HTTPFetching: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionHTTPFetcher: HTTPFetching {
    public var session: URLSession
    public var userAgent: String

    public init(session: URLSession = .shared, userAgent: String = HTTP.userAgent) {
        self.session = session
        self.userAgent = userAgent
    }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var request = request
        if request.value(forHTTPHeaderField: "User-Agent") == nil {
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        }
        if request.value(forHTTPHeaderField: "Accept") == nil {
            request.setValue("application/json", forHTTPHeaderField: "Accept")
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FeedError.badStatus(-1)
        }
        return (data, http)
    }
}

public enum FeedCoding {
    private static let internet: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    public static func date(from string: String) -> Date? {
        internet.date(from: string) ?? fractional.date(from: string)
    }

    public static func string(from date: Date) -> String {
        internet.string(from: date)
    }

    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(string(from: date))
        }
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = date(from: string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unrecognized date \(string)")
            }
            return date
        }
        return decoder
    }
}

public struct CachedEntry: Codable, Equatable, Sendable {
    public var fetchedAt: Date
    public var payload: Data

    public init(fetchedAt: Date, payload: Data) {
        self.fetchedAt = fetchedAt
        self.payload = payload
    }
}

public protocol ResponseCaching: Sendable {
    func read(key: String) -> CachedEntry?
    func write(key: String, entry: CachedEntry)
}

public final class MemoryResponseCache: ResponseCaching, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: CachedEntry] = [:]

    public init() {}

    public func read(key: String) -> CachedEntry? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key]
    }

    public func write(key: String, entry: CachedEntry) {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = entry
    }
}

public final class FileResponseCache: ResponseCaching, @unchecked Sendable {
    private let directory: URL
    private let lock = NSLock()

    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    public func read(key: String) -> CachedEntry? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL(for: key)) else { return nil }
        return try? FeedCoding.decoder().decode(CachedEntry.self, from: data)
    }

    public func write(key: String, entry: CachedEntry) {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? FeedCoding.encoder().encode(entry) else { return }
        try? data.write(to: fileURL(for: key), options: .atomic)
    }

    private func fileURL(for key: String) -> URL {
        let safe = String(key.map { character in
            character.isLetter || character.isNumber ? character : "_"
        })
        return directory.appendingPathComponent(safe + ".json")
    }
}

public enum FeedLoadState: String, Codable, Equatable, Sendable {
    case loading
    case fresh
    case revalidated
    case staleFallback
    case unavailable
}

public struct FeedSnapshot<Value: Equatable & Sendable>: Equatable, Sendable {
    public var value: Value?
    public var lastUpdated: Date?
    public var state: FeedLoadState
    public var message: String?

    public init(value: Value?, lastUpdated: Date?, state: FeedLoadState, message: String?) {
        self.value = value
        self.lastUpdated = lastUpdated
        self.state = state
        self.message = message
    }

    public static var loading: FeedSnapshot<Value> {
        FeedSnapshot(value: nil, lastUpdated: nil, state: .loading, message: nil)
    }

    public var isStale: Bool { state == .staleFallback }
}

/// Fresh responses are served from cache. A stale entry is shown immediately by `cached`
/// and replaced when revalidation succeeds. A failed revalidation keeps the stale entry
/// and its original `lastUpdated` timestamp.
public struct RevalidatingLoader: Sendable {
    public var cache: any ResponseCaching
    public var now: @Sendable () -> Date

    public init(cache: any ResponseCaching, now: @escaping @Sendable () -> Date = { Date() }) {
        self.cache = cache
        self.now = now
    }

    public func cached<T: Decodable & Sendable>(key: String, ttl: TimeInterval) -> FeedSnapshot<T>? {
        guard let entry = cache.read(key: key),
              let value = try? FeedCoding.decoder().decode(T.self, from: entry.payload) else {
            return nil
        }
        let age = now().timeIntervalSince(entry.fetchedAt)
        if age < ttl {
            return FeedSnapshot(value: value, lastUpdated: entry.fetchedAt, state: .fresh, message: nil)
        }
        return FeedSnapshot(
            value: value,
            lastUpdated: entry.fetchedAt,
            state: .staleFallback,
            message: "Showing cached data"
        )
    }

    public func load<T: Codable & Sendable>(
        key: String,
        ttl: TimeInterval,
        forceRevalidate: Bool = false,
        fetch: () async throws -> T
    ) async -> FeedSnapshot<T> {
        if !forceRevalidate,
           let existing: FeedSnapshot<T> = cached(key: key, ttl: ttl),
           existing.state == .fresh {
            return existing
        }
        let existing: FeedSnapshot<T>? = cached(key: key, ttl: ttl)
        do {
            let value = try await fetch()
            let stamp = now()
            if let payload = try? FeedCoding.encoder().encode(value) {
                cache.write(key: key, entry: CachedEntry(fetchedAt: stamp, payload: payload))
            }
            return FeedSnapshot(value: value, lastUpdated: stamp, state: .revalidated, message: nil)
        } catch {
            if let existing, existing.value != nil {
                return FeedSnapshot(
                    value: existing.value,
                    lastUpdated: existing.lastUpdated,
                    state: .staleFallback,
                    message: "Showing cached data"
                )
            }
            return FeedSnapshot(value: nil, lastUpdated: nil, state: .unavailable, message: "Unavailable")
        }
    }
}

public enum Freshness {
    public static func label(lastUpdated: Date?, now: Date, timeZone: TimeZone) -> String {
        guard let lastUpdated else { return "No cached update" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "h:mm a zzz"
        return "Last updated \(formatter.string(from: lastUpdated))"
    }
}

public enum Units {
    public static func fahrenheit(fromCelsius celsius: Double) -> Double {
        celsius * 9.0 / 5.0 + 32.0
    }

    public static func milesPerHour(fromKilometersPerHour kmh: Double) -> Double {
        kmh * 0.62137119223733
    }

    public static func milesPerHour(fromMetersPerSecond mps: Double) -> Double {
        mps * 2.2369362920544
    }

    public static func milesPerHour(fromKnots knots: Double) -> Double {
        knots * 1.15078
    }

    public static func wholeMilesPerHour(fromKnots knots: Double) -> Int {
        Int(milesPerHour(fromKnots: knots).rounded())
    }

    public static func statuteMiles(fromMeters meters: Double) -> Double {
        meters / 1609.344
    }

    /// Converts a National Weather Service visibility quantity into statute miles.
    /// Missing units default to meters, which is what KBRO reports.
    public static func statuteMiles(value: Double, unitCode: String?) -> Double? {
        let unit = (unitCode ?? "").lowercased()
        if unit.contains("km") {
            return value * 0.62137119223733
        }
        if unit.contains("mi") {
            return value
        }
        return statuteMiles(fromMeters: value)
    }

    /// Converts a National Weather Service quantitative value into miles per hour when the unit is known.
    public static func milesPerHour(value: Double, unitCode: String?) -> Double? {
        let unit = (unitCode ?? "").lowercased()
        if unit.contains("km_h") || unit.contains("km/h") {
            return milesPerHour(fromKilometersPerHour: value)
        }
        if unit.contains("m_s") || unit.contains("m/s") {
            return milesPerHour(fromMetersPerSecond: value)
        }
        if unit.contains("kn") || unit.contains("knot") {
            return milesPerHour(fromKnots: value)
        }
        if unit.contains("mph") || unit.contains("mi_h") {
            return value
        }
        return nil
    }
}

public enum Compass {
    public static func cardinal(degrees: Double) -> String {
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        let positive = normalized < 0 ? normalized + 360 : normalized
        let index = Int((positive + 22.5) / 45.0) % names.count
        return names[index]
    }
}

enum URLLiteral {
    static func make(_ string: String) -> URL {
        guard let url = URL(string: string) else {
            preconditionFailure("Invalid URL literal \(string)")
        }
        return url
    }
}
