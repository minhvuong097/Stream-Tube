import Foundation

enum ResolvedLink: Hashable, Sendable {
    case video(id: String, startSeconds: Int)
    case channel(id: String)
    case channelURL(String)
    case playlist(id: String)
}

/// Turns pasted text, shared links and `streamtube://` deep links into routes.
enum LinkParser {
    static func parse(_ input: String) -> ResolvedLink? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.lowercased().hasPrefix("streamtube://") {
            guard let components = URLComponents(string: trimmed) else { return nil }
            let host = (components.host ?? "").lowercased()
            if host == "open", let target = components.queryItems?.first(where: { $0.name == "url" })?.value {
                return parse(target)
            }
            if let target = components.queryItems?.first(where: { $0.name == "url" })?.value {
                return parse(target)
            }
            let id = components.queryItems?.first(where: { $0.name == "v" })?.value
                ?? components.queryItems?.first(where: { $0.name == "id" })?.value
            if host == "watch", let id = id, J.isVideoID(id) { return .video(id: id, startSeconds: 0) }
            if let id = id, let parsed = parse(id) { return parsed }
            return nil
        }

        // A bare video id, channel id or playlist id.
        if J.isVideoID(trimmed) { return .video(id: trimmed, startSeconds: 0) }
        if J.isChannelID(trimmed) { return .channel(id: trimmed) }
        if trimmed.hasPrefix("PL") || trimmed.hasPrefix("RD") || trimmed.hasPrefix("UU") || trimmed.hasPrefix("OLAK") {
            return .playlist(id: trimmed)
        }
        if trimmed.hasPrefix("@") {
            return .channelURL("https://www.youtube.com/" + trimmed)
        }

        let candidate: String
        if let detected = firstLink(in: trimmed) {
            candidate = detected
        } else if trimmed.lowercased().contains("youtube.com") || trimmed.lowercased().contains("youtu.be") {
            candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        } else {
            return nil
        }

        guard let components = URLComponents(string: candidate) else { return nil }
        let host = (components.host ?? "").lowercased()
            .replacingOccurrences(of: "www.", with: "")
            .replacingOccurrences(of: "m.", with: "")
            .replacingOccurrences(of: "music.", with: "")
        let pathParts = components.path.split(separator: "/").map(String.init)
        let query = Dictionary(components.queryItems?.compactMap { item -> (String, String)? in
            guard let value = item.value else { return nil }
            return (item.name, value)
        } ?? [], uniquingKeysWith: { _, latest in latest })

        if host == "youtu.be" {
            if let id = pathParts.first, J.isVideoID(id) {
                return .video(id: id, startSeconds: startSeconds(query["t"] ?? query["time_continue"]))
            }
            return nil
        }

        guard host == "youtube.com" || host == "youtube-nocookie.com" || host.hasSuffix(".youtube.com") else {
            return nil
        }

        if pathParts.first == "watch" {
            if let id = query["v"], J.isVideoID(id) {
                return .video(id: id, startSeconds: startSeconds(query["t"] ?? query["time_continue"]))
            }
            if let list = query["list"], !list.isEmpty { return .playlist(id: list) }
        }
        if pathParts.first == "playlist", let list = query["list"], !list.isEmpty {
            return .playlist(id: list)
        }
        if pathParts.count >= 2 {
            switch pathParts[0] {
            case "shorts", "live", "embed", "v":
                if J.isVideoID(pathParts[1]) {
                    return .video(id: pathParts[1], startSeconds: startSeconds(query["t"] ?? query["time_continue"]))
                }
            case "channel":
                if J.isChannelID(pathParts[1]) { return .channel(id: pathParts[1]) }
            case "c", "user":
                return .channelURL("https://www.youtube.com/" + pathParts.joined(separator: "/"))
            default:
                break
            }
        }
        if let first = pathParts.first, first.hasPrefix("@") {
            return .channelURL("https://www.youtube.com/" + first)
        }
        if let list = query["list"], !list.isEmpty, pathParts.isEmpty {
            return .playlist(id: list)
        }
        return nil
    }

    private static func firstLink(in text: String) -> String? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = detector.firstMatch(in: text, options: [], range: range),
              let url = match.url else { return nil }
        return url.absoluteString
    }

    /// "1h2m3s", "2m30s", "90s" or plain seconds.
    static func startSeconds(_ raw: String?) -> Int {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return 0 }
        if let plain = Int(raw) { return max(0, plain) }
        var total = 0
        var number = ""
        for character in raw.lowercased() {
            if character.isNumber {
                number.append(character)
            } else {
                guard let value = Int(number) else { number = ""; continue }
                switch character {
                case "h": total += value * 3600
                case "m": total += value * 60
                case "s": total += value
                default: break
                }
                number = ""
            }
        }
        if let leftover = Int(number) { total += leftover }
        return max(0, total)
    }
}
