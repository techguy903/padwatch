import Foundation

/// Cadence and cache-boundary rules for PadWatch foreground polling.
///
/// Launch Weather Conditions (NWS, Open-Meteo, beach/road, and TFR) use a 5-minute
/// `freshTTL` that matches `conditionsRefreshInterval`. The 5-minute timer starts
/// before the first fetch finishes, so a tick can land 1–2 seconds before
/// `fetchedAt + ttl`. Foreground ticks therefore pass `forceRevalidate: true`
/// for those four feeds. Launch Library stays on a 7-minute TTL and is not
/// force-revalidated on automatic ticks, so a foreground app stays under the
/// 15 request/hour free tier.
public enum ForegroundRefreshPolicy: Sendable {
    /// Foreground poll for Launch Weather Conditions and the SpaceX launch schedule.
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
