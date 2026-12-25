import Foundation

/// Walks any InnerTube response and collects recognizable videos, channels and
/// playlists plus the last continuation token. This is the Swift port of the
/// collector shared by the Android and desktop clients.
enum ItemCollector {
    private static let skipKeys: Set<String> = [
        "frameworkUpdates", "topbar", "header", "engagementPanels", "playerOverlays",
        "menu", "endScreen", "responseContext", "microformat",
        "playerConfig", "storyboards", "captions", "logs",
    ]

    static func collect(_ value: Any?) -> ItemPage {
        var page = ItemPage()
        walk(value, &page)
        var seen = Set<String>()
        page.items = page.items.filter { seen.insert($0.id).inserted }
        return page
    }

    private static func walk(_ value: Any?, _ page: inout ItemPage) {
        guard let value = value, !(value is NSNull) else { return }
        if let dictionary = value as? [String: Any] {
            for (key, child) in dictionary {
                if J.adRenderers.contains(key) { continue }
                switch key {
                case "videoRenderer", "compactVideoRenderer", "gridVideoRenderer", "playlistVideoRenderer",
                     "playlistPanelVideoRenderer", "videoWithContextRenderer":
                    if let item = videoRenderer(child) { page.items.append(.video(item)) }
                case "reelItemRenderer":
                    if let item = reelItem(child) { page.items.append(.video(item)) }
                case "shortsLockupViewModel":
                    if let item = shortsLockup(child) { page.items.append(.video(item)) }
                case "tileRenderer":
                    if let item = tile(child) { page.items.append(.video(item)) }
                case "lockupViewModel":
                    if let item = lockup(child) { page.items.append(item) }
                case "channelRenderer", "gridChannelRenderer":
                    if let item = channelRenderer(child) { page.items.append(.channel(item)) }
                case "playlistRenderer", "gridPlaylistRenderer", "radioRenderer",
                     "compactPlaylistRenderer", "gridShowRenderer":
                    if let item = playlistRenderer(child) { page.items.append(.playlist(item)) }
                case "nextContinuationData":
                    if let token = J.str((child as? [String: Any])?["continuation"]), !token.isEmpty { page.continuation = token }
                case "continuationItemRenderer":
                    if let token = continuationToken(child), !token.isEmpty { page.continuation = token }
                case "continuationItemViewModel":
                    if let token = J.findAll(child, "continuationCommand").compactMap({ J.str((($0 as? [String: Any])?["token"])) }).first {
                        page.continuation = token
                    }
                default:
                    if skipKeys.contains(key) { continue }
                    walk(child, &page)
                }
            }
        } else if let array = value as? [Any] {
            for child in array { walk(child, &page) }
        }
    }

    static func continuationToken(_ value: Any?) -> String? {
        if let token = J.s(value, "/continuationEndpoint/continuationCommand/token"), !token.isEmpty { return token }
        if let token = J.s(value, "/button/buttonRenderer/command/continuationCommand/token"), !token.isEmpty { return token }
        if let command = J.find(value, "continuationCommand") as? [String: Any],
           let token = J.str(command["token"]), !token.isEmpty { return token }
        return nil
    }

