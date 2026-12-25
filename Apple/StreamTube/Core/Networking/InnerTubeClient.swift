import Foundation

/// Options that affect the language/region and account of one InnerTube call.
struct InnerTubeRequestOptions: Sendable {
    var language: String = "en"
    var region: String = "US"
    var bearerToken: String?

    static let `default` = InnerTubeRequestOptions()

    init(language: String = "en", region: String = "US", bearerToken: String? = nil) {
        self.language = language
        self.region = region
        self.bearerToken = bearerToken
    }
}

enum VisitorMode: Sendable {
    case automatic
    case none
    case value(String)
}

struct InnerTubeClientConfig: Sendable {
    var clientName: String
    var clientID: String
    var version: String
    var userAgent: String
    var context: [String: String]
    var wantsVisitorData: Bool
}

enum InnerTubeClientKind: String, Sendable {
    case web, tv, ios, visionOS, androidVR, android

    var config: InnerTubeClientConfig {
        switch self {
        case .web:
            return InnerTubeClientConfig(
                clientName: "WEB",
                clientID: "1",
                version: InnerTubeClient.webVersion,
                userAgent: APIEnvironment.browserUserAgent,
                context: ["clientName": "WEB", "clientVersion": InnerTubeClient.webVersion],
                wantsVisitorData: false
            )
        case .tv:
            return InnerTubeClientConfig(
                clientName: "TVHTML5",
                clientID: "7",
                version: InnerTubeClient.tvVersion,
                userAgent: InnerTubeClient.tvUserAgent,
                context: [
                    "clientName": "TVHTML5", "clientVersion": InnerTubeClient.tvVersion,
                    "deviceMake": "Samsung", "deviceModel": "UKS9800",
                    "osName": "Tizen", "osVersion": "5.5.0", "platform": "TV",
                ],
                wantsVisitorData: false
            )
        case .ios:
            return InnerTubeClientConfig(
                clientName: "IOS",
                clientID: "5",
                version: InnerTubeClient.iosVersion,
                userAgent: InnerTubeClient.iosUserAgent,
                context: [
                    "clientName": "IOS", "clientVersion": InnerTubeClient.iosVersion,
                    "deviceMake": "Apple", "deviceModel": "iPhone16,2",
                    "osName": "iPhone", "osVersion": "18.3.2.22D82",
                    "userAgent": InnerTubeClient.iosUserAgent,
                ],
                wantsVisitorData: false
            )
        case .visionOS:
            return InnerTubeClientConfig(
                clientName: "VISIONOS",
                clientID: "101",
                version: InnerTubeClient.visionVersion,
                userAgent: InnerTubeClient.appleWebUserAgent,
                context: [
                    "clientName": "VISIONOS", "clientVersion": InnerTubeClient.visionVersion,
                    "deviceMake": "Apple", "deviceModel": "RealityDevice17,1",
                    "osName": "visionOS", "osVersion": "26.5.23O471",
                    "userAgent": InnerTubeClient.appleWebUserAgent,
                ],
                wantsVisitorData: true
            )
        case .androidVR:
            return InnerTubeClientConfig(
                clientName: "ANDROID_VR",
                clientID: "28",
                version: InnerTubeClient.androidVRVersion,
                userAgent: InnerTubeClient.androidVRUserAgent,
                context: [
                    "clientName": "ANDROID_VR", "clientVersion": InnerTubeClient.androidVRVersion,
                    "deviceMake": "Oculus", "deviceModel": "Quest 3",
                    "androidSdkVersion": "32", "osName": "Android", "osVersion": "12L",
                    "userAgent": InnerTubeClient.androidVRUserAgent,
                ],
                wantsVisitorData: true
            )
        case .android:
            return InnerTubeClientConfig(
                clientName: "ANDROID",
                clientID: "3",
                version: InnerTubeClient.androidVersion,
                userAgent: InnerTubeClient.androidUserAgent,
                context: [
                    "clientName": "ANDROID", "clientVersion": InnerTubeClient.androidVersion,
                    "androidSdkVersion": "30", "osName": "Android", "osVersion": "11",
                    "userAgent": InnerTubeClient.androidUserAgent,
                ],
                wantsVisitorData: true
            )
        }
    }
}

