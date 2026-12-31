import Foundation

public struct TFRClient: Sendable {
    public static let cacheKey = "faa.tfr.starbase.v1"
    public static let freshTTL: TimeInterval = 5 * 60
    public static let listURL = URLLiteral.make("https://tfr.faa.gov/tfrapi/getTfrList")

    public var http: any HTTPFetching
    public var cache: any ResponseCaching
    public var listURL: URL
    public var now: @Sendable () -> Date
    public var freshTTL: TimeInterval
    public var cacheKey: String
    public var site: LaunchSite

    public init(
        http: any HTTPFetching,
        cache: any ResponseCaching,
        listURL: URL = TFRClient.listURL,
        now: @escaping @Sendable () -> Date = { Date() },
        freshTTL: TimeInterval = TFRClient.freshTTL
    ) {
        self.http = http
        self.cache = cache
        self.listURL = listURL
        self.now = now
        self.freshTTL = freshTTL
        self.cacheKey = Self.cacheKey
        self.site = .starbase
    }

    public init(
        site: LaunchSite,
        http: any HTTPFetching,
        cache: any ResponseCaching,
        listURL: URL = TFRClient.listURL,
        now: @escaping @Sendable () -> Date = { Date() },
        freshTTL: TimeInterval = TFRClient.freshTTL
    ) {
        self.http = http
        self.cache = cache
        self.listURL = listURL
        self.now = now
        self.freshTTL = freshTTL
        self.cacheKey = site.airspaceCacheKey
        self.site = site
    }

    public func cached() -> FeedSnapshot<AirspaceStatus>? {
        RevalidatingLoader(cache: cache, now: now).cached(key: cacheKey, ttl: freshTTL)
    }

    public func load(forceRevalidate: Bool = false) async -> FeedSnapshot<AirspaceStatus> {
        await RevalidatingLoader(cache: cache, now: now).load(
            key: cacheKey,
            ttl: freshTTL,
            forceRevalidate: forceRevalidate
        ) {
            var request = URLRequest(url: listURL)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await http.data(for: request)
            let body = try HTTP.validate(response, data: data)
            return try TFRParser.status(from: body, site: site)
        }
    }
}

public enum TFRParser {
    /// About 80 miles. List items have no geometry, so they match on place names instead.
    public static let matchRadiusDegrees = 1.2
    public static let placeTerms = ["starbase", "boca chica", "brownsville", "south padre", "port isabel"]

    public static func status(from data: Data) throws -> AirspaceStatus {
        try status(from: data, site: .starbase)
    }

    public static func status(from data: Data, site: LaunchSite) throws -> AirspaceStatus {
        let trimmed = data.drop(while: { $0 == 0x20 || $0 == 0x09 || $0 == 0x0A || $0 == 0x0D })
        guard let first = trimmed.first, first == UInt8(ascii: "{") || first == UInt8(ascii: "[") else {
            throw FeedError.undecodable
        }
        let notices: [TFRNotice]
        if first == UInt8(ascii: "[") {
            let items: [ListItem]
            do {
                items = try JSONDecoder().decode([ListItem].self, from: data)
            } catch {
                throw FeedError.undecodable
            }
            notices = items.compactMap { notice(from: $0, site: site) }
        } else {
            let collection: FeatureCollection
            do {
                collection = try JSONDecoder().decode(FeatureCollection.self, from: data)
            } catch {
                throw FeedError.undecodable
            }
            notices = collection.features.compactMap { notice(from: $0, site: site) }
        }
        return summarize(notices, site: site)
    }

    public static func isNear(latitude: Double, longitude: Double) -> Bool {
        isNear(latitude: latitude, longitude: longitude, site: .starbase)
    }

    public static func isNear(latitude: Double, longitude: Double, site: LaunchSite) -> Bool {
        abs(latitude - site.latitude) <= matchRadiusDegrees
            && abs(longitude - site.longitude) <= matchRadiusDegrees
    }

    static func mentionsStarbaseArea(_ text: String) -> Bool {
        mentions(text, site: .starbase)
    }

    static func mentions(_ text: String, site: LaunchSite) -> Bool {
        let lowered = text.lowercased()
        return site.tfrPlaceTerms.contains { lowered.contains($0) }
    }

