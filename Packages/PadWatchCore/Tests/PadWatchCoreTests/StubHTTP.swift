import Foundation
@testable import PadWatchCore

final class StubHTTP: HTTPFetching, @unchecked Sendable {
    struct Route {
        var match: @Sendable (URLRequest) -> Bool
        var result: Result<(Data, Int, [String: String]?), Error>
    }

    private let lock = NSLock()
    private var routes: [Route] = []
    private(set) var requests: [URLRequest] = []

    func add(url: URL, status: Int = 200, body: Data, headers: [String: String]? = nil) {
        add(match: { $0.url == url }, status: status, body: body, headers: headers)
    }

    func add(matching substring: String, status: Int = 200, body: Data, headers: [String: String]? = nil) {
        add(match: { $0.url?.absoluteString.contains(substring) == true }, status: status, body: body, headers: headers)
    }

    func add(match: @escaping @Sendable (URLRequest) -> Bool, status: Int = 200, body: Data, headers: [String: String]? = nil) {
        lock.lock()
        routes.append(Route(match: match, result: .success((body, status, headers))))
        lock.unlock()
    }

    func failAll(_ error: Error = URLError(.notConnectedToInternet)) {
        lock.lock()
        routes = [Route(match: { _ in true }, result: .failure(error))]
        lock.unlock()
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let route: Route? = {
            lock.lock()
            defer { lock.unlock() }
            requests.append(request)
            return routes.first { $0.match(request) }
        }()
        guard let route else {
            throw URLError(.badURL)
        }
        let (data, status, headers) = try route.result.get()
        let url = request.url ?? URL(string: "https://padwatch.invalid/")!
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers) else {
            throw URLError(.badServerResponse)
        }
        return (data, response)
    }

    var requestedURLs: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return requests.compactMap(\.url)
    }
}

enum Fixture {
    static func data(_ string: String) -> Data {
        Data(string.utf8)
    }

    static func date(_ string: String) -> Date {
        guard let date = FeedCoding.date(from: string) else {
            preconditionFailure("Bad date \(string)")
        }
        return date
    }
}
