import Foundation

/// Cadence and cache-boundary rules for PadWatch foreground polling.
///
/// Starbase Conditions (NWS / Open-Meteo) use a 5-minute `freshTTL` that matches
/// `conditionsRefreshInterval`. `RevalidatingLoader` treats an entry as fresh
/// only while `age < ttl`, so a tick at the 5-minute boundary revalidates weather.
/// Launch Library stays on a 7-minute TTL, and beach / TFR stay on 10 minutes,
/// so a 5-minute poll still respects those free APIs and picks up a new payload
/// on the first tick after each feed's TTL expires.
public enum ForegroundRefreshPolicy: Sendable {
    /// Foreground poll for Starbase Conditions and the SpaceX launch schedule.
    public static let conditionsRefreshInterval: TimeInterval = 5 * 60
    /// Foreground poll so a Home-screen SpaceX card can flip from STANDBY to LIVE.
    public static let streamRefreshInterval: TimeInterval = 75

    /// Matches `RevalidatingLoader`: fresh while the entry is strictly younger than `ttl`.
    public static func isCacheFresh(fetchedAt: Date, now: Date, ttl: TimeInterval) -> Bool {
        now.timeIntervalSince(fetchedAt) < ttl
    }

    public static func shouldRevalidate(fetchedAt: Date, now: Date, ttl: TimeInterval) -> Bool {
        !isCacheFresh(fetchedAt: fetchedAt, now: now, ttl: ttl)
    }

    /// Whether a conditions/schedule poll at `now` should hit the network for `ttl`.
    public static func pollShouldFetch(fetchedAt: Date, now: Date, ttl: TimeInterval) -> Bool {
        shouldRevalidate(fetchedAt: fetchedAt, now: now, ttl: ttl)
    }
}

/// Serializes overlapping refreshes so a timer tick and a return to the
/// foreground cannot stack the same network work.
public final class RefreshGate: @unchecked Sendable {
    private let lock = NSLock()
    private var inFlight = false

    public init() {}

    /// Returns `true` when the caller owns the in-flight slot.
    @discardableResult
    public func begin() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if inFlight { return false }
        inFlight = true
        return true
    }

    public func end() {
        lock.lock()
        inFlight = false
        lock.unlock()
    }

    public var isInFlight: Bool {
        lock.lock()
        defer { lock.unlock() }
        return inFlight
    }
}