    private static func containsJSON(_ value: Any?, _ needle: String) -> Bool {
        guard let value = value, JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value),
              let text = String(data: data, encoding: .utf8) else { return false }
        return text.contains(needle)
    }

    // MARK: Video renderers

    static func videoRenderer(_ value: Any?) -> VideoItem? {
        guard let renderer = value as? [String: Any], !J.isAd(renderer) else { return nil }
        guard let id = J.str(renderer["videoId"]), !id.isEmpty else { return nil }
        let title = J.optText(renderer["title"]) ?? J.optText(renderer["headline"]) ?? ""
        let owner = renderer["ownerText"] ?? renderer["longBylineText"] ?? renderer["shortBylineText"]
        let thumbLink = J.at(renderer, "/channelThumbnailSupportedRenderers/channelThumbnailWithLinkRenderer")
        let channelEndpoint = J.at(owner, "/runs/0/navigationEndpoint")
            ?? J.at(thumbLink, "/navigationEndpoint")
            ?? J.find(owner, "navigationEndpoint")
        var channelId = J.s(channelEndpoint, "/browseEndpoint/browseId")
        if channelId == nil {
            let fallback = J.s(J.find(renderer, "browseEndpoint"), "/browseId")
            channelId = fallback?.hasPrefix("UC") == true ? fallback : nil
        }
        var durationText = J.optText(renderer["lengthText"])
        if durationText == nil {
            let overlays = J.findAll(renderer, "thumbnailOverlayTimeStatusRenderer")
            durationText = overlays.compactMap { J.optText(($0 as? [String: Any])?["text"]) }.first
        }
        let badges = renderer["badges"]
        let badgesJSON = containsJSON(badges, "LIVE_NOW") || containsJSON(badges, "\"LIVE\"") || containsJSON(badges, "\"style\":\"LIVE\"")
        let live = badgesJSON || durationText?.lowercased() == "live"
        if live { durationText = nil }
        let published = J.optText(renderer["publishedTimeText"])
        let views = J.optText(renderer["shortViewCountText"]) ?? J.optText(renderer["viewCountText"])
        let avatar = J.at(renderer, "/channelThumbnailSupportedRenderers/channelThumbnailWithLinkRenderer/thumbnail") ?? renderer["channelThumbnail"]
        let isShort = J.at(renderer, "/navigationEndpoint/reelWatchEndpoint") != nil
        return VideoItem(
            id: id,
            title: J.oneLine(title),
            channelName: J.oneLine(J.text(owner)),
            channelId: channelId ?? "",
            channelAvatar: J.smallThumb(avatar),
            thumbnail: J.bestThumb(renderer["thumbnail"]) ?? VideoItem.thumbnail(for: id),
            durationSec: Parsing.duration(durationText) ?? 0,
            viewCount: Parsing.count(views),
            uploadedText: published,
            uploadedAt: Parsing.relativeDate(published),
            isLive: live,
            isUpcoming: renderer["upcomingEventData"] != nil,
            isShort: isShort,
            verified: containsJSON(badges, "VERIFIED")
        )
    }

    private static func reelItem(_ value: Any?) -> VideoItem? {
        guard let renderer = value as? [String: Any], let id = J.str(renderer["videoId"]), !id.isEmpty else { return nil }
        return VideoItem(
            id: id,
            title: J.text(renderer["headline"]),
            thumbnail: "https://i.ytimg.com/vi/\(id)/oar2.jpg",
            viewCount: Parsing.count(J.optText(renderer["viewCountText"])),
            isShort: true
        )
    }

    static func shortsLockup(_ value: Any?) -> VideoItem? {
        guard let renderer = value as? [String: Any] else { return nil }
        let id: String?
        if let found = J.s(renderer, "/onTap/innertubeCommand/reelWatchEndpoint/videoId") {
            id = found
        } else if let entity = J.str(renderer["entityId"]) {
            id = entity.replacingOccurrences(of: "shorts-shelf-item-", with: "")
        } else {
            id = nil
        }
        guard let id = id, !id.isEmpty else { return nil }
        return VideoItem(
            id: id,
            title: J.s(renderer, "/overlayMetadata/primaryText/content") ?? "",
            thumbnail: J.bestThumb(renderer["thumbnail"]) ?? "https://i.ytimg.com/vi/\(id)/oar2.jpg",
            viewCount: Parsing.count(J.s(renderer, "/overlayMetadata/secondaryText/content")),
            isShort: true
        )
    }

    /// TV client tiles.
    private static func tile(_ value: Any?) -> VideoItem? {
        guard let renderer = value as? [String: Any], !J.isAd(renderer) else { return nil }
        let contentType = J.str(renderer["contentType"]) ?? ""
        if !contentType.isEmpty && contentType != "TILE_CONTENT_TYPE_VIDEO" { return nil }
        guard let id = J.str(renderer["contentId"]) ?? J.s(renderer, "/onSelectCommand/watchEndpoint/videoId") else { return nil }
        guard let meta = J.at(renderer, "/metadata/tileMetadataRenderer") as? [String: Any] else { return nil }
        let images = J.at(renderer, "/header/tileHeaderRenderer/thumbnail")
        let overlays = J.findAll(renderer, "thumbnailOverlayTimeStatusRenderer")
        let badge = overlays.compactMap { J.optText(($0 as? [String: Any])?["text"]) }.first
        let live = overlays.contains { ($0 as? [String: Any]).flatMap { J.str($0["style"]) } == "LIVE" }

        var parts: [String] = []
        var channelId: String?
        for line in J.arr(meta["lines"]) {
            for item in J.arr(J.at(line, "/lineRenderer/items")) {
                let row = (item as? [String: Any])?["lineItemRenderer"] ?? item
                if channelId == nil {
                    let found = J.s(J.find(row, "browseEndpoint"), "/browseId")
                    if let found = found, found.hasPrefix("UC") { channelId = found }
                }
                let raw = J.text((row as? [String: Any])?["text"])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "•"))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !raw.isEmpty { parts.append(raw) }
            }
        }
        if channelId == nil {
            channelId = J.findAll(renderer, "browseEndpoint")
                .compactMap { J.str((($0 as? [String: Any])?["browseId"])) }
                .first { $0.hasPrefix("UC") }
        }
        let published = parts.first { $0.lowercased().contains("ago") || $0.lowercased().contains("streamed") }
        let views = parts.first { $0.lowercased().contains("view") || $0.lowercased().contains("watching") }
            ?? parts.dropFirst().first { $0.first?.isNumber == true && $0 != published }
        let channel = parts.first { $0 != views && $0 != published } ?? ""
        return VideoItem(
            id: id,
            title: J.oneLine(J.text(meta["title"])),
            channelName: J.oneLine(channel),
            channelId: channelId ?? "",
            thumbnail: J.bestThumb(images) ?? VideoItem.thumbnail(for: id),
            durationSec: Parsing.duration(badge) ?? 0,
            viewCount: Parsing.count(views),
            uploadedText: published,
            uploadedAt: Parsing.relativeDate(published),
            isLive: live
        )
    }

    /// New-style lockupViewModel used by Home, search and channel tabs on web.
    static func lockup(_ value: Any?) -> ContentItem? {
        guard let lockup = value as? [String: Any], !J.isAd(lockup) else { return nil }
        guard let id = J.str(lockup["contentId"]), !id.isEmpty else { return nil }
        let contentType = J.str(lockup["contentType"]) ?? ""
        guard let meta = J.at(lockup, "/metadata/lockupMetadataViewModel") as? [String: Any] else { return nil }
        let title = J.s(meta, "/title/content") ?? ""
        let thumbVM = J.at(lockup, "/contentImage/thumbnailViewModel")
            ?? J.at(lockup, "/contentImage/collectionThumbnailViewModel/primaryThumbnail/thumbnailViewModel")
        let thumbnail = J.bestThumb((thumbVM as? [String: Any])?["image"])
        let badges = J.findAll(thumbVM, "thumbnailBadgeViewModel").compactMap { J.str((($0 as? [String: Any])?["text"])) }

        var channelName: String?
        var channelId: String?
        var views: String?
        var published: String?
        var others: [String] = []
        for row in J.arr(J.at(meta, "/metadata/contentMetadataViewModel/metadataRows")) {
            for part in J.arr((row as? [String: Any])?["metadataParts"]) {
                let text = (J.s(part, "/text/content") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if text.isEmpty { continue }
                let browse = J.s(J.find(part, "browseEndpoint"), "/browseId")
                let lower = text.lowercased()
                if let browse = browse, browse.hasPrefix("UC") {
                    channelName = text
                    channelId = browse
                } else if lower.contains("view") || lower.contains("watching") || lower.contains("waiting") {
                    views = text
                } else if lower.contains("ago") || lower.contains("streamed") || lower.contains("premiere") || lower.contains("scheduled") {
                    published = text
                } else {
                    others.append(text)
                }
            }
        }
        if channelId == nil {
            channelId = J.s(meta, "/image/decoratedAvatarViewModel/rendererContext/commandContext/onTap/innertubeCommand/browseEndpoint/browseId")
        }
        if channelId == nil {
            channelId = J.findAll(lockup, "browseEndpoint")
                .compactMap { J.str((($0 as? [String: Any])?["browseId"])) }
                .first { $0.hasPrefix("UC") }
        }
        if channelName == nil { channelName = others.first }
        let avatar = J.smallThumb(J.at(meta, "/image/decoratedAvatarViewModel/avatar/avatarViewModel/image"))
            ?? J.findAll(meta["image"], "avatarViewModel").compactMap { J.smallThumb((($0 as? [String: Any])?["image"])) }.first

        switch contentType {
        case "LOCKUP_CONTENT_TYPE_VIDEO", "LOCKUP_CONTENT_TYPE_MUSIC", "LOCKUP_CONTENT_TYPE_SHORT":
            let live = badges.contains { $0.lowercased() == "live" }
            let duration = badges.first { Parsing.duration($0) != nil }
            let pub = published ?? others.first { Parsing.relativeAge($0) != nil }
            let viewText = views ?? others.first { $0 != pub && $0 != channelName && $0.first?.isNumber == true }
            return .video(VideoItem(
                id: id,
                title: J.oneLine(title),
                channelName: J.oneLine(channelName ?? ""),
                channelId: channelId ?? "",
                channelAvatar: avatar,
                thumbnail: thumbnail ?? VideoItem.thumbnail(for: id),
                durationSec: Parsing.duration(duration) ?? 0,
                viewCount: Parsing.count(viewText),
                uploadedText: pub,
                uploadedAt: Parsing.relativeDate(pub),
                isLive: live,
                isUpcoming: badges.contains { $0.lowercased() == "upcoming" },
                isShort: contentType == "LOCKUP_CONTENT_TYPE_SHORT",
                verified: false
            ))
        case "LOCKUP_CONTENT_TYPE_PLAYLIST", "LOCKUP_CONTENT_TYPE_PODCAST", "LOCKUP_CONTENT_TYPE_ALBUM",
             "LOCKUP_CONTENT_TYPE_COURSE", "LOCKUP_CONTENT_TYPE_SHOW":
            return .playlist(PlaylistItem(
                id: id,
                name: J.oneLine(title),
                thumbnail: thumbnail,
                uploader: channelName ?? "",
                count: Parsing.count(badges.first),
                isMix: id.hasPrefix("RD")
            ))
        case "LOCKUP_CONTENT_TYPE_CHANNEL":
            return .channel(ChannelItem(
                id: channelId ?? id,
                name: J.oneLine(title),
                avatar: thumbnail ?? avatar
            ))
        default:
            return nil
        }
    }

    static func channelRenderer(_ value: Any?) -> ChannelItem? {
        guard let renderer = value as? [String: Any], !J.isAd(renderer), let id = J.str(renderer["channelId"]) else { return nil }
        let a = J.optText(renderer["subscriberCountText"])
        let b = J.optText(renderer["videoCountText"])
        let handleFirst = a?.hasPrefix("@") == true
        return ChannelItem(
            id: id,
            name: J.oneLine(J.text(renderer["title"])),
            avatar: J.bestThumb(renderer["thumbnail"]),
            subscribers: Parsing.count(handleFirst ? b : a),
            videoCount: handleFirst ? -1 : Parsing.count(b),
            description: J.optText(renderer["descriptionSnippet"]),
            verified: containsJSON(renderer["ownerBadges"], "VERIFIED"),
            handle: handleFirst ? a : nil
        )
    }

    static func playlistRenderer(_ value: Any?) -> PlaylistItem? {
        guard let renderer = value as? [String: Any], !J.isAd(renderer) else { return nil }
        var id = J.str(renderer["playlistId"])
        if id == nil {
            id = J.s(renderer, "/navigationEndpoint/browseEndpoint/browseId")?.replacingOccurrences(of: "VL", with: "")
        }
        guard let id = id, !id.isEmpty else { return nil }
        let thumb = J.bestThumb(J.at(renderer, "/thumbnails/0")) ?? J.bestThumb(renderer["thumbnail"])
            ?? J.bestThumb(J.at(renderer, "/thumbnailRenderer/playlistVideoThumbnailRenderer/thumbnail"))
        let owner = renderer["longBylineText"] ?? renderer["shortBylineText"]
        let countText = J.optText(renderer["videoCountText"]) ?? J.optText(renderer["videoCountShortText"]) ?? J.str(renderer["videoCount"])
        return PlaylistItem(
            id: id,
            name: J.oneLine(J.text(renderer["title"])),
            thumbnail: thumb,
            uploader: J.text(owner),
            count: Parsing.count(countText),
            isMix: id.hasPrefix("RD")
        )
    }
}
