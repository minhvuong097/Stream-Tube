import Foundation

/// What a watch page's `next` response tells us. The player response supplies
/// playback URLs; this supplies everything around the video.
struct WatchNextInfo: Sendable {
    var title: String = ""
    var viewsText: String = ""
    var viewCount: Int = -1
    var resolvedViewCount: Int = -1
    var dateText: String = ""
    var uploadedAt: Date?
    var isLive: Bool = false
    var likesText: String?
    var likeCount: Int = -1
    var channelName: String = ""
    var channelId: String = ""
    var channelAvatar: String?
    var channelSubscribersText: String?
    var channelSubscribers: Int = -1
    var description: String = ""
    var related: [ContentItem] = []
    var relatedContinuation: String?
    var commentsContinuation: String?
    var commentsSortTop: String?
    var commentsSortNew: String?
    var commentCountText: String?
    var chapters: [Chapter] = []
    var heatmap: [HeatmapPoint] = []
    var liveChatTop: String?
    var liveChatAll: String?
    var liveChatSendParams: String?
    var chatChannelId: String?
    var playlistId: String?
    var playlistTitle: String?
    var playlistItems: [VideoItem] = []
}

enum WatchNextParser {
    static func parse(_ response: [String: Any]) -> WatchNextInfo {
        var info = WatchNextInfo()
        let results = J.at(response, "/contents/twoColumnWatchNextResults")

        if let primary = J.find(results, "videoPrimaryInfoRenderer") as? [String: Any] {
            info.title = J.optText(primary["title"]) ?? ""
            info.viewsText = J.text(J.at(primary, "/viewCount/videoViewCountRenderer/viewCount"))
            info.resolvedViewCount = Parsing.count(info.viewsText)
            info.dateText = J.optText(primary["dateText"]) ?? ""
            info.isLive = J.b(primary, "/viewCount/videoViewCountRenderer/isLive") ?? false
            if let like = J.find(primary, "likeButtonViewModel") {
                if let title = J.s(J.find(like, "defaultButtonViewModel"), "/buttonViewModel/title") {
                    info.likesText = title
                    info.likeCount = Parsing.count(title)
                }
            }
        }

        if let secondary = J.find(results, "videoSecondaryInfoRenderer") as? [String: Any] {
            if let owner = J.at(secondary, "/owner/videoOwnerRenderer") as? [String: Any] {
                info.channelName = J.optText(owner["title"]) ?? ""
                info.channelId = J.s(owner, "/navigationEndpoint/browseEndpoint/browseId")
                    ?? J.s(owner, "/title/runs/0/navigationEndpoint/browseEndpoint/browseId")
                    ?? ""
                info.channelAvatar = J.bestThumb(owner["thumbnail"])
                info.channelSubscribersText = J.optText(owner["subscriberCountText"])
                if info.channelName.isEmpty {
                    info.channelName = J.s(owner, "/attributedTitle/content") ?? ""
                }
                if info.channelId.isEmpty || info.channelAvatar == nil {
                    if let first = J.findAll(owner, "listItemViewModel").first {
                        if info.channelId.isEmpty {
                            info.channelId = J.s(J.find(first, "browseEndpoint"), "/browseId") ?? ""
                        }
                        if info.channelSubscribersText == nil {
                            let subtitle = J.s(first, "/subtitle/content") ?? ""
                            info.channelSubscribersText = subtitle
                                .components(separatedBy: "\u{2022}")
                                .dropFirst()
                                .first?
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                        if info.channelAvatar == nil {
                            info.channelAvatar = J.smallThumb(J.at(first, "/leadingAccessory/avatarViewModel/image"))
                        }
                    }
                    if info.channelAvatar == nil {
                        info.channelAvatar = J.s(owner, "/avatarStack/avatarStackViewModel/avatars/0/avatarViewModel/image/sources/0/url")
                    }
                }
                info.channelSubscribers = Parsing.count(stripDirectional(info.channelSubscribersText))
            }
            if let attributed = secondary["attributedDescription"] as? [String: Any],
               let content = J.str(attributed["content"]) {
                info.description = content
            } else {
                info.description = J.optText(secondary["description"]) ?? ""
            }
        }

        // Related videos ("Up next").
        if let secondaryResults = J.at(results, "/secondaryResults") {
            let page = ItemCollector.collect(secondaryResults)
            info.related = page.items
            info.relatedContinuation = page.continuation
        }

        // Comments entry point and sort tokens.
        for section in J.findAll(results, "itemSectionRenderer") {
            guard J.s(section, "/sectionIdentifier") == "comment-item-section" else { continue }
            info.commentsContinuation = ItemCollector.continuationToken(J.at(section, "/contents/0/continuationItemRenderer"))
            break
        }
        let panels = response["engagementPanels"]
        for menu in J.findAll(panels, "sortFilterSubMenuRenderer") {
            let items = J.arr((menu as? [String: Any])?["subMenuItems"])
            let token: (Int) -> String? = { index in
                guard items.indices.contains(index) else { return nil }
                return J.s(items[index], "/serviceEndpoint/continuationCommand/token")
            }
            info.commentsSortTop = token(0)
            info.commentsSortNew = token(1)
            break
        }
        if let header = J.find(results, "commentsEntryPointHeaderRenderer") {
            info.commentCountText = J.optText(J.at(header, "/commentCount"))
        }

        // Live chat tokens.
        if let chat = J.find(response, "liveChatRenderer") as? [String: Any], J.bool(chat["isReplay"]) != true {
            if let first = J.s(chat, "/continuations/0/reloadContinuationData/continuation"), !first.isEmpty {
                info.liveChatTop = first
                info.liveChatAll = first.replacingOccurrences(of: "ggEMCAQY", with: "ggEMCAEY", options: [], range: first.range(of: "ggEMCAQY"))
                info.chatChannelId = J.s(J.find(response, "videoOwnerRenderer"), "/navigationEndpoint/browseEndpoint/browseId")
                info.liveChatSendParams = J.s(J.find(chat, "sendLiveChatMessageEndpoint"), "/params")
            }
        }

        info.chapters = parseChapters(response, description: info.description)
        info.heatmap = parseHeatmap(response)

        // Playlist panel (when watching from a playlist or mix).
        if let playlist = J.at(results, "/playlist/playlist") as? [String: Any] {
            info.playlistId = J.str(playlist["playlistId"]) ?? J.s(playlist, "/playlistId")
            info.playlistTitle = J.optText(playlist["title"])
            let panelPage = ItemCollector.collect(playlist["contents"])
            info.playlistItems = panelPage.items.compactMap(\.video)
            if let id = info.playlistId, id.isEmpty { info.playlistId = nil }
        }

        info.uploadedAt = parseDateText(info.dateText)
        return info
    }

    private static func stripDirectional(_ text: String?) -> String? {
        guard let text = text else { return nil }
        let scalars = text.unicodeScalars.filter { scalar in
            !(0x2066...0x2069).contains(scalar.value) && scalar.value != 0x200E && scalar.value != 0x200F && scalar.value != 0x202A && scalar.value != 0x202B && scalar.value != 0x202C
        }
        return String(String.UnicodeScalarView(scalars))
    }

    private static func parseDateText(_ text: String) -> Date? {
        guard !text.isEmpty else { return nil }
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            if let match = detector.firstMatch(in: text, options: [], range: range), let date = match.date {
                return date
            }
        }
        return Parsing.relativeDate(text)
    }

