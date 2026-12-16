import Foundation
import Observation
import os

/// The GAK sign-in that backs sync, in a Keychain service of its own: no account's vault can read it,
/// and signing out of sync never touches an account.
struct UsageSyncCredential: Codable, Equatable, Sendable {
    var token: String
    var userID: String
    var userName: String?
}

protocol UsageSyncVault: Sendable {
    func load() throws -> UsageSyncCredential?
    func save(_ credential: UsageSyncCredential) throws
    func delete() throws
}

struct KeychainUsageSyncVault: UsageSyncVault {
    static let service = "com.ganidhu.tokencentral.usage-sync"
    private static let itemID = UUID(uuidString: "8F4C6E2A-7D51-4A3C-9E0E-6A9E7D2E0001")!
    private let items = KeychainItems(service: service)

    func load() throws -> UsageSyncCredential? {
        try items.load(Self.itemID).map { try JSONDecoder().decode(UsageSyncCredential.self, from: $0) }
    }

    func save(_ credential: UsageSyncCredential) throws {
        try items.save(JSONEncoder().encode(credential), for: Self.itemID)
    }

    func delete() throws {
        try items.delete(Self.itemID)
    }
}

struct InMemoryUsageSyncVault: UsageSyncVault {
    let storage = OSAllocatedUnfairLock<UsageSyncCredential?>(initialState: nil)

    func load() throws -> UsageSyncCredential? { storage.withLock { $0 } }
    func save(_ credential: UsageSyncCredential) throws { storage.withLock { $0 = credential } }
    func delete() throws { storage.withLock { $0 = nil } }
}

/// Owns web sync: the GAK device sign-in, and pushing each refresh's snapshots to the backend. The
/// store pushes only what changed since the last accepted push, never more than the debounce allows.
@MainActor
@Observable
final class UsageSyncStore {
    enum SignInState: Equatable {
        case signedOut
        /// The code the user types on the GAK page, with the page's address.
        case awaitingApproval(userCode: String, verificationURL: URL)
        case signedIn(userName: String?)
    }

    private(set) var signInState: SignInState = .signedOut
    private(set) var lastPushAt: Date?
    private(set) var errorMessage: String?
    /// Whether a push is in flight or due; the settings row reads as "syncing".
    private(set) var pushing = false

    @ObservationIgnored private let client: UsageSyncClient
    @ObservationIgnored private let vault: any UsageSyncVault
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var signInTask: Task<Void, Never>?
    @ObservationIgnored private var pushTask: Task<Void, Never>?
    @ObservationIgnored private var lastPushedPayload: Data?
    @ObservationIgnored private var pendingPayload: Data?
    @ObservationIgnored private let debounce: TimeInterval

    private static let deviceIDKey = "usageSyncDeviceID"
    private static let defaultDebounce: TimeInterval = 20
    static let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"

    init(client: UsageSyncClient = UsageSyncClient(), vault: any UsageSyncVault = KeychainUsageSyncVault(),
         defaults: UserDefaults = .standard, debounce: TimeInterval = UsageSyncStore.defaultDebounce, now: @escaping () -> Date = Date.init) {
        self.client = client
        self.vault = vault
        self.defaults = defaults
        self.debounce = debounce
        self.now = now
        if let credential = try? vault.load() {
            signInState = .signedIn(userName: credential.userName)
        }
    }

    var deviceID: String {
        if let stored = defaults.string(forKey: Self.deviceIDKey) { return stored }
        let created = UUID().uuidString.lowercased()
        defaults.set(created, forKey: Self.deviceIDKey)
        return created
    }

    var deviceName: String {
        Host.current().localizedName ?? ProcessInfo.processInfo.hostName
    }

