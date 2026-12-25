import Foundation
import Combine

struct AccountInfo: Codable, Hashable, Sendable {
    var name: String
    var handle: String?
    var avatar: String?
}

/// A code the user approves on youtube.com/activate (Google's device flow).
struct DeviceCodeInfo: Identifiable, Equatable, Sendable {
    let id = UUID()
    var deviceCode: String
    var userCode: String
    var intervalSec: Int
    var expiresInSec: Int
    var createdAt: Date = Date()

    var activateURL: URL? {
        var components = URLComponents(string: "https://www.youtube.com/activate")
        components?.queryItems = [URLQueryItem(name: "user_code", value: userCode)]
        return components?.url
    }

    var expiresAt: Date { createdAt.addingTimeInterval(TimeInterval(expiresInSec)) }
}

enum PollOutcome: Sendable {
    case pending
    case slowDown
    case approved(AccountInfo)
}

enum AccountError: LocalizedError, Sendable {
    case notSignedIn
    case signIn(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Sign in with your YouTube account first."
        case .signIn(let message): return message
        }
    }
}

private struct TVSession: Codable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var account: AccountInfo
}

/// YouTube account connection using the TV sign-in (Google device flow).
/// Only the refresh token and account card are persisted, in the Keychain.
/// Browsing (feeds, subscriptions, likes) is read-only with this session.
@MainActor
final class AccountStore: ObservableObject {
    static let shared = AccountStore()

    @Published private(set) var account: AccountInfo?
    @Published private(set) var isBusy = false

    private let keychainAccount = "tv-session"
    private let http = HTTPClient.shared
    private let innerTube = InnerTubeClient()
    private var session: TVSession?
    private var refreshTask: Task<String?, Never>?

    // The TV device flow client YouTube's own TV clients use.
    private let clientID = "861556708454-d6dlm3lh05idd8npek18k6be8ba3oc68.apps.googleusercontent.com"
    private let clientSecret = "SboVhoG9s0rNafixCSGGKXAT"
    private let scope = "http://gdata.youtube.com https://www.googleapis.com/auth/youtube-paid-content"

    var isSignedIn: Bool { account != nil }

    init() {
        loadSession()
    }

    private func loadSession() {
        guard let data = KeychainStore.load(account: keychainAccount) else { return }
        if let decoded = try? JSONDecoder().decode(TVSession.self, from: data) {
            session = decoded
            account = decoded.account
        }
    }

    private func persist(_ newSession: TVSession?) {
        session = newSession
        account = newSession?.account
        if let newSession = newSession, let data = try? JSONEncoder().encode(newSession) {
            KeychainStore.save(data, account: keychainAccount)
        } else {
            KeychainStore.delete(account: keychainAccount)
        }
    }

    // MARK: Device flow

    func startSignIn() async throws -> DeviceCodeInfo {
        var bytes = [UInt8](repeating: 0, count: 16)
        for index in bytes.indices { bytes[index] = UInt8.random(in: 0...255) }
        let deviceId = bytes.map { String(format: "%02x", $0) }.joined()
        let (data, status) = try await http.postForm(
            "https://www.youtube.com/o/oauth2/device/code",
            fields: [
                "client_id": clientID,
                "scope": scope,
                "device_id": deviceId,
                "device_model": "ytlr::",
            ]
        )
        let json = J.parse(data) as? [String: Any] ?? [:]
        guard (200..<300).contains(status),
              let deviceCode = J.str(json["device_code"]),
              let userCode = J.str(json["user_code"]) else {
            let message = J.str(json["error_description"]) ?? J.str(json["error"]) ?? "YouTube did not return a sign-in code."
            throw AccountError.signIn(message)
        }
        return DeviceCodeInfo(
            deviceCode: deviceCode,
            userCode: userCode,
            intervalSec: min(max(J.int(json["interval"]) ?? 5, 1), 60),
            expiresInSec: J.int(json["expires_in"]) ?? 1800
        )
    }

    /// One poll of the token endpoint. The UI calls this every `intervalSec` seconds.
    func poll(_ code: DeviceCodeInfo) async throws -> PollOutcome {
        let (data, _) = try await http.postForm(
            "https://www.youtube.com/o/oauth2/token",
            fields: [
                "client_id": clientID,
                "client_secret": clientSecret,
                "code": code.deviceCode,
                "grant_type": "http://oauth.net/grant_type/device/1.0",
            ]
        )
        let json = J.parse(data) as? [String: Any] ?? [:]
        if let error = J.str(json["error"]) {
            switch error {
            case "authorization_pending": return .pending
            case "slow_down": return .slowDown
            case "expired_token": throw AccountError.signIn("The code expired. Start the sign-in again.")
            case "access_denied": throw AccountError.signIn("Sign-in was cancelled.")
            default: throw AccountError.signIn(J.str(json["error_description"]) ?? "Sign-in failed (\(error)).")
            }
        }
        guard let access = J.str(json["access_token"]), let refresh = J.str(json["refresh_token"]), !refresh.isEmpty else {
            throw AccountError.signIn("Sign-in failed: YouTube sent no tokens.")
        }
        let info = (try? await fetchAccount(accessToken: access)) ?? AccountInfo(name: "YouTube account")
        let expires = Date().addingTimeInterval(TimeInterval(max((J.int(json["expires_in"]) ?? 3600) - 60, 60)))
        persist(TVSession(accessToken: access, refreshToken: refresh, expiresAt: expires, account: info))
        return .approved(info)
    }