    // MARK: Chapters

    private static func parseChapters(_ response: [String: Any], description: String) -> [Chapter] {
        var chapters: [Chapter] = []
        for chapter in J.findAll(response, "chapterRenderer") {
            let start = (J.d(chapter, "/timeRangeStartMillis") ?? 0) / 1000
            let title = J.optText((chapter as? [String: Any])?["title"]) ?? ""
            if title.isEmpty && start <= 0 { continue }
            chapters.append(Chapter(title: title, startTime: start, thumbnail: J.bestThumb((chapter as? [String: Any])?["thumbnail"])))
        }
        if chapters.isEmpty {
            for marker in J.findAll(response, "macroMarkersListItemRenderer") {
                guard let time = J.optText((marker as? [String: Any])?["timeDescription"]),
                      let seconds = Parsing.duration(time) else { continue }
                chapters.append(Chapter(
                    title: J.optText((marker as? [String: Any])?["title"]) ?? "",
                    startTime: Double(seconds),
                    thumbnail: J.bestThumb((marker as? [String: Any])?["thumbnail"])
                ))
            }
            chapters.sort { $0.startTime < $1.startTime }
            var seen = Set<Int>()
            chapters = chapters.filter { seen.insert(Int($0.startTime)).inserted }
        }
        if chapters.isEmpty {
            chapters = chaptersFromDescription(description)
        }
        return chapters
    }

    /// Builds chapters from a description that starts lines with `0:00 Title`.
    static func chaptersFromDescription(_ description: String) -> [Chapter] {
        let pattern = #"(?m)^\s*((?:\d{1,2}:)?\d{1,2}:\d{2})\s+[-–—:]\s*(.{1,120})$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = description as NSString
        let matches = regex.matches(in: description, range: NSRange(location: 0, length: ns.length))
        var chapters: [Chapter] = []
        for match in matches {
            guard match.numberOfRanges >= 3 else { continue }
            let timeText = ns.substring(with: match.range(at: 1))
            let title = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let seconds = Parsing.duration(timeText) else { continue }
            guard !title.isEmpty, !title.lowercased().hasPrefix("http") else { continue }
            chapters.append(Chapter(title: title, startTime: Double(seconds), thumbnail: nil))
        }
        chapters.sort { $0.startTime < $1.startTime }
        var seen = Set<Int>()
        chapters = chapters.filter { seen.insert(Int($0.startTime)).inserted }
        return chapters.count >= 2 ? chapters : []
    }

    // MARK: Most replayed

    private static func parseHeatmap(_ response: [String: Any]) -> [HeatmapPoint] {
        guard let list = J.findAll(response, "macroMarkersListEntity").first(where: {
            J.s($0, "/markersList/markerType") == "MARKER_TYPE_HEATMAP"
        }) else { return [] }
        var points: [HeatmapPoint] = []
        for marker in J.arr(J.at(list, "/markersList/markers")) {
            let start = (J.d(marker, "/startMillis") ?? 0) / 1000
            let duration = (J.d(marker, "/durationMillis") ?? 0) / 1000
            let intensity = J.d(marker, "/intensityScoreNormalized") ?? 0
            if duration > 0 { points.append(HeatmapPoint(start: start, duration: duration, intensity: intensity)) }
        }
        return points
    }
}