    func signIn(openURL: @escaping (URL) -> Void) {
        guard signInTask == nil else { return }
        errorMessage = nil
        signInTask = Task { [weak self] in
            guard let self else { return }
            do {
                let code = try await client.requestDeviceCode()
                guard let verificationURL = [code.verificationURIComplete, code.verificationURI]
                    .compactMap({ $0.flatMap { URL(string: $0) } })
                    .first(where: { $0.scheme == "https" })
                else { throw LoginError.invalidResponse }
                signInState = .awaitingApproval(userCode: code.userCode, verificationURL: verificationURL)
                openURL(verificationURL)

                let token = try await DeviceCodePoller.poll(interval: TimeInterval(code.interval ?? 5), expiresIn: TimeInterval(code.expiresIn)) {
                    try await self.client.pollDeviceToken(deviceCode: code.deviceCode).map(DeviceCodePollResult.complete) ?? .pending
                }
                try Task.checkCancellation()
                let session = try await client.session(token: token.accessToken)
                guard let userID = session.user?.id else { throw LoginError.invalidResponse }
                let credential = UsageSyncCredential(token: token.accessToken, userID: userID, userName: session.user?.name)
                try vault.save(credential)
                try? await client.registerDevice(token: token.accessToken, deviceID: deviceID, name: deviceName, appVersion: Self.appVersion)
                try Task.checkCancellation()
                signInState = .signedIn(userName: credential.userName)
                lastPushedPayload = nil
            } catch is CancellationError {
                // A cancel after the token was saved must not leave it behind: the store would
                // restore signed-in on the next launch and sync would be on anyway.
                try? vault.delete()
                signInState = .signedOut
            } catch {
                AppLog.error(.auth, "sync sign-in failed: \(error.logDescription)")
                errorMessage = error.localizedDescription
                signInState = .signedOut
            }
            signInTask = nil
        }
    }

    func cancelSignIn() {
        signInTask?.cancel()
        signInTask = nil
        if case .awaitingApproval = signInState { signInState = .signedOut }
    }

    func signOut() {
        cancelSignIn()
        pushTask?.cancel()
        pushTask = nil
        pendingPayload = nil
        try? vault.delete()
        signInState = .signedOut
        lastPushAt = nil
        lastPushedPayload = nil
        errorMessage = nil
    }

    /// Called after a refresh pass settles. Encodes the given snapshots, and when anything changed since
    /// the last accepted push, schedules a push after the debounce. A push the backend refuses with 401
    /// signs the user out: GAK revocation is authoritative.
    func push(snapshots: [(accountKey: String, providerKind: String, snapshot: ProviderSnapshot)]) {
        guard case .signedIn = signInState, let credential = try? vault.load() else { return }
        guard client.syncBaseURL.host()?.hasPrefix("tokencentral-sync.example") == false else { return }
        let payload: Data
        do {
            payload = try UsageSyncWireFormat.payload(
                deviceID: deviceID, deviceName: deviceName, appVersion: Self.appVersion, snapshots: snapshots
            )
        } catch {
            AppLog.error(.sync, "sync payload encoding failed: \(error.logDescription)")
            return
        }
        guard payload != lastPushedPayload else { return }
        pendingPayload = payload
        schedulePush(token: credential.token)
    }

    private func schedulePush(token: String) {
        guard pushTask == nil else { return }
        pushTask = Task { [weak self] in
            guard let self else { return }
            pushing = true
            defer { pushing = false; pushTask = nil }
            try? await Task.sleep(for: .seconds(debounce))
            guard !Task.isCancelled else { return }
            while let payload = pendingPayload {
                pendingPayload = nil
                do {
                    let response = try await client.push(token: token, payload: payload)
                    if response.statusCode == 401 || response.statusCode == 403 {
                        AppLog.warn(.sync, "sync sign-in refused with HTTP \(response.statusCode); signing out")
                        signOut()
                        return
                    }
                    guard response.isSuccess else {
                        errorMessage = String(localized: "Sync failed with HTTP \(response.statusCode).")
                        return
                    }
                    lastPushedPayload = payload
                    lastPushAt = now()
                    errorMessage = nil
                } catch is CancellationError {
                    return
                } catch let error as URLError where error.meansOffline {
                    // Offline: the payload stays pending and the next refresh re-arms the push.
                    pendingPayload = payload
                    return
                } catch {
                    AppLog.error(.sync, "sync push failed: \(error.logDescription)")
                    errorMessage = error.localizedDescription
                    return
                }
                if Task.isCancelled { return }
            }
        }
    }
}
