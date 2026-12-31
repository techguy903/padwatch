import Foundation

public struct OpenMeteoClient: Sendable {
    public static let cacheKey = "openmeteo.starbase.winds.v1"
    public static let freshTTL: TimeInterval = 5 * 60

    public static var forecastURL: URL {
        forecastURL(
            latitude: StarbaseSite.latitude,
            longitude: StarbaseSite.longitude,
            timeZoneIdentifier: StarbaseSite.timeZoneIdentifier,
            precise: false
        )
    }

    public static func forecastURL(
        latitude: Double,
        longitude: Double,
        timeZoneIdentifier: String,
        precise: Bool = true
    ) -> URL {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        let lat = precise ? LaunchSite.starbase.coordinate(latitude) : StarbaseSite.coordinate(latitude)
        let lon = precise ? LaunchSite.starbase.coordinate(longitude) : StarbaseSite.coordinate(longitude)
        components.queryItems = [
            URLQueryItem(name: "latitude", value: lat),
            URLQueryItem(name: "longitude", value: lon),
            URLQueryItem(name: "current", value: "wind_speed_10m,wind_direction_10m,wind_gusts_10m,temperature_2m,visibility"),
            URLQueryItem(
                name: "hourly",
                value: "wind_speed_1000hPa,wind_direction_1000hPa,wind_speed_850hPa,wind_direction_850hPa,wind_speed_700hPa,wind_direction_700hPa,wind_speed_500hPa,wind_direction_500hPa"
            ),
            URLQueryItem(name: "wind_speed_unit", value: "kn"),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "timezone", value: timeZoneIdentifier)
        ]
        return components.url!
    }

    public var http: any HTTPFetching
    public var cache: any ResponseCaching
    public var forecastURL: URL
    public var now: @Sendable () -> Date
    public var freshTTL: TimeInterval
    public var cacheKey: String
    public var timeZone: TimeZone

    public init(
        http: any HTTPFetching,
        cache: any ResponseCaching,
        forecastURL: URL = OpenMeteoClient.forecastURL,
        now: @escaping @Sendable () -> Date = { Date() },
        freshTTL: TimeInterval = OpenMeteoClient.freshTTL
    ) {
        self.http = http
        self.cache = cache
        self.forecastURL = forecastURL
        self.now = now
        self.freshTTL = freshTTL
        self.cacheKey = Self.cacheKey
        self.timeZone = StarbaseSite.timeZone
    }

    public init(
        site: LaunchSite,
        http: any HTTPFetching,
        cache: any ResponseCaching,
        now: @escaping @Sendable () -> Date = { Date() },
        freshTTL: TimeInterval = OpenMeteoClient.freshTTL
    ) {
        self.http = http
        self.cache = cache
        self.forecastURL = Self.forecastURL(
            latitude: site.latitude,
            longitude: site.longitude,
            timeZoneIdentifier: site.timeZoneIdentifier,
            precise: true
        )
        self.now = now
        self.freshTTL = freshTTL
        self.cacheKey = site.windsCacheKey
        self.timeZone = site.timeZone
    }

    public func cached() -> FeedSnapshot<WindProfile>? {
        RevalidatingLoader(cache: cache, now: now).cached(key: cacheKey, ttl: freshTTL)
    }

    public func load(forceRevalidate: Bool = false) async -> FeedSnapshot<WindProfile> {
        await RevalidatingLoader(cache: cache, now: now).load(
            key: cacheKey,
            ttl: freshTTL,
            forceRevalidate: forceRevalidate
        ) {
            let request = URLRequest(url: forecastURL)
            let (data, response) = try await http.data(for: request)
            let body = try HTTP.validate(response, data: data)
            return try OpenMeteoParser.profile(from: body, timeZone: timeZone)
        }
    }
}

