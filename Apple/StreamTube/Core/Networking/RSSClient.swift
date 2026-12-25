import Foundation

/// Reads a channel's uploads from its Atom feed. One light request per
/// channel, which makes building a local subscription feed cheap.
struct RSSClient: Sendable {
    let http: HTTPClient

    init(http: HTTPClient = .shared) {
        self.http = http
    }

    func channelUploads(channelId: String) async throws -> [VideoItem] {
        guard !channelId.isEmpty else { return [] }
        let url = "https://www.youtube.com/feeds/videos.xml?channel_id=\(channelId)"
        let data = try await http.getData(url, headers: ["Accept": "application/atom+xml, application/xml, text/xml"])
        let parser = RSSFeedParser()
        return parser.parse(data)
    }
}

final class RSSFeedParser: NSObject, XMLParserDelegate {
    private var entries: [VideoItem] = []
    private var inEntry = false
    private var inAuthor = false
    private var text = ""
    private var feedAuthor = ""
    private var feedChannelId = ""

    private var entryId = ""
    private var entryTitle = ""
    private var entryAuthor = ""
    private var entryPublished: Date?
    private var entryThumbnail: String?
    private var entryViews: Int = -1
    private var entryLink = ""

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoFormatterNoFraction: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    func parse(_ data: Data) -> [VideoItem] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return entries.sorted { ($0.uploadedAt ?? .distantPast) > ($1.uploadedAt ?? .distantPast) }
    }

    private func localName(_ name: String) -> String {
        if let colon = name.lastIndex(of: ":") {
            return String(name[name.index(after: colon)...])
        }
        return name
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = localName(elementName)
        text = ""
        switch name {
        case "entry":
            inEntry = true
            entryId = ""
            entryTitle = ""
            entryAuthor = ""
            entryPublished = nil
            entryThumbnail = nil
            entryViews = -1
            entryLink = ""
        case "author":
            inAuthor = true
        case "thumbnail":
            if inEntry, let url = attributeDict["url"] {
                entryThumbnail = url
            }
        case "statistics":
            if inEntry, let views = attributeDict["views"], let value = Int(views) {
                entryViews = value
            }
        case "link":
            if inEntry, attributeDict["rel"] == "alternate", let href = attributeDict["href"] {
                entryLink = href
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = localName(elementName)
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        defer { text = "" }

        switch name {
        case "author":
            inAuthor = false
        case "entry":
            inEntry = false
            finalizeEntry()
        case "videoId":
            if inEntry, !value.isEmpty { entryId = value }
        case "channelId":
            if !inEntry, !value.isEmpty { feedChannelId = value }
        case "id":
            if inEntry, entryId.isEmpty, value.hasPrefix("yt:video:") {
                entryId = String(value.dropFirst("yt:video:".count))
            }
        case "title":
            if inEntry { entryTitle = value }
        case "name":
            if inEntry && inAuthor && entryAuthor.isEmpty { entryAuthor = value }
            if !inEntry && feedAuthor.isEmpty { feedAuthor = value }
        case "published":
            if inEntry {
                entryPublished = Self.isoFormatter.date(from: value) ?? Self.isoFormatterNoFraction.date(from: value)
            }
        default:
            break
        }
    }

    private func finalizeEntry() {
        guard !entryId.isEmpty else { return }
        let channelName = entryAuthor.isEmpty ? feedAuthor : entryAuthor
        let date = entryPublished
        let isShort = entryLink.contains("/shorts/") || entryTitle.lowercased().contains("#shorts")
        entries.append(VideoItem(
            id: entryId,
            title: entryTitle,
            channelName: channelName,
            channelId: feedChannelId,
            thumbnail: entryThumbnail ?? VideoItem.thumbnail(for: entryId),
            viewCount: entryViews,
            uploadedText: date.map { Parsing.relativeText($0) },
            uploadedAt: date,
            isShort: isShort
        ))
    }
}
