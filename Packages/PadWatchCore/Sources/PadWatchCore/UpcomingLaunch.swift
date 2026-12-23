import Foundation

/// Picks the next follow-on flights for the Home Upcoming row.
public enum UpcomingSelection {
    /// Next up to `limit` launches after the current hero. Past successes and
    /// failures stay off the row. A missing NET still counts as upcoming.
    public static func followOnLaunches(
        in launches: [Launch],
        excluding hero: Launch?,
        now: Date,
        limit: Int = 2
    ) -> [Launch] {
        let remaining = LaunchFilter.sorted(launches.filter { launch in
            if let hero, launch.id == hero.id { return false }
            switch launch.status {
            case .success, .failure:
                return false
            case .inFlight:
                return true
            case .go, .hold, .scrubbed, .tbd, .unknown:
                break
            }
            guard let net = launch.net else { return true }
            return net >= now
        })
        return Array(remaining.prefix(max(limit, 0)))
    }
}

/// Compact Home-card copy for a follow-on launch.
public enum UpcomingLaunchFormatting {
    /// Relative tag such as `T-3D 14H` inside a week, otherwise a short date like `DEC 27`.
    public static func timingTag(net: Date?, now: Date, timeZone: TimeZone) -> String {
        guard let net else { return "TBD" }
        let interval = net.timeIntervalSince(now)
        if interval > 0, interval < 7 * 86_400 {
            let total = max(0, Int(interval.rounded(.down)))
            let days = total / 86_400
            let hours = (total % 86_400) / 3_600
            let minutes = (total % 3_600) / 60
            if days > 0 {
                return "T-\(days)D \(hours)H"
            }
            if hours > 0 {
                return String(format: "T-%dH %02dM", hours, minutes)
            }
            return "T-\(max(minutes, 0))M"
        }
        if interval <= 0, interval > -86_400 {
            return "TODAY"
        }
        return shortDate(net, timeZone: timeZone)
    }

    /// User-local NET plus pad, e.g. `Dec 27 · 4:30 PM CST · SLC-40`.
    public static func netLine(launch: Launch, timeZone: TimeZone) -> String {
        var parts: [String] = []
        if let net = launch.net {
            parts.append(contentsOf: localDateAndTime(net, timeZone: timeZone))
        } else {
            parts.append("NET TBD")
        }
        if let pad = launch.pad?.trimmingCharacters(in: .whitespacesAndNewlines), !pad.isEmpty {
            parts.append(pad)
        } else if let location = launch.location?.trimmingCharacters(in: .whitespacesAndNewlines), !location.isEmpty {
            parts.append(location)
        }
        return parts.joined(separator: " · ")
    }

    private static func shortDate(_ date: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date).uppercased()
    }

    private static func localDateAndTime(_ date: Date, timeZone: TimeZone) -> [String] {
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = timeZone
        day.dateFormat = "MMM d"

        let time = DateFormatter()
        time.locale = Locale(identifier: "en_US_POSIX")
        time.timeZone = timeZone
        time.dateFormat = "h:mm a zzz"

        return [day.string(from: date), time.string(from: date)]
    }
}