    private static func summarize(_ notices: [TFRNotice], site: LaunchSite) -> AirspaceStatus {
        let unique = dedupe(notices)
        let launchRelated = unique.filter { $0.kind == .spaceOperations || $0.kind == .hazards }
        let summary: String
        if !launchRelated.isEmpty {
            summary = launchRelated.count == 1 ? "1 launch-area TFR" : "\(launchRelated.count) launch-area TFRs"
        } else if !unique.isEmpty {
            summary = unique.count == 1 ? "1 nearby TFR" : "\(unique.count) nearby TFRs"
        } else {
            summary = "No \(site.shortName)-area TFR"
        }
        return AirspaceStatus(
            activeCount: unique.count,
            launchHazardActive: !launchRelated.isEmpty,
            summary: summary,
            notices: unique
        )
    }

    private static func dedupe(_ notices: [TFRNotice]) -> [TFRNotice] {
        var seen = Set<String>()
        return notices.filter { notice in
            seen.insert(notice.id).inserted
        }
    }

    private static func notice(from item: ListItem, site: LaunchSite) -> TFRNotice? {
        let description = item.description ?? ""
        let blob = "\(description) \(item.state ?? "")"
        guard mentions(blob, site: site) else { return nil }
        let id = item.notamID ?? item.gid ?? description
        guard !id.isEmpty else { return nil }
        return TFRNotice(
            id: id,
            kind: TFRKind.from(type: item.type),
            title: item.type ?? "TFR",
            detail: description.isEmpty ? id : description
        )
    }

    private static func notice(from feature: Feature, site: LaunchSite) -> TFRNotice? {
        let properties = feature.properties
        let description = properties?.description ?? properties?.title ?? ""
        let blob = "\(description) \(properties?.state ?? "") \(properties?.title ?? "")"
        let near = feature.geometry?.coordinates.contains { pair in
            pair.count >= 2 && isNear(latitude: pair[1], longitude: pair[0], site: site)
        } ?? false
        guard near || mentions(blob, site: site) else { return nil }
        let id = properties?.notamID ?? properties?.notamIdCamel ?? properties?.gid ?? description
        guard !id.isEmpty else { return nil }
        return TFRNotice(
            id: id,
            kind: TFRKind.from(type: properties?.type),
            title: properties?.type ?? "TFR",
            detail: description.isEmpty ? id : description
        )
    }
}

private struct ListItem: Decodable {
    var notamID: String?
    var gid: String?
    var type: String?
    var state: String?
    var description: String?

    enum CodingKeys: String, CodingKey {
        case notamID = "notam_id"
        case gid
        case type
        case state
        case description
    }
}

private struct FeatureCollection: Decodable {
    var features: [Feature]
}

private struct Feature: Decodable {
    var properties: FeatureProperties?
    var geometry: Geometry?
}

private struct FeatureProperties: Decodable {
    var notamID: String?
    var notamIdCamel: String?
    var gid: String?
    var type: String?
    var state: String?
    var title: String?
    var description: String?

    enum CodingKeys: String, CodingKey {
        case notamID = "notam_id"
        case notamIdCamel = "notamId"
        case gid
        case type
        case state
        case title
        case description
    }
}

private struct Geometry: Decodable {
    var coordinates: [[Double]]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decodeIfPresent(String.self, forKey: .type)
        if type == "Point" {
            let point = try container.decode([Double].self, forKey: .coordinates)
            coordinates = [point]
            return
        }
        if type == "LineString" {
            coordinates = try container.decode([[Double]].self, forKey: .coordinates)
            return
        }
        // Polygon rings, or a MultiPoint. Flatten one level until coordinate pairs remain.
        if let rings = try? container.decode([[[Double]]].self, forKey: .coordinates) {
            coordinates = rings.flatMap { $0 }
            return
        }
        if let multi = try? container.decode([[[[Double]]]].self, forKey: .coordinates) {
            coordinates = multi.flatMap { $0.flatMap { $0 } }
            return
        }
        coordinates = []
    }

    private enum CodingKeys: String, CodingKey {
        case type
        case coordinates
    }
}