/// YouTube's internal API, as youtube.com and the YouTube apps call it.
actor InnerTubeClient {
    static let webVersion = "2.20251120.01.00"
    static let tvVersion = "5.20251120"
    static let visionVersion = "1.02"
    static let iosVersion = "20.10.4"
    static let androidVRVersion = "1.65.10"
    static let androidVersion = "20.10.38"

    static let appleWebUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
    static let iosUserAgent = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
    static let tvUserAgent = "Mozilla/5.0 (SMART-TV; Linux; Tizen 2.4.0) AppleWebKit/538.1 (KHTML, like Gecko) Version/2.4.0 TV Safari/538.1"
    static let androidVRUserAgent = "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
    static let androidUserAgent = "com.google.android.youtube/20.10.38 (Linux; U; Android 11) gzip"

    private let http: HTTPClient
    private var visitorData: String?
    private var visitorFetchedAt: Date?

    init(http: HTTPClient = .shared) {
        self.http = http
    }

    /// Calls youtubei/v1/[endpoint] with the client context added to the body.
    func call(
        _ endpoint: String,
        client: InnerTubeClientKind = .web,
        body: [String: Any] = [:],
        options: InnerTubeRequestOptions = .default,
        visitor: VisitorMode = .automatic
    ) async throws -> [String: Any] {
        let config = client.config
        var clientContext = config.context
        clientContext["hl"] = options.language
        clientContext["gl"] = options.region

        let visitorValue: String?
        switch visitor {
        case .automatic:
            visitorValue = config.wantsVisitorData ? (await visitorID()) : nil
        case .none:
            visitorValue = nil
        case .value(let value):
            visitorValue = value.isEmpty ? nil : value
        }
        if let visitorValue = visitorValue {
            clientContext["visitorData"] = visitorValue
        }

        var payload = body
        payload["context"] = ["client": clientContext]

        var headers: [String: String] = [
            "User-Agent": config.userAgent,
            "X-YouTube-Client-Name": config.clientID,
            "X-YouTube-Client-Version": config.version,
            "Origin": APIEnvironment.origin,
            "Accept-Language": "\(options.language)-\(options.region),\(options.language);q=0.8",
        ]
        if client != .tv && client != .web {
            headers["X-Youtube-Client-Name"] = config.clientID
        }
        if let visitorValue = visitorValue {
            headers["X-Goog-Visitor-Id"] = visitorValue
        }
        if let token = options.bearerToken, client == .tv || client == .web {
            headers["Authorization"] = "Bearer \(token)"
        }
        headers["X-Goog-Api-Format-Version"] = "2"

        let url = "\(APIEnvironment.innerTubeBase)/\(endpoint)?prettyPrint=false"
        let response = try await http.postJSON(url, body: payload, headers: headers)
        guard let dictionary = response as? [String: Any] else {
            throw NetworkError.decoding("InnerTube returned \(type(of: response))")
        }
        // Remember the visitor YouTube handed us; player requests reuse it.
        if let returned = J.s(dictionary, "/responseContext/visitorData"), !returned.isEmpty,
           returned != visitorData, client != .ios {
            visitorData = returned
            visitorFetchedAt = Date()
        }
        return dictionary
    }

    /// Anonymous visitor id. Player requests carrying one are less likely to be
    /// answered with "Sign in to confirm you're not a bot".
    func visitorID(forceRefresh: Bool = false) async -> String? {
        if !forceRefresh, let visitorData = visitorData, let fetched = visitorFetchedAt,
           Date().timeIntervalSince(fetched) < 6 * 3600 {
            return visitorData
        }
        do {
            let response = try await call(
                "visitor_id",
                client: .web,
                body: [:],
                options: InnerTubeRequestOptions(language: "en", region: "US"),
                visitor: .none
            )
            if let value = J.s(response, "/responseContext/visitorData"), !value.isEmpty {
                visitorData = value
                visitorFetchedAt = Date()
                return value
            }
        } catch {
            // Visitor data is best-effort.
        }
        return nil
    }

    func clearVisitor() {
        visitorData = nil
        visitorFetchedAt = nil
    }

    /// Returns the first value under `key` if it is a non-empty string.
    nonisolated static func nonEmpty(_ value: Any?) -> String? {
        guard let string = J.str(value), !string.isEmpty else { return nil }
        return string
    }

    /// Converts a non-OK playabilityStatus into an error, or nil when playable.
    nonisolated static func playabilityError(_ response: [String: Any], label: String? = nil) -> Error? {
        let status = J.s(response, "/playabilityStatus/status") ?? ""
        if status == "OK" { return nil }
        let reason = J.s(response, "/playabilityStatus/reason") ?? ""
        let detail: String
        switch (status.isEmpty, reason.isEmpty) {
        case (_, true): detail = status
        case (true, false): detail = reason
        case (false, false): detail = reason.lowercased() == status.lowercased() ? reason : "\(reason) (\(status))"
        }
        return InnerTubeError.playability(status: status, reason: detail, label: label)
    }
}

enum InnerTubeError: LocalizedError, Sendable {
    case playability(status: String, reason: String, label: String?)
    case missing(String)

    var errorDescription: String? {
        switch self {
        case .playability(let status, let reason, let label):
            let text = reason.isEmpty ? status : reason
            if let label = label, !label.isEmpty { return "\(label): \(text)" }
            return text
        case .missing(let what): return what
        }
    }

    var needsSignIn: Bool {
        if case .playability(let status, let reason, _) = self {
            return status == "LOGIN_REQUIRED" || reason.lowercased().contains("sign in")
        }
        return false
    }
}
