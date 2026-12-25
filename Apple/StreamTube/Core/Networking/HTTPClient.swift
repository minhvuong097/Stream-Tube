import Foundation
import CFNetwork

enum NetworkError: LocalizedError, Sendable {
    case invalidURL(String)
    case http(status: Int, message: String?)
    case transport(String)
    case decoding(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL(let url): return "Invalid URL: \(url)"
        case .http(let status, let message):
            if let message = message, !message.isEmpty { return message }
            return "The server answered HTTP \(status)."
        case .transport(let message): return message
        case .decoding(let message): return "Unexpected response from the server: \(message)"
        case .cancelled: return "The request was cancelled."
        }
    }
}

/// One URLSession-backed HTTP client for every API call in the app.
///
/// It is an actor so the proxy can be swapped from Settings while requests are in
/// flight. Requests use an ephemeral session: nothing is written to a shared cookie
/// jar, and only the OAuth token kept in the Keychain identifies the account.
actor HTTPClient {
    static let shared = HTTPClient()

    private var proxy: ProxySettings = .disabled
    private var session: URLSession

    init() {
        self.session = Self.makeSession(proxy: .disabled)
    }

    /// Applies a proxy change. Existing requests finish on their old session.
    func updateProxy(_ newProxy: ProxySettings) {
        guard newProxy != proxy else { return }
        proxy = newProxy
        let old = session
        session = Self.makeSession(proxy: newProxy)
        old.finishTasksAndInvalidate()
    }

    nonisolated static func makeSession(proxy: ProxySettings) -> URLSession {
        let configuration = makeConfiguration(proxy: proxy)
        return URLSession(configuration: configuration)
    }

    nonisolated static func makeConfiguration(proxy: ProxySettings) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 90
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        if proxy.isEnabled {
            var dictionary: [AnyHashable: Any] = [:]
            let host = proxy.host
            let port = proxy.port
            if proxy.type == .http {
                dictionary[kCFNetworkProxiesHTTPEnable as String] = 1
                dictionary[kCFNetworkProxiesHTTPProxy as String] = host
                dictionary[kCFNetworkProxiesHTTPPort as String] = port
                #if os(macOS)
                dictionary[kCFNetworkProxiesHTTPSEnable as String] = 1
                dictionary[kCFNetworkProxiesHTTPSProxy as String] = host
                dictionary[kCFNetworkProxiesHTTPSPort as String] = port
                #endif
                // On iOS the HTTP proxy keys apply to HTTPS requests too; the
                // separate HTTPS keys are only declared on macOS.
            } else if proxy.type == .socks {
                // CFNetwork marks the SOCKS constants unavailable on iOS but
                // reads the same string keys from the proxy dictionary.
                dictionary["SOCKSEnable"] = 1
                dictionary["SOCKSProxy"] = host
                dictionary["SOCKSPort"] = port
            }
            configuration.connectionProxyDictionary = dictionary
        }
        return configuration
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw NetworkError.decoding("Not an HTTP response")
            }
            return (data, http)
        } catch let error as NetworkError {
            throw error
        } catch let error as URLError where error.code == .cancelled {
            throw NetworkError.cancelled
        } catch let error as URLError {
            throw NetworkError.transport(error.localizedDescription)
        } catch {
            throw NetworkError.transport(error.localizedDescription)
        }
    }

    /// Builds and sends a request, returning data and the HTTP status without
    /// treating non-2xx answers as errors (SponsorBlock uses 404 for "no segments").
    func request(
        _ urlString: String,
        method: String = "GET",
        headers: [String: String] = [:],
        body: Data? = nil
    ) async throws -> (Data, Int, [AnyHashable: Any]) {
        guard let url = URL(string: urlString) else { throw NetworkError.invalidURL(urlString) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await send(request)
        return (data, response.statusCode, response.allHeaderFields)
    }

    func getData(_ urlString: String, headers: [String: String] = [:]) async throws -> Data {
        let (data, status, _) = try await request(urlString, headers: headers)
        guard (200..<300).contains(status) else {
            throw NetworkError.http(status: status, message: errorMessage(data))
        }
        return data
    }

    func getText(_ urlString: String, headers: [String: String] = [:]) async throws -> String {
        let data = try await getData(urlString, headers: headers)
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    func getJSON(_ urlString: String, headers: [String: String] = [:]) async throws -> Any {
        let data = try await getData(urlString, headers: headers)
        guard let object = J.parse(data) else { throw NetworkError.decoding("Malformed JSON") }
        return object
    }

    func postJSON(
        _ urlString: String,
        body: Any,
        headers: [String: String] = [:],
        acceptableStatus: Range<Int> = 200..<300
    ) async throws -> Any {
        guard JSONSerialization.isValidJSONObject(body) else {
            throw NetworkError.decoding("Request body is not valid JSON")
        }
        let data = try JSONSerialization.data(withJSONObject: body)
        var allHeaders = headers
        allHeaders["Content-Type"] = "application/json"
        let (responseData, status, _) = try await request(urlString, method: "POST", headers: allHeaders, body: data)
        guard acceptableStatus.contains(status) else {
            throw NetworkError.http(status: status, message: errorMessage(responseData))
        }
        guard let object = J.parse(responseData) else {
            throw NetworkError.decoding("Malformed JSON (HTTP \(status))")
        }
        return object
    }

    /// Sends an `application/x-www-form-urlencoded` body (OAuth endpoints expect this).
    func postForm(_ urlString: String, fields: [String: String], headers: [String: String] = [:]) async throws -> (Data, Int) {
        guard let url = URL(string: urlString) else { throw NetworkError.invalidURL(urlString) }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let body = fields.map { key, value in
            let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(encodedKey)=\(encodedValue)"
        }.joined(separator: "&")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        let (data, response) = try await send(request)
        return (data, response.statusCode)
    }

    private func errorMessage(_ data: Data) -> String? {
        if let object = J.parse(data) {
            if let message = J.str(J.find(object, "message")), !message.isEmpty { return message }
            if let message = J.str(J.at(object, "/error/message")), !message.isEmpty { return message }
        }
        let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let text = text, !text.isEmpty else { return nil }
        return String(text.prefix(200))
    }
}

/// Constants shared by the InnerTube and OAuth calls.
enum APIEnvironment {
    static let origin = "https://www.youtube.com"
    static let innerTubeBase = "https://www.youtube.com/youtubei/v1"
    static let browserUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15"
    static let suggestionBase = "https://suggestqueries-clients6.youtube.com/complete/search"
    static let rydBase = "https://returnyoutubedislikeapi.com"
    static let dearrowThumbBase = "https://dearrow-thumb.ajay.app"
}
