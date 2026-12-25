import Foundation

/// Helpers for walking the untyped JSON dictionaries YouTube returns.
/// Kept close to the Android/desktop clients so parsing fixes can be shared.
enum J {
    static func dict(_ value: Any?) -> [String: Any]? {
        value as? [String: Any]
    }

    static func arr(_ value: Any?) -> [Any] {
        value as? [Any] ?? []
    }

    static func str(_ value: Any?) -> String? {
        value as? String
    }

    static func int(_ value: Any?) -> Int? {
        if let string = value as? String { return Int(string.trimmingCharacters(in: .whitespaces)) }
        if let number = value as? NSNumber { return number.intValue }
        if let value = value as? Int { return value }
        return nil
    }

    static func double(_ value: Any?) -> Double? {
        if let string = value as? String { return Double(string.trimmingCharacters(in: .whitespaces)) }
        if let number = value as? NSNumber { return number.doubleValue }
        if let value = value as? Double { return value }
        return nil
    }

    static func bool(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        if let number = value as? NSNumber { return number.boolValue }
        if let string = value as? String {
            switch string.lowercased() {
            case "true", "1", "yes": return true
            case "false", "0", "no": return false
            default: return nil
            }
        }
        return nil
    }

    static func s(_ value: Any?, _ path: String) -> String? {
        str(at(value, path))
    }

    static func i(_ value: Any?, _ path: String) -> Int? {
        int(at(value, path))
    }

    static func d(_ value: Any?, _ path: String) -> Double? {
        double(at(value, path))
    }

    static func b(_ value: Any?, _ path: String) -> Bool? {
        bool(at(value, path))
    }

    /// A JSON pointer such as `"/contents/twoColumnWatchNextResults/..."`.
    static func at(_ value: Any?, _ path: String) -> Any? {
        var current: Any? = value
        for part in path.split(separator: "/", omittingEmptySubsequences: true) {
            let key = String(part)
            if let dictionary = current as? [String: Any] {
                current = dictionary[key]
            } else if let array = current as? [Any], let index = Int(key), array.indices.contains(index) {
                current = array[index]
            } else {
                return nil
            }
        }
        return current
    }

    /// Text from `{simpleText}`, `{runs: [{text}]}`, `{content}` or a plain string.
    static func text(_ value: Any?) -> String {
        guard let value = value, !(value is NSNull) else { return "" }
        if let string = value as? String { return string }
        guard let dictionary = value as? [String: Any] else { return "" }
        if let simple = dictionary["simpleText"] as? String { return simple }
        if let content = dictionary["content"] as? String { return content }
        if let runs = dictionary["runs"] as? [Any] {
            return runs.compactMap { ($0 as? [String: Any])?["text"] as? String }.joined()
        }
        return ""
    }