public enum OpenMeteoParser {
    public static func profile(from data: Data, timeZone: TimeZone) throws -> WindProfile {
        let document: MeteoDocument
        do {
            document = try JSONDecoder().decode(MeteoDocument.self, from: data)
        } catch {
            throw FeedError.undecodable
        }
        let observedAt = document.current?.time.flatMap { localDate($0, timeZone: timeZone) }
        let index = nearestIndex(times: document.hourly?.time ?? [], target: observedAt, timeZone: timeZone)
        let hourly = document.hourly
        let levels: [WindLevel] = [
            level("1000", label: "1000 hPa", speed: hourly?.windSpeed1000, direction: hourly?.windDirection1000, index: index),
            level("850", label: "850 hPa", speed: hourly?.windSpeed850, direction: hourly?.windDirection850, index: index),
            level("700", label: "700 hPa", speed: hourly?.windSpeed700, direction: hourly?.windDirection700, index: index),
            level("500", label: "500 hPa", speed: hourly?.windSpeed500, direction: hourly?.windDirection500, index: index)
        ].compactMap { $0 }
        return WindProfile(
            surfaceSpeedKnots: document.current?.windSpeed10m,
            surfaceGustKnots: document.current?.windGusts10m,
            surfaceDirectionDegrees: document.current?.windDirection10m,
            surfaceTemperatureCelsius: document.current?.temperature2m,
            surfaceVisibilityMeters: document.current?.visibility,
            upperLevels: levels,
            observedAt: observedAt
        )
    }

    private static func level(
        _ id: String,
        label: String,
        speed: [Double?]?,
        direction: [Double?]?,
        index: Int?
    ) -> WindLevel? {
        guard let index, let speed, index < speed.count else { return nil }
        let directionValue = direction.flatMap { index < $0.count ? $0[index] : nil }
        return WindLevel(id: id, label: label, speedKnots: speed[index], directionDegrees: directionValue)
    }

    private static func nearestIndex(times: [String], target: Date?, timeZone: TimeZone) -> Int? {
        let dates = times.compactMap { localDate($0, timeZone: timeZone) }
        guard !dates.isEmpty else { return nil }
        guard let target else { return 0 }
        return dates.enumerated().min { lhs, rhs in
            abs(lhs.element.timeIntervalSince(target)) < abs(rhs.element.timeIntervalSince(target))
        }?.offset
    }

    private static func localDate(_ string: String, timeZone: TimeZone) -> Date? {
        if let internet = FeedCoding.date(from: string) { return internet }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        if let date = formatter.date(from: string) { return date }
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: string)
    }
}

private struct MeteoDocument: Decodable {
    var current: Current?
    var hourly: Hourly?

    struct Current: Decodable {
        var time: String?
        var windSpeed10m: Double?
        var windDirection10m: Double?
        var windGusts10m: Double?
        var temperature2m: Double?
        var visibility: Double?

        enum CodingKeys: String, CodingKey {
            case time
            case windSpeed10m = "wind_speed_10m"
            case windDirection10m = "wind_direction_10m"
            case windGusts10m = "wind_gusts_10m"
            case temperature2m = "temperature_2m"
            case visibility
        }
    }

    struct Hourly: Decodable {
        var time: [String]
        var windSpeed1000: [Double?]?
        var windDirection1000: [Double?]?
        var windSpeed850: [Double?]?
        var windDirection850: [Double?]?
        var windSpeed700: [Double?]?
        var windDirection700: [Double?]?
        var windSpeed500: [Double?]?
        var windDirection500: [Double?]?

        enum CodingKeys: String, CodingKey {
            case time
            case windSpeed1000 = "wind_speed_1000hPa"
            case windDirection1000 = "wind_direction_1000hPa"
            case windSpeed850 = "wind_speed_850hPa"
            case windDirection850 = "wind_direction_850hPa"
            case windSpeed700 = "wind_speed_700hPa"
            case windDirection700 = "wind_direction_700hPa"
            case windSpeed500 = "wind_speed_500hPa"
            case windDirection500 = "wind_direction_500hPa"
        }
    }
}
