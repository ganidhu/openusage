import Foundation

struct CapyUsageClient: Sendable {
    static let host = "https://api.capy.ai"

    var http: any HTTPClient

    /// The organization's remaining spendable credit. Whole-org keys only: a project-scoped key is
    /// answered 403, which the runtime reads as "no balance line", not a failure.
    func fetchBalance(apiKey: String) async throws -> HTTPResponse {
        try await http.get(Self.url("/api/v1/usage/balance"), bearer: apiKey, headers: Self.accept)
    }

    /// Daily buckets for `from` up to `to`, split by billing item so models break down. Follows the
    /// cursor and merges every page's rows into one body, so the parser sees a single series.
    func fetchUsageSeries(apiKey: String, from: String, to: String) async throws -> HTTPResponse {
        var cursor: String?
        var items: [Any] = []
        var firstResponse: HTTPResponse?
        for _ in 0..<5 {
            var query = "granularity=day&groupBy=item&limit=1000&from=\(from)&to=\(to)"
            if let cursor { query += "&cursor=\(cursor)" }
            let response = try await http.get(Self.url("/api/v1/usage/series?\(query)"), bearer: apiKey, headers: Self.accept)
            guard response.isSuccess else { return firstResponse ?? response }
            if firstResponse == nil { firstResponse = response }
            guard let page = ProviderParse.jsonObject(response.body),
                  let pageItems = page["items"] as? [Any] else { return response }
            items.append(contentsOf: pageItems)
            guard let next = page["cursor"] as? String, !next.isEmpty, !pageItems.isEmpty else {
                var merged = page
                merged["items"] = items
                merged["cursor"] = nil
                guard let body = try? JSONSerialization.data(withJSONObject: merged) else { return response }
                return HTTPResponse(statusCode: response.statusCode, headers: response.headers, body: body)
            }
            cursor = next
        }
        // More pages than the cap: what was read is still one truthful series of the window's first rows.
        guard let firstResponse, var merged = ProviderParse.jsonObject(firstResponse.body) else {
            return firstResponse ?? HTTPResponse(statusCode: 500, headers: [:], body: Data())
        }
        merged["items"] = items
        let body = (try? JSONSerialization.data(withJSONObject: merged)) ?? Data()
        return HTTPResponse(statusCode: firstResponse.statusCode, headers: firstResponse.headers, body: body)
    }

    private static let accept = ["Accept": "application/json"]

    private static func url(_ path: String) -> URL { URL(string: host + path)! }
}
