import Foundation

extension OpenCodeLogin {
    static func refresh(_ refreshToken: String, http: any HTTPClient, now: Date) async throws -> OAuthGrant {
        let response = try await http.postForm(tokenURL, [
            "client_id": clientID,
            "grant_type": "refresh_token",
            "refresh_token": refreshToken
        ])
        return try OAuthTokenResponse(renewal: response, kind: .opencodeGo).grant(now: now)
    }
}

struct OpenCodeUsageClient: Sendable {
    static let usageURL = URL(string: "https://opencode.ai/zen/go/v1/usage")!
    static let usageExportURL = URL(string: "https://opencode.ai/console/api/v2/usage/export")!
    /// The Go subscription as OpenCode Console's own Go page reads it. It names the plan as `product`.
    static let goStatusURL = URL(string: "https://opencode.ai/console/api/go/status")!

    var http: any HTTPClient

    /// Takes either an API key or a Console sign-in's access token, with the workspace the sign-in chose,
    /// sent the way the OpenCode CLI sends it.
    func fetchUsage(token: String, orgID: String?) async throws -> HTTPResponse {
        var headers = ["Accept": "application/json"]
        headers["x-opencode-org-id"] = orgID
        return try await http.get(Self.usageURL, bearer: token, headers: headers)
    }

    /// Console's official CSV export. API keys need no workspace header; a Console sign-in names its workspace.
    func fetchUsageExport(token: String, orgID: String?, range: String) async throws -> HTTPResponse {
        var url = Self.usageExportURL
        url.append(queryItems: [URLQueryItem(name: "range", value: range)])
        var headers = ["Accept": "text/csv"]
        headers["x-org-id"] = orgID
        return try await http.get(url, bearer: token, headers: headers)
    }

    func fetchGoStatus(accessToken: String, orgID: String?) async throws -> HTTPResponse {
        var headers = ["Accept": "application/json"]
        headers["x-org-id"] = orgID
        return try await http.get(Self.goStatusURL, bearer: accessToken, headers: headers)
    }
}