    static func optText(_ value: Any?) -> String? {
        let text = text(value).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// Depth-first search for the first value under `key`.
    static func find(_ value: Any?, _ key: String) -> Any? {
        guard let value = value, !(value is NSNull) else { return nil }
        if let dictionary = value as? [String: Any] {
            if let found = dictionary[key] { return found }
            for child in dictionary.values {
                if let found = find(child, key) { return found }
            }
        } else if let array = value as? [Any] {
            for child in array {
                if let found = find(child, key) { return found }
            }
        }
        return nil
    }

    /// Every value under `key`; does not descend into a matching value.
    static func findAll(_ value: Any?, _ key: String) -> [Any] {
        var out: [Any] = []
        findAll(value, key, &out)
        return out
    }

    private static func findAll(_ value: Any?, _ key: String, _ out: inout [Any]) {
        guard let value = value, !(value is NSNull) else { return }
        if let dictionary = value as? [String: Any] {
            for (name, child) in dictionary {
                if name == key {
                    out.append(child)
                } else {
                    findAll(child, key, &out)
                }
            }
        } else if let array = value as? [Any] {
            for child in array {
                findAll(child, key, &out)
            }
        }
    }

    static func parse(_ data: Data) -> Any? {
        try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    static func parse(_ string: String) -> Any? {
        guard let data = string.data(using: .utf8) else { return nil }
        return parse(data)
    }

    /// Decodes JSON that may be wrapped in a JSONP callback (suggest queries).
    static func parseJSONP(_ text: String) -> Any? {
        guard let start = text.firstIndex(of: "["), let end = text.lastIndex(of: "]"), start <= end else {
            return nil
        }
        return parse(String(text[start...end]))
    }

    // MARK: Image helpers

    private static func thumbs(_ value: Any?) -> [Any] {
        guard let dictionary = value as? [String: Any] else { return [] }
        if let list = dictionary["thumbnails"] as? [Any] { return list }
        if let list = dictionary["sources"] as? [Any] { return list }
        return []
    }

    /// The smallest thumbnail that still fills a phone-wide card, else the largest.
    static func bestThumb(_ value: Any?) -> String? {
        let list = thumbs(value)
        guard !list.isEmpty else { return nil }
        let width: (Any) -> Int = { item in
            (item as? [String: Any]).flatMap { int($0["width"]) } ?? 0
        }
        let height: (Any) -> Int = { item in
            (item as? [String: Any]).flatMap { int($0["height"]) } ?? 0
        }
        let large = list.filter { width($0) >= 600 || height($0) >= 700 }
        let chosen: Any?
        if !large.isEmpty {
            chosen = large.min { width($0) * max(height($0), 1) < width($1) * max(height($1), 1) }
        } else {
            chosen = list.max { width($0) < width($1) }
        }
        guard let url = (chosen as? [String: Any])?["url"] as? String, !url.isEmpty else { return nil }
        return limitAvatar(fixURL(url))
    }

    static func smallThumb(_ value: Any?) -> String? {
        guard let first = thumbs(value).first as? [String: Any], let url = first["url"] as? String, !url.isEmpty else {
            return nil
        }
        return fixURL(url)
    }

    /// Avatars come as 900 px; ask for 240 px.
    static func limitAvatar(_ url: String) -> String {
        guard url.contains("yt3.ggpht.com") || url.contains("yt3.googleusercontent.com") else { return url }
        guard let range = url.range(of: "=s", options: .backwards) else { return url }
        let rest = url[range.upperBound...]
        let digits = rest.prefix { $0.isNumber }
        guard let size = Int(digits), size > 240 else { return url }
        return String(url[..<range.lowerBound]) + "=s240" + String(rest.dropFirst(digits.count))
    }

    static func fixURL(_ url: String) -> String {
        if url.hasPrefix("//") { return "https:" + url }
        return url
    }

    /// Joins YouTube's multi-line titles into one line.
    static func oneLine(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\u{2028}", with: " ")
            .replacingOccurrences(of: "\u{2029}", with: " ")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func channelURL(_ id: String) -> String {
        "https://www.youtube.com/channel/\(id)"
    }

    /// Video ids are 11 characters from YouTube's alphabet; used to validate links.
    static func isVideoID(_ value: String) -> Bool {
        value.count == 11 && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    /// Channel ids start with `UC` and are 24 characters long.
    static func isChannelID(_ value: String) -> Bool {
        value.count == 24 && value.hasPrefix("UC") && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    // MARK: Ads

    static let adRenderers: Set<String> = [
        "adSlotRenderer", "inFeedAdLayoutRenderer", "adSlotAndLayoutMetadata", "promotedVideoRenderer",
        "compactPromotedVideoRenderer", "promotedSparklesWebRenderer", "promotedSparklesTextSearchRenderer",
        "searchPyvRenderer", "bannerPromoRenderer", "statementBannerRenderer", "brandVideoShelfRenderer",
        "brandVideoSingletonRenderer", "videoMastheadAdV3Renderer", "mastheadAdV4Renderer", "primetimePromoRenderer",
        "playerLegacyDesktopWatchAdsRenderer", "adBreakServiceRenderer", "displayAdRenderer",
        "actionCompanionAdRenderer", "feedAdMetadataViewModel",
    ]

    private static let adMarkers: Set<String> = [
        "adSlotLoggingData", "adLayoutLoggingData", "adClientParams", "adVideoId", "promotedVideoRenderer",
    ]

    static func isAd(_ value: Any?) -> Bool {
        guard let value = value, !(value is NSNull) else { return false }
        if let dictionary = value as? [String: Any] {
            for (key, child) in dictionary {
                if adMarkers.contains(key) || adRenderers.contains(key) { return true }
                if (key == "style" || key == "badgeStyle"), let style = str(child),
                   style == "BADGE_STYLE_TYPE_AD" || style == "BADGE_STYLE_TYPE_AD_INFO" {
                    return true
                }
                if key == "iconType", str(child) == "AD_BADGE" { return true }
                if isAd(child) { return true }
            }
        } else if let array = value as? [Any] {
            return array.contains(where: isAd)
        }
        return false
    }
}

// MARK: - Number, duration and date parsing

enum Parsing {
    private static let countWords: [(String, Double)] = [
        ("milliard", 1e9), ("million", 1e6), ("milyar", 1e9), ("milyon", 1e6),
        ("млрд", 1e9), ("млн", 1e6), ("тыс", 1e3), ("тис", 1e3), ("мың", 1e3),
        ("mlrd", 1e9), ("mln", 1e6), ("min", 1e3),
        ("mrd", 1e9), ("mio", 1e6), ("tsd", 1e3),
        ("triệu", 1e6), ("nghìn", 1e3), ("tỷ", 1e9), ("tr", 1e6),
        ("rb", 1e3), ("jt", 1e6),
        ("万", 1e4), ("萬", 1e4), ("亿", 1e8), ("億", 1e8),
        ("만", 1e4), ("억", 1e8), ("천", 1e3),
        ("مليار", 1e9), ("مليون", 1e6), ("ألف", 1e3),
        ("करोड़", 1e7), ("लाख", 1e5), ("हज़ार", 1e3),
        ("mil", 1e3), ("md", 1e9), ("mn", 1e6), ("mr", 1e9),
        ("milliárd", 1e9), ("miliard", 1e9), ("miljard", 1e9), ("milioane", 1e6),
        ("millió", 1e6), ("milion", 1e6), ("milión", 1e6),
        ("mill", 1e6), ("milj", 1e6), ("mld", 1e9),
        ("tys", 1e3), ("tis", 1e3), ("mii", 1e3), ("bin", 1e3),
        ("mi", 1e6), ("bi", 1e9), ("tn", 1e3),
    ].sorted { $0.0.count > $1.0.count }

    private static let countHints = [
        "view", "vue", "aufruf", "visualiz", "vista", "weergave", "watching", "spectat",
        "zuschau", "subscri", "abonn", "visning", "просмотр", "перегляд", "vizion",
        "zhlédnutí", "zhliadnutí", "katselu", "megtekint", "wyświetl",
    ]

    private static let exactAbbreviations: Set<String> = ["a", "s", "d", "j"]

    /// "1:02:03" -> 3723.
    static func duration(_ text: String?) -> Int? {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        var total = 0
        for part in raw.split(separator: ":") {
            guard let value = Int(part.trimmingCharacters(in: .whitespaces)) else { return nil }
            total = total * 60 + value
        }
        return total
    }

    static func arabicDigits(_ text: String) -> String {
        String(text.map { character in
            guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1 else { return character }
            switch scalar.value {
            case 0x0660...0x0669: return Character(UnicodeScalar(scalar.value - 0x0660 + 48)!)
            case 0x06F0...0x06F9: return Character(UnicodeScalar(scalar.value - 0x06F0 + 48)!)
            case 0x066B: return Character(".")
            case 0x066C: return Character(",")
            default: return character
            }
        })
    }

    /// "1.2M views", "12,345 views", "1,2 млн просмотров" -> a count, or -1.
    static func count(_ text: String?) -> Int {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return -1 }
        let lower = arabicDigits(raw.lowercased())
        if lower.hasPrefix("no ") { return 0 }

        let scalars = Array(lower.unicodeScalars)
        var index: Int?
        for (offset, scalar) in scalars.enumerated() {
            if CharacterSet.decimalDigits.contains(scalar) { index = offset; break }
        }
        guard var cursor = index else { return -1 }

        var numberPart = ""
        while cursor < scalars.count {
            let scalar = scalars[cursor]
            if CharacterSet.decimalDigits.contains(scalar)
                || scalar == "." || scalar == "," || scalar == "\u{00A0}" || scalar == "\u{202F}" || scalar == " " {
                numberPart.append(Character(scalar))
                cursor += 1
            } else {
                break
            }
        }
        let rawNumber = numberPart
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: "\u{202F}", with: "")
        guard !rawNumber.isEmpty else { return -1 }

        var rest = String(String.UnicodeScalarView(scalars[cursor...]))
        rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: " \u{00A0}\u{202F}"))
        let word = String(rest.prefix { $0.isLetter })
        let restAfterWord = String(rest.dropFirst(word.count))
        let dotted = restAfterWord.hasPrefix(".")
        let multiplier = countMultiplier(word: word.lowercased(), rest: rest.lowercased(), dotted: dotted)

        let normalized = rawNumber.replacingOccurrences(of: ",", with: multiplier == nil ? "" : ".")
        var numeric = normalized
        if multiplier == nil {
            numeric = numeric.replacingOccurrences(of: ".", with: "")
        }
        guard var value = Double(numeric) else { return -1 }
        if let multiplier = multiplier { value *= multiplier }
        guard value.isFinite, value >= 0, value < Double(Int.max) else { return -1 }
        return Int(value)
    }

    private static func countMultiplier(word: String, rest: String, dotted: Bool) -> Double? {
        guard !word.isEmpty else { return nil }
        if dotted && word == "mil" { return 1e6 }
        for (prefix, multiplier) in countWords where word.hasPrefix(prefix) {
            return multiplier
        }
        switch word {
        case "k": return 1e3
        case "m": return rest.contains("ditonton") ? 1e9 : 1e6
        case "b":
            if rest.contains("görüntüleme") || rest.contains("izlenme") || rest.contains("gösterim") { return 1e3 }
            return 1e9
        default: return nil
        }
    }

    struct RelativeAge {
        var count: Int
        var unit: Calendar.Component
    }

    private static let timeUnits: [([String], Calendar.Component)] = [
        (["minggu"], .weekOfYear),
        (["hari", "ngày", "gün", "päiv", "nap", "døgn", "zi", "ден", "дн", "dzie", "ημέρ", "يوم", "أيام", "दिन", "วัน", "日", "天", "일"], .day),
        (["jam", "giờ", "saat", "tunt", "tim", "hod", "ór", "час", "годин", "ώρ", "ساع", "घंट", "ชั", "時間", "小时", "小時", "시간"], .hour),
        (["mo", "mois", "mes", "mês", "monat", "maand", "mies", "mån", "kuuk", "bulan", "tháng", "hónap", "lun", "měs", "месяц", "мес", "міс", "μήν", "شهر", "أشهر", "महीन", "माह", "เดือน", "か月", "ヶ月", "カ月", "个月", "個月", "개월"], .month),
        (["min", "menit", "dak", "perc", "phút", "мин", "хвил", "λεπτ", "دق", "मिनट", "นาที", "分", "분"], .minute),
        (["sem", "settiman", "woche", "week", "wk", "w", "tydz", "tyg", "veck", "uge", "uke", "viik", "hafta", "tuần", "hét", "týd", "săpt", "недел", "тиж", "εβδ", "أسبوع", "أسابيع", "सप्ताह", "हफ", "สัปดา", "週", "周", "주"], .weekOfYear),
        (["sec", "seg", "sek", "seconde", "secondo", "detik", "san", "giây", "másod", "сек", "δευτ", "ثان", "ثوان", "सेकंड", "วินาที", "秒", "초", "s"], .second),
        (["hour", "hr", "h", "heure", "stund", "ora", "ore", "uur", "godz"], .hour),
        (["year", "yr", "y", "an", "añ", "jahr", "jaar", "jaren", "ann", "rok", "lat", "år", "vuo", "év", "yıl", "tahun", "năm", "let", "год", "лет", "рік", "рок", "έτ", "سن", "वर", "साल", "ปี", "年", "년", "a"], .year),
        (["day", "día", "dia", "den", "dny", "dní", "dan", "d", "jour", "j", "tag", "giorn", "dag", "dzie"], .day),
    ]

    /// "3 days ago" / "5 дней назад" -> a number and calendar unit.
    static func relativeAge(_ text: String?) -> RelativeAge? {
        guard let raw = text, !raw.isEmpty else { return nil }
        let lower = arabicDigits(raw.lowercased())
        if countHints.contains(where: { lower.contains($0) }) { return nil }
        let scalars = Array(lower.unicodeScalars)
        guard let start = scalars.firstIndex(where: { CharacterSet.decimalDigits.contains($0) }) else { return nil }
        var cursor = start
        var digits = ""
        while cursor < scalars.count, CharacterSet.decimalDigits.contains(scalars[cursor]) {
            digits.append(Character(scalars[cursor]))
            cursor += 1
        }
        guard let value = Int(digits) else { return nil }
        let after = String(String.UnicodeScalarView(scalars[cursor...]))
        if after.hasPrefix(".") || after.hasPrefix(",") || after.contains(where: { $0.isNumber }) { return nil }

        let attached = after.first.map { !$0.isWhitespace } ?? false
        var word = after.drop(while: { $0.isWhitespace })
        if word.hasPrefix("de ") { word = word.dropFirst(3) }
        let unitWord = String(word.prefix { $0.isLetter }).lowercased()
        guard !unitWord.isEmpty, unitWord != "k" else { return nil }

        if unitWord == "m" {
            guard attached || lower.contains("il y a") else { return nil }
            return RelativeAge(count: value, unit: attached ? .minute : .month)
        }
        if unitWord == "ay" { return RelativeAge(count: value, unit: .month) }
        for (prefixes, component) in timeUnits {
            for prefix in prefixes {
                if exactAbbreviations.contains(prefix) {
                    if unitWord == prefix { return RelativeAge(count: value, unit: component) }
                } else if unitWord.hasPrefix(prefix) {
                    return RelativeAge(count: value, unit: component)
                }
            }
        }
        return nil
    }

    /// An approximate upload date derived from a relative string ("3 days ago").
    static func relativeDate(_ text: String?, now: Date = Date()) -> Date? {
        guard let age = relativeAge(text) else { return nil }
        return Calendar(identifier: .gregorian).date(byAdding: age.unit, value: -age.count, to: now)
    }

    // MARK: Formatting for the interface

    static func compactCount(_ value: Int) -> String {
        guard value >= 0 else { return "" }
        switch value {
        case 1_000_000_000...:
            return String(format: "%.1fB", Double(value) / 1_000_000_000).replacingOccurrences(of: ".0B", with: "B")
        case 1_000_000...:
            return String(format: "%.1fM", Double(value) / 1_000_000).replacingOccurrences(of: ".0M", with: "M")
        case 1_000...:
            return String(format: "%.1fK", Double(value) / 1_000).replacingOccurrences(of: ".0K", with: "K")
        default:
            return NumberFormatter.localizedString(from: NSNumber(value: value), number: .decimal)
        }
    }

    static func durationText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, secs) }
        return String(format: "%d:%02d", minutes, secs)
    }

    static func relativeText(_ date: Date, now: Date = Date()) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }

    static func byteCount(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