    private func fetchAccount(accessToken: String) async throws -> AccountInfo {
        var options = InnerTubeRequestOptions()
        options.bearerToken = accessToken
        let response = try await innerTube.call(
            "account/accounts_list",
            client: .tv,
            body: ["accountReadMask": ["returnOwner": true]],
            options: options
        )
        let item = J.find(response, "accountItem") ?? J.find(response, "accountItemRenderer") ?? response
        let name = J.optText((item as? [String: Any])?["accountName"]) ?? "YouTube account"
        return AccountInfo(
            name: name,
            handle: J.optText((item as? [String: Any])?["channelHandle"]),
            avatar: J.bestThumb((item as? [String: Any])?["accountPhoto"])
        )
    }

    // MARK: Token handling

    /// A valid OAuth token, refreshing it when it is about to expire.
    func validToken() async -> String? {
        guard let session = session else { return nil }
        if session.expiresAt > Date(), !session.accessToken.isEmpty {
            return session.accessToken
        }
        if let running = refreshTask {
            return await running.value
        }
        let task = Task<String?, Never> { [weak self] in
            guard let self = self else { return nil }
            return await self.refresh()
        }
        refreshTask = task
        let token = await task.value
        refreshTask = nil
        return token
    }

    private func refresh() async -> String? {
        guard let current = session else { return nil }
        do {
            let (data, status) = try await http.postForm(
                "https://www.youtube.com/o/oauth2/token",
                fields: [
                    "client_id": clientID,
                    "client_secret": clientSecret,
                    "refresh_token": current.refreshToken,
                    "grant_type": "refresh_token",
                ]
            )
            let json = J.parse(data) as? [String: Any] ?? [:]
            if let token = J.str(json["access_token"]) {
                let expires = Date().addingTimeInterval(TimeInterval(max((J.int(json["expires_in"]) ?? 3600) - 60, 60)))
                persist(TVSession(accessToken: token, refreshToken: current.refreshToken, expiresAt: expires, account: current.account))
                return token
            }
            // A revoked grant answers 400/401 with invalid_grant: forget the session.
            if status == 400 || status == 401 {
                persist(nil)
            }
        } catch {
            // Network failures keep the session so a later attempt can refresh.
        }
        return nil
    }

    func signOut() async {
        if let current = session {
            if let encoded = current.refreshToken.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let url = URL(string: "https://oauth2.googleapis.com/revoke?token=\(encoded)") {
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                _ = try? await http.send(request)
            }
        }
        persist(nil)
    }

    // MARK: Account actions

    /// kind: "like", "dislike" or "removelike".
    func rate(videoId: String, kind: String) async throws {
        guard let token = await validToken() else { throw AccountError.notSignedIn }
        var options = InnerTubeRequestOptions()
        options.bearerToken = token
        _ = try await innerTube.call("like/\(kind)", client: .tv, body: ["target": ["videoId": videoId]], options: options)
    }

    func setSubscribed(channelId: String, on: Bool) async throws {
        guard let token = await validToken() else { throw AccountError.notSignedIn }
        var options = InnerTubeRequestOptions()
        options.bearerToken = token
        let endpoint = on ? "subscription/subscribe" : "subscription/unsubscribe"
        _ = try await innerTube.call(endpoint, client: .tv, body: ["channelIds": [channelId]], options: options)
    }

    /// Channels the account follows, read from the signed-in subscriptions feed.
    func subscribedChannels(options: InnerTubeRequestOptions) async throws -> [ChannelItem] {
        guard let token = await validToken() else { throw AccountError.notSignedIn }
        var signedIn = options
        signedIn.bearerToken = token
        let response = try await innerTube.call("browse", client: .web, body: ["browseId": "FEchannels"], options: signedIn)
        var channels: [ChannelItem] = []
        var seen = Set<String>()
        for raw in J.findAll(response, "channelRenderer") {
            if let channel = ItemCollector.channelRenderer(raw), seen.insert(channel.id).inserted {
                channels.append(channel)
            }
        }
        if channels.isEmpty {
            let page = ItemCollector.collect(J.at(response, "/contents"))
            for item in page.items {
                if case .channel(let channel) = item, seen.insert(channel.id).inserted {
                    channels.append(channel)
                }
            }
        }
        return channels
    }

    /// Signed-in home feed from the TV client.
    func homeFeed(continuation: String?, options: InnerTubeRequestOptions) async throws -> ItemPage? {
        guard let token = await validToken() else { return nil }
        var signedIn = options
        signedIn.bearerToken = token
        var body: [String: Any] = [:]
        if let continuation = continuation {
            body["continuation"] = continuation
        } else {
            body["browseId"] = "FEwhat_to_watch"
        }
        let response = try await innerTube.call("browse", client: .tv, body: body, options: signedIn)
        let page = ItemCollector.collect(response)
        return ItemPage(items: page.items.filter { item in
            if case .video(let video) = item { return !video.isShort }
            return false
        }, continuation: page.continuation)
    }
}
