import Foundation

/// Every InnerTube request the app makes, in one place. Views and stores call
/// these methods instead of knowing endpoint names or response shapes.
actor YouTubeAPI {
    static let shared = YouTubeAPI()

    private let client: InnerTubeClient
    private let http: HTTPClient
    private let resolver: StreamResolver

    init() {
        let http = HTTPClient.shared
        let client = InnerTubeClient(http: http)
        self.http = http
        self.client = client
        self.resolver = StreamResolver(client: client, http: http)
    }

    // MARK: Feeds

    func home(continuation: String? = nil, options: InnerTubeRequestOptions) async throws -> ItemPage {
        var body: [String: Any] = [:]
        if let continuation = continuation {
            body["continuation"] = continuation
        } else {
            body["browseId"] = "FEwhat_to_watch"
        }
        let response = try await client.call("browse", client: .web, body: body, options: options)
        let page = ItemCollector.collect(response)
        return ItemPage(
            items: page.items.filter { item in
                if case .video(let video) = item { return !video.isShort }
                return false
            },
            continuation: page.continuation
        )
    }

    func homeContinuation(_ token: String, options: InnerTubeRequestOptions) async throws -> ItemPage {
        try await home(continuation: token, options: options)
    }

    /// The signed-in home feed as the TV client returns it. Callers fall back to
    /// the anonymous web feed when this fails.
    func accountHome(continuation: String? = nil, options: InnerTubeRequestOptions) async throws -> ItemPage {
        var body: [String: Any] = [:]
        if let continuation = continuation {
            body["continuation"] = continuation
        } else {
            body["browseId"] = "FEwhat_to_watch"
        }
        let response = try await client.call("browse", client: .tv, body: body, options: options)
        let page = ItemCollector.collect(response)
        return ItemPage(
            items: page.items.filter { item in
                if case .video(let video) = item { return !video.isShort }
                return false
            },
            continuation: page.continuation
        )
    }

    // MARK: Search

    func search(query: String, filters: SearchFilters, continuation: String? = nil, options: InnerTubeRequestOptions) async throws -> ItemPage {
        if let continuation = continuation {
            let response = try await client.call("search", client: .web, body: ["continuation": continuation], options: options)
            let page = ItemCollector.collect(J.at(response, "/onResponseReceivedCommands") ?? response)
            return page
        }
        var body: [String: Any] = ["query": query]
        if let params = filters.encode() { body["params"] = params }
        let response = try await client.call("search", client: .web, body: body, options: options)
        let page = ItemCollector.collect(response)
        return page
    }

    func suggestions(query: String, options: InnerTubeRequestOptions) async throws -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var components = URLComponents(string: APIEnvironment.suggestionBase)
        components?.queryItems = [
            URLQueryItem(name: "client", value: "youtube"),
            URLQueryItem(name: "ds", value: "yt"),
            URLQueryItem(name: "hl", value: options.language),
            URLQueryItem(name: "gl", value: options.region),
            URLQueryItem(name: "q", value: trimmed),
        ]
        guard let url = components?.url?.absoluteString else { return [] }
        let text = try await http.getText(url, headers: ["User-Agent": APIEnvironment.browserUserAgent])
        guard let root = J.parseJSONP(text) as? [Any], root.count > 1 else { return [] }
        var seen = Set<String>()
        var out: [String] = []
        for entry in J.arr(root[1]) {
            let value: String?
            if let list = entry as? [Any] {
                value = J.str(list.first)
            } else {
                value = J.str(entry)
            }
            guard let suggestion = value?.trimmingCharacters(in: .whitespacesAndNewlines), !suggestion.isEmpty else { continue }
            if seen.insert(suggestion.lowercased()).inserted { out.append(suggestion) }
        }
        return out
    }

    // MARK: Shorts

    /// Returns a batch of Shorts ids plus the token that continues the sequence.
    func shortsFeed(sequence: String? = nil, seed: String? = nil, options: InnerTubeRequestOptions) async throws -> (items: [VideoItem], next: String?) {
        var first: [VideoItem] = []
        let token: String
        if let sequence = sequence {
            token = sequence
        } else if let seed = seed, !seed.isEmpty {
            let bytes = Data(seed.utf8)
            var payload = Data([0x0A, UInt8(truncatingIfNeeded: bytes.count)])
            payload.append(bytes)
            token = payload.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
        } else {
            let response = try await client.call(
                "reel/reel_item_watch",
                client: .web,
                body: [
                    "params": "CA8%3D",
                    "disablePlayerResponse": true,
                    "inputType": "REEL_WATCH_INPUT_TYPE_SEEDLESS",
                ],
                options: options
            )
            let endpoint = response["replacementEndpoint"]
            if !J.isAd(endpoint), let id = J.s(endpoint, "/reelWatchEndpoint/videoId"), !id.isEmpty {
                first.append(shortItem(id))
            }
            guard let continuation = J.str(response["sequenceContinuation"]), !continuation.isEmpty else {
                throw InnerTubeError.missing("YouTube did not return a Shorts feed.")
            }
            token = continuation
        }

        let response = try await client.call("reel/reel_watch_sequence", client: .web, body: ["sequenceParams": token], options: options)
        var items = first
        for entry in J.arr(response["entries"]) where !J.isAd(entry) {
            guard let id = J.s(entry, "/command/reelWatchEndpoint/videoId"), !id.isEmpty else { continue }
            items.append(shortItem(id))
        }
        var seen = Set<String>()
        items = items.filter { seen.insert($0.id).inserted }
        return (items, J.s(response, "/continuationEndpoint/continuationCommand/token"))
    }

    private func shortItem(_ id: String) -> VideoItem {
        VideoItem(
            id: id,
            title: "",
            thumbnail: "https://i.ytimg.com/vi/\(id)/oar2.jpg",
            isShort: true
        )
    }

    // MARK: Watch page and playback

    func watchNext(videoId: String, options: InnerTubeRequestOptions, bearerToken: String? = nil) async throws -> WatchNextInfo {
        var signedIn = options
        signedIn.bearerToken = bearerToken
        let response = try await client.call("next", client: .web, body: ["videoId": videoId], options: signedIn)
        return WatchNextParser.parse(response)
    }

    func relatedContinuation(_ token: String, options: InnerTubeRequestOptions) async throws -> ItemPage {
        let response = try await client.call("next", client: .web, body: ["continuation": token], options: options)
        let page = ItemCollector.collect(response)
        let related = page.items.filter { item in
            if case .video = item { return true }
            return false
        }
        return ItemPage(items: related.isEmpty ? page.items : related, continuation: page.continuation)
    }

    func related(videoId: String, options: InnerTubeRequestOptions) async throws -> [ContentItem] {
        let info = try await watchNext(videoId: videoId, options: options)
        return info.related
    }

    func resolve(videoId: String, options: InnerTubeRequestOptions) async throws -> PlayableInfo {
        try await resolver.resolve(videoId: videoId, options: options)
    }

    // MARK: Comments

    func comments(continuation token: String, options: InnerTubeRequestOptions) async throws -> CommentsPage {
        let response = try await client.call("next", client: .web, body: ["continuation": token], options: options)
        return CommentsParser.parse(response)
    }

    // MARK: Live chat

    func liveChatPoll(token: String, options: InnerTubeRequestOptions) async throws -> ChatBatch? {
        let response = try await client.call("live_chat/get_live_chat", client: .web, body: ["continuation": token], options: options)
        return LiveChatParser.parse(response)
    }

    // MARK: Channels

    func resolveChannelId(from url: String, options: InnerTubeRequestOptions) async throws -> String? {
        if url.contains("/channel/") {
            let part = url.components(separatedBy: "/channel/").last ?? ""
            let id = part.split(separator: "/").first.map(String.init) ?? ""
            let clean = id.split(separator: "?").first.map(String.init) ?? id
            if J.isChannelID(clean) { return clean }
        }
        let response = try await client.call("navigation/resolve_url", client: .web, body: ["url": url], options: options)
        if let id = J.s(J.find(response, "browseEndpoint"), "/browseId"), id.hasPrefix("UC") { return id }
        if let id = J.s(response, "/endpoint/browseEndpoint/browseId"), id.hasPrefix("UC") { return id }
        return nil
    }

    func channel(channelId: String, options: InnerTubeRequestOptions) async throws -> (details: ChannelDetails, page: ItemPage) {
        let response = try await client.call("browse", client: .web, body: ["browseId": channelId], options: options)
        let details = Self.parseChannelHeader(response, fallbackId: channelId)
        let tabRenderers = Self.channelTabs(response)
        let selected = tabRenderers.first(where: { J.bool($0["selected"]) == true })
            ?? tabRenderers.first(where: { J.dict($0["content"]) != nil })
        var page = ItemPage()
        if let content = selected?["content"] {
            page = ItemCollector.collect(content)
        }
        return (details, page)
    }

    func channelTab(channelId: String, params: String?, options: InnerTubeRequestOptions) async throws -> ItemPage {
        var body: [String: Any] = ["browseId": channelId]
        if let params = params, !params.isEmpty { body["params"] = params }
        let response = try await client.call("browse", client: .web, body: body, options: options)
        // A single-tab response still wraps its content in tabs; collect from the tab content only.
        let tabs = Self.channelTabs(response)
        if let content = tabs.compactMap({ $0["content"] }).first {
            return ItemCollector.collect(content)
        }
        return ItemCollector.collect(response)
    }

    func channelContinuation(_ token: String, options: InnerTubeRequestOptions) async throws -> ItemPage {
        let response = try await client.call("browse", client: .web, body: ["continuation": token], options: options)
        return ItemCollector.collect(response)
    }

    private static func channelTabs(_ response: [String: Any]) -> [[String: Any]] {
        let roots = [
            J.at(response, "/contents/twoColumnBrowseResultsRenderer/tabs"),
            J.at(response, "/contents/singleColumnBrowseResultsRenderer/tabs"),
            J.at(response, "/contents/tabbedHeaderViewModel/tabs"),
        ]
        var tabs: [[String: Any]] = []
        for root in roots {
            for raw in J.arr(root) {
                if let tab = J.dict(raw)?["tabRenderer"] as? [String: Any] {
                    tabs.append(tab)
                } else if let expandable = J.dict(raw)?["expandableTabRenderer"] as? [String: Any] {
                    tabs.append(expandable)
                }
            }
            if !tabs.isEmpty { break }
        }
        if tabs.isEmpty {
            let all = J.findAll(J.at(response, "/contents"), "tabRenderer").compactMap { $0 as? [String: Any] }
            tabs = all.filter { $0["endpoint"] != nil || $0["content"] != nil }
        }
        return tabs
    }

    private static func parseChannelHeader(_ response: [String: Any], fallbackId: String) -> ChannelDetails {
        let metadata = J.dict(response["metadata"])?["channelMetadataRenderer"] as? [String: Any] ?? [:]
        let pageHeader = J.dict(response["header"])?["pageHeaderViewModel"] as? [String: Any]
        let title = J.optText(metadata["title"])
            ?? J.optText(J.at(pageHeader, "/title/dynamicTextViewModel/text"))
            ?? J.optText(J.find(response["header"], "dynamicTextViewModel"))
            ?? ""
        let description = J.optText(metadata["description"])
            ?? J.optText(J.at(pageHeader, "/description/descriptionPreviewViewModel/description/content"))
            ?? ""

        var avatar = J.bestThumb(metadata["avatar"])
        if avatar == nil, let header = response["header"] {
            if let avatarVM = J.findAll(header, "avatarViewModel").first as? [String: Any] {
                avatar = J.bestThumb(avatarVM["image"])
            }
            if avatar == nil {
                avatar = J.bestThumb(J.find(header, "avatar"))
            }
        }
        var banner: String?
        if let header = response["header"] {
            banner = J.s(J.find(header, "bannerImageViewModel"), "/image/sources/0/url")
        }

        var handle: String?
        var subscribers = -1
        var videoCount = -1
        let rows = J.arr(J.at(pageHeader, "/metadata/contentMetadataViewModel/metadataRows"))
        var metadataTexts: [String] = []
        for row in rows {
            for part in J.arr((row as? [String: Any])?["metadataParts"]) {
                let text = (J.s(part, "/text/content") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { metadataTexts.append(text) }
            }
        }
        if metadataTexts.isEmpty, let metadataRoot = J.dict(response["metadata"])?["channelMetadataRenderer"] as? [String: Any] {
            // Very old layouts only carry the vanity URL.
            if let vanity = J.str(metadataRoot["vanityChannelUrl"]), let range = vanity.range(of: "@") {
                handle = String(vanity[range.lowerBound...])
            }
        }
        for text in metadataTexts {
            if text.hasPrefix("@"), handle == nil {
                handle = String(text.prefix { !$0.isWhitespace })
            }
        }
        for text in metadataTexts where text != handle {
            let lower = text.lowercased()
            if lower.contains("video") || lower.contains("vidéo") || lower.contains("видео") || lower.contains("動画") || lower.contains("동영상") || lower.contains("vid") {
                if videoCount < 0 { videoCount = Parsing.count(text) }
            }
        }
        for text in metadataTexts where text != handle && text != metadataTexts.first(where: { $0.lowercased().contains("video") }) {
            if !text.hasPrefix("@"), Parsing.relativeAge(text) == nil, let count = Optional(Parsing.count(text)), count >= 0 {
                if subscribers < 0 && !text.lowercased().contains("video") {
                    subscribers = count
                    break
                }
            }
        }
        // Some locales label neither row predictably: the first follower count wins.
        if subscribers < 0 {
            for text in metadataTexts where !text.hasPrefix("@") {
                let count = Parsing.count(text)
                if count >= 0 && !text.lowercased().contains("video") {
                    subscribers = count
                    break
                }
            }
        }
        if videoCount < 0, metadataTexts.count >= 3, let last = metadataTexts.last, !last.hasPrefix("@") {
            let count = Parsing.count(last)
            if count >= 0 { videoCount = count }
        }

        let verified = J.bool(J.find(pageHeader, "isVerified")) ?? (J.findAll(response["header"], "BADGE_STYLE_TYPE_VERIFIED").count > 0)

        var tabs: [ChannelTab] = []
        for tab in channelTabs(response) {
            let tabTitle = J.optText(tab["title"]) ?? J.optText(J.at(tab, "/title/content")) ?? ""
            let params = J.s(tab, "/endpoint/browseEndpoint/params")
            if tabTitle.isEmpty { continue }
            let tabID = tabTitle + (params ?? "")
            if tabs.contains(where: { $0.id == tabID }) { continue }
            tabs.append(ChannelTab(title: tabTitle, params: params))
        }

        return ChannelDetails(
            id: J.optText(metadata["externalId"]) ?? fallbackId,
            name: title,
            avatar: avatar,
            banner: banner,
            subscribers: subscribers,
            videoCount: videoCount,
            description: description,
            verified: verified,
            handle: handle,
            tabs: tabs
        )
    }

    // MARK: Playlists

    func playlist(playlistId: String, options: InnerTubeRequestOptions) async throws -> PlaylistDetails {
        let browseId = playlistId.hasPrefix("VL") ? playlistId : "VL" + playlistId
        let response = try await client.call("browse", client: .web, body: ["browseId": browseId], options: options)
        var details = Self.parsePlaylistHeader(response, fallbackId: playlistId)
        let page = ItemCollector.collect(response)
        details.items = page.items.compactMap { item -> VideoItem? in
            guard case .video(let video) = item else { return nil }
            return video
        }
        details.continuation = page.continuation
        if details.thumbnail == nil { details.thumbnail = details.items.first?.thumbnail }
        return details
    }

    func playlistContinuation(_ token: String, options: InnerTubeRequestOptions) async throws -> ItemPage {
        let response = try await client.call("browse", client: .web, body: ["continuation": token], options: options)
        let page = ItemCollector.collect(response)
        return ItemPage(items: page.items.filter { if case .video = $0 { return true } else { return false } }, continuation: page.continuation)
    }

    private static func parsePlaylistHeader(_ response: [String: Any], fallbackId: String) -> PlaylistDetails {
        let metadataTitle = J.optText(J.at(response, "/metadata/playlistMetadataRenderer/title"))
        let header = J.find(response, "playlistHeaderRenderer") as? [String: Any]
        let pageHeader = J.dict(response["header"])?["pageHeaderViewModel"] as? [String: Any]
        let title = metadataTitle
            ?? J.optText(J.at(pageHeader, "/title/dynamicTextViewModel/text"))
            ?? J.optText(header?["title"])
            ?? "Playlist"

        var uploader = ""
        var uploaderId: String?
        if let owner = J.at(header, "/owner/playlistOwnerRenderer") as? [String: Any] {
            uploader = J.text(owner["title"])
            uploaderId = J.s(owner, "/navigationEndpoint/browseEndpoint/browseId")
        }
        if uploader.isEmpty, let rows = J.at(pageHeader, "/metadata/contentMetadataViewModel/metadataRows") {
            outer: for row in J.arr(rows) {
                for part in J.arr((row as? [String: Any])?["metadataParts"]) {
                    if let id = J.s(J.find(part, "browseEndpoint"), "/browseId"), id.hasPrefix("UC") {
                        uploader = J.s(part, "/text/content") ?? ""
                        uploaderId = id
                        break outer
                    }
                }
            }
        }

        var description = ""
        if let attributed = header?["description"] as? [String: Any] {
            description = J.text(attributed)
        }
        if description.isEmpty {
            description = J.text(J.at(header, "/description/attributedDescription")) 
            if description.isEmpty {
                description = J.s(J.at(header, "/description"), "/content") ?? ""
            }
        }
        if description.isEmpty {
            description = J.s(pageHeader, "/description/descriptionPreviewViewModel/description/content") ?? ""
        }

        var thumbnail = J.bestThumb(J.at(header, "/thumbnailRenderer/playlistVideoThumbnailRenderer/thumbnail"))
            ?? J.bestThumb(header?["thumbnail"])
        if thumbnail == nil, let pageHeader = pageHeader {
            thumbnail = J.bestThumb(J.find(pageHeader, "thumbnail"))
        }

        var count = -1
        for stat in J.arr(header?["stats"]) {
            let text = J.text(J.at(stat, "/runs") ?? stat)
            let value = Parsing.count(text)
            if value >= 0 { count = value; break }
        }
        if count < 0, let rows = J.at(pageHeader, "/metadata/contentMetadataViewModel/metadataRows") {
            for row in J.arr(rows) {
                for part in J.arr((row as? [String: Any])?["metadataParts"]) {
                    let text = J.s(part, "/text/content") ?? ""
                    if text.contains("video") || text.contains("vidéo") || text.contains("видео") {
                        let value = Parsing.count(text)
                        if value >= 0 { count = value }
                    }
                }
            }
        }

        return PlaylistDetails(
            id: fallbackId,
            name: title,
            uploader: uploader,
            uploaderId: uploaderId,
            thumbnail: thumbnail,
            count: count,
            description: description,
            items: [],
            continuation: nil
        )
    }
}
