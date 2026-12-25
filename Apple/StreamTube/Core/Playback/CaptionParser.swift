import Foundation

struct CaptionCue: Hashable, Sendable {
    var start: Double
    var end: Double
    var text: String
}

/// Parses WebVTT (the format YouTube's timedtext endpoint returns with `fmt=vtt`).
enum CaptionParser {
    static func parse(_ text: String) -> [CaptionCue] {
        var cues: [CaptionCue] = []
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let blocks = normalized.components(separatedBy: "\n\n")
        for block in blocks {
            let lines = block.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            guard !lines.isEmpty else { continue }
            guard let timingIndex = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let timing = lines[timingIndex]
            let parts = timing.components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = parseTimestamp(parts[0]),
                  let end = parseTimestamp(parts[1]) else { continue }
            let textLines = Array(lines[(timingIndex + 1)...])
            let cueText = clean(textLines.joined(separator: "\n"))
            guard !cueText.isEmpty, end > start else { continue }
            cues.append(CaptionCue(start: start, end: end, text: cueText))
        }
        cues.sort { $0.start < $1.start }
        return cues
    }

    private static func parseTimestamp(_ raw: String) -> Double? {
        let token = raw.trimmingCharacters(in: .whitespaces)
            .components(separatedBy: .whitespaces)
            .first ?? ""
        let segments = token.components(separatedBy: ":")
        var seconds = 0.0
        for segment in segments {
            guard let value = Double(segment) else { return nil }
            seconds = seconds * 60 + value
        }
        return seconds
    }

    /// Removes WebVTT tags (`<c>`, `<00:00:01.000>`, `<v Speaker>`) and decodes entities.
    static func clean(_ value: String) -> String {
        var text = value
        if let regex = try? NSRegularExpression(pattern: "<[^>]+>") {
            text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
        }
        text = text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        text = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return text
    }
}
