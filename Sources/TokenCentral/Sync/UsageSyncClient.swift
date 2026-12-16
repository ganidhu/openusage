import Foundation

/// The GAK TokenCentral desktop client's registration. The client id is public, like every OAuth
/// public-client id; the sign-in itself is what the Keychain protects.
enum UsageSyncAuth {
    static let clientID = "gak_tokencentral_desktop_v1"
    static let scopes = "profile.read email.read devices.write"
    static let gakBaseURL = URL(string: "https://auth.ganidhu.com")!
    /// The deployed tokencentral-sync Supabase edge function. Placeholder until the backend is deployed;
    /// `UsageSyncStore` refuses pushes while this still points at the example host.
    static let syncBaseURL = URL(string: "https://tokencentral-sync.example.supabase.co/functions/v1/tokencentral-sync")!
}

struct GAKDeviceCode: Decodable, Sendable {
    let deviceCode: String
    let userCode: String
    let verificationURI: String?
    let verificationURIComplete: String?
    let expiresIn: Int
    let interval: Int?

    enum CodingKeys: String, CodingKey {
        case deviceCode = "device_code"
        case userCode = "user_code"
        case verificationURI = "verification_uri"
        case verificationURIComplete = "verification_uri_complete"
        case expiresIn = "expires_in"
        case interval
    }
}

struct GAKSessionInfo: Decodable, Sendable {
    struct App: Decodable, Sendable { let id: String; let name: String }
    struct User: Decodable, Sendable { let id: String; let name: String?; let email: String? }
    let ok: Bool
    let app: App?
    let user: User?
}

/// Speaks to GAK for sign-in and to the deployed sync edge function for pushes.
struct UsageSyncClient: Sendable {
    var http: any HTTPClient = URLSessionHTTPClient()
    var gakBaseURL: URL = UsageSyncAuth.gakBaseURL
    var syncBaseURL: URL = UsageSyncAuth.syncBaseURL

    func requestDeviceCode() async throws -> GAKDeviceCode {
        let response = try await http.post(gakBaseURL.appending(path: "/api/auth/device/code"), json: [
            "client_id": UsageSyncAuth.clientID,
            "scope": UsageSyncAuth.scopes
        ])
        guard response.isSuccess, let code = try? JSONDecoder().decode(GAKDeviceCode.self, from: response.body) else {
            throw ProviderError.failed(response)
        }
        return code
    }

    /// Polls once for the device token; nil means the user hasn't approved yet.
    func pollDeviceToken(deviceCode: String) async throws -> OAuthTokenResponse? {
        let response = try await http.post(gakBaseURL.appending(path: "/api/auth/device/token"), json: [
            "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
            "client_id": UsageSyncAuth.clientID,
            "device_code": deviceCode
        ])
        if response.isSuccess,
           let token = try? JSONDecoder().decode(OAuthTokenResponse.self, from: response.body),
           !token.accessToken.isEmpty {
            return token
        }
        if let object = ProviderParse.jsonObject(response.body), let error = object["error"] as? String {
            switch error {
            case "authorization_pending", "slow_down": return nil
            case "expired_token": throw LoginError.failed("GAK sign-in expired. Try again.")
            case "access_denied": throw LoginError.failed("GAK sign-in was denied.")
            default: throw LoginError.failed("GAK sign-in failed. Try again.")
            }
        }
        return nil
    }

    func session(token: String) async throws -> GAKSessionInfo {
        let response = try await http.get(gakBaseURL.appending(path: "/v1/app/session"), bearer: token, headers: [
            "X-GAK-Client-ID": UsageSyncAuth.clientID
        ])
        guard response.isSuccess,
              let session = try? JSONDecoder().decode(GAKSessionInfo.self, from: response.body),
              session.ok else {
            throw ProviderError.failed(response)
        }
        return session
    }

    func registerDevice(token: String, deviceID: String, name: String, appVersion: String) async throws {
        let response = try await http.post(gakBaseURL.appending(path: "/v1/app/devices/register"), json: [
            "deviceId": deviceID,
            "name": name,
            "platform": "macOS",
            "appVersion": appVersion
        ], bearer: token, headers: ["X-GAK-Client-ID": UsageSyncAuth.clientID])
        guard response.isSuccess else { throw ProviderError.failed(response) }
    }

    func push(token: String, payload: Data) async throws -> HTTPResponse {
        try await http.post(syncBaseURL.appending(path: "/push"), json: payload, bearer: token, headers: [
            "X-GAK-Client-ID": UsageSyncAuth.clientID
        ], timeout: 30)
    }
}
