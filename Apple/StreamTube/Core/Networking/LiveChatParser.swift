import Foundation

/// Reads live chat pages from `live_chat/get_live_chat`.
enum LiveChatParser {
    static func parse(_ response: [String: Any]) -> ChatBatch? {
        guard let continuation = J.dict(J.at(response, "/continuationContents/liveChatContinuation")) else {
            return nil
        }
        var messages: [ChatMessage] = []
        for action in J.arr(continuation["actions"]) {
            guard let item = J.at(action, "/addChatItemAction/item") as? [String: Any],
                  let message = message(item) else { continue }
            messages.append(message)
        }
        var next: String?
        var timeoutMs = 5000
        if let first = J.arr(continuation["continuations"]).first,
           let dict = J.dict(first),
           let inner = dict.values.compactMap({ J.dict($0) }).first {
            next = J.str(inner["continuation"])
            if let timeout = J.int(inner["timeoutMs"]) {
                timeoutMs = min(max(timeout, 1000), 15000)
            }
        }
        return ChatBatch(messages: messages, next: next, timeoutMs: timeoutMs)
    }

    private static func message(_ item: [String: Any]) -> ChatMessage? {
        let textRenderer = J.dict(item["liveChatTextMessageRenderer"])
        let paidRenderer = J.dict(item["liveChatPaidMessageRenderer"])
        guard let renderer = textRenderer ?? paidRenderer else { return nil }

        var role: ChatRole = .viewer
        var verified = false
        for rawBadge in J.arr(renderer["authorBadges"]) {
            let badge = J.dict(rawBadge)?["liveChatAuthorBadgeRenderer"] as? [String: Any] ?? (rawBadge as? [String: Any])
            guard let badge = badge else { continue }
            let iconType = J.s(badge, "/icon/iconType")
            switch iconType {
            case "OWNER": role = .owner
            case "MODERATOR": if role != .owner { role = .moderator }
            case "VERIFIED": verified = true
            case nil:
                if badge["customThumbnail"] != nil && role == .viewer { role = .member }
            default: break
            }
        }

        let text = messageText(renderer["message"])
        guard !text.isEmpty else { return nil }
        let id = J.str(renderer["id"]) ?? "\(renderer["timestampUsec"].flatMap { J.str($0) } ?? UUID().uuidString)"
        return ChatMessage(
            id: id,
            author: J.optText(renderer["authorName"]) ?? "",
            authorPhoto: J.smallThumb(renderer["authorPhoto"]),
            text: text,
            role: role,
            verified: verified,
            paid: paidRenderer.flatMap { J.optText($0["purchaseAmountText"]) }
        )
    }

    private static func messageText(_ value: Any?) -> String {
        guard let message = value as? [String: Any] else { return J.text(value) }
        let runs = J.arr(message["runs"])
        if runs.isEmpty { return J.optText(message) ?? "" }
        var out = ""
        for run in runs {
            guard let run = run as? [String: Any] else { continue }
            if let text = J.str(run["text"]) {
                out += text
                continue
            }
            if let emoji = run["emoji"] as? [String: Any] {
                if J.bool(emoji["isCustomEmoji"]) == true {
                    if let shortcut = J.str(J.at(emoji, "/shortcuts/0")) {
                        out += shortcut
                    }
                } else if let emojiId = J.str(emoji["emojiId"]) {
                    out += emojiId
                }
            }
        }
        return out
    }

    /// The `send_message` params: protobuf {1:{5:{1:channel, 2:video}}, 2:1, 3:4},
    /// base64, URL-encoded, then base64 again.
    static func sendParams(channelId: String, videoId: String) -> String {
        func varint(_ value: Int, into data: inout Data) {
            var v = value
            while true {
                let byte = UInt8(v & 0x7F)
                v >>= 7
                if v == 0 {
                    data.append(byte)
                    return
                }
                data.append(byte | 0x80)
            }
        }
        func field(_ tag: UInt8, _ bytes: Data, into data: inout Data) {
            data.append(tag)
            varint(bytes.count, into: &data)
            data.append(bytes)
        }

        var ids = Data()
        field(0x0A, Data(channelId.utf8), into: &ids)
        field(0x12, Data(videoId.utf8), into: &ids)
        var inner = Data()
        field(0x2A, ids, into: &inner)
        var buffer = Data()
        field(0x0A, inner, into: &buffer)
        buffer.append(contentsOf: [0x10, 0x01, 0x18, 0x04])

        let once = buffer.base64EncodedString()
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let encoded = once.addingPercentEncoding(withAllowedCharacters: allowed) ?? once
        return Data(encoded.utf8).base64EncodedString()
    }
}
