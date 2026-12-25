import Foundation

struct HLSMaster: Sendable {
    var variants: [HLSVariant] = []
    var audio: [AudioRendition] = []
    var originalAudioLanguage: String?
}

struct HLSMediaSegment: Sendable {
    var url: URL
    var duration: Double?
    var sequence: Int
}

struct HLSEncryption: Sendable, Equatable {
    var method: String
    var keyURL: URL?
    var iv: String?
}

struct HLSMediaPlaylist: Sendable {
    var segments: [HLSMediaSegment] = []
    var initializationMap: URL?
    var encryption: HLSEncryption?
    var targetDuration: Int?
    var isLive: Bool = true
    var totalDuration: Double = 0
}

enum HLSPlaylistParser {
    /// Parses an HLS master playlist returned by YouTube's iOS/visionOS clients.
    static func parseMaster(_ text: String, baseURL: URL) -> HLSMaster {
        var master = HLSMaster()
        let lines = text.components(separatedBy: .newlines)
        var pendingStreamInfo: String?
        var pendingBandwidth: Int?
        var pendingResolution: (Int, Int) = (0, 0)
        var pendingFrameRate = 0
        var pendingCodecs = ""

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("#EXT-X-MEDIA") && trimmed.contains("TYPE=AUDIO") {
                let group = attr(trimmed, "GROUP-ID") ?? ""
                let language = cleanLanguage(attr(trimmed, "LANGUAGE") ?? "")
                let name = attr(trimmed, "NAME") ?? language
                let uriString = attr(trimmed, "URI")
                let uri = uriString.flatMap { absoluteURL($0, base: baseURL)?.absoluteString }
                let isOriginal = trimmed.contains("acont=original")
                    || trimmed.contains("acont%3Doriginal")
                    || isOriginalLabel(name)
                let isDefault = attr(trimmed, "DEFAULT")?.uppercased() == "YES"
                let isAuto = attr(trimmed, "AUTOSELECT")?.uppercased() == "YES"
                if isOriginal && master.originalAudioLanguage == nil && !language.isEmpty {
                    master.originalAudioLanguage = language
                }
                if !name.isEmpty, !master.audio.contains(where: { $0.name == name && $0.language == language }) {
                    master.audio.append(AudioRendition(
                        groupID: group,
                        name: name,
                        language: language,
                        uri: uri,
                        isDefault: isDefault,
                        isAutoSelect: isAuto,
                        isOriginal: isOriginal,
                        channels: attr(trimmed, "CHANNELS")
                    ))
                }
                continue
            }

            if trimmed.hasPrefix("#EXT-X-STREAM-INF") {
                pendingStreamInfo = trimmed
                pendingBandwidth = Int(attr(trimmed, "BANDWIDTH") ?? "") ?? 0
                let resolution = attr(trimmed, "RESOLUTION") ?? ""
                let parts = resolution.lowercased().split(separator: "x")
                if parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]) {
                    pendingResolution = (w, h)
                } else {
                    pendingResolution = (0, 0)
                }
                pendingFrameRate = Int((Double(attr(trimmed, "FRAME-RATE") ?? "") ?? 0).rounded())
                pendingCodecs = attr(trimmed, "CODECS") ?? ""
                continue
            }

            if pendingStreamInfo != nil, !trimmed.isEmpty, !trimmed.hasPrefix("#") {
                guard let resolved = absoluteURL(trimmed, base: baseURL) else {
                    pendingStreamInfo = nil
                    continue
                }
                let variant = HLSVariant(
                    url: resolved.absoluteString,
                    width: pendingResolution.0,
                    height: pendingResolution.1,
                    fps: pendingFrameRate,
                    bandwidth: pendingBandwidth ?? 0,
                    codecs: pendingCodecs
                )
                mergeVariant(variant, into: &master.variants)
                pendingStreamInfo = nil
            }
        }

        master.variants.sort { ($0.height, $0.fps, $0.bandwidth) > ($1.height, $1.fps, $1.bandwidth) }
        if master.originalAudioLanguage == nil, !master.audio.isEmpty {
            if let only = master.audio.first(where: { $0.isDefault && !$0.language.isEmpty }) {
                master.originalAudioLanguage = only.language
            } else if master.audio.count == 1, let language = master.audio.first?.language, !language.isEmpty {
                master.originalAudioLanguage = language
            }
        }
        return master
    }

    private static func mergeVariant(_ variant: HLSVariant, into list: inout [HLSVariant]) {
        // One menu entry per resolution/frame-rate bucket: keep SDR over HDR, then
        // the higher bitrate. HDR variants are preferred only when SDR is absent.
        let bucket = variant.fps > 30 ? 60 : 30
        if let index = list.firstIndex(where: { $0.height == variant.height && ($0.fps > 30 ? 60 : 30) == bucket }) {
            let current = list[index]
            let newIsSDR = !isHDRCodec(variant.codecs)
            let oldIsSDR = !isHDRCodec(current.codecs)
            let better = newIsSDR != oldIsSDR ? newIsSDR : variant.bandwidth > current.bandwidth
            if better { list[index] = variant }
        } else {
            list.append(variant)
        }
    }

    private static func isHDRCodec(_ codecs: String) -> Bool {
        let lower = codecs.lowercased()
        return lower.contains("dvh") || lower.contains("dvb") || lower.contains("vp09.02")
    }

    /// Parses a media playlist (the URL inside a variant or audio rendition).
    static func parseMedia(_ text: String, baseURL: URL) -> HLSMediaPlaylist {
        var playlist = HLSMediaPlaylist()
        let lines = text.components(separatedBy: .newlines)
        var pendingDuration: Double?
        var sequence = 0
        var sawEndList = false

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#EXT-X-TARGETDURATION") {
                playlist.targetDuration = Int(attr(trimmed, "DURATION") ?? trimmed.split(separator: ":").last.map(String.init) ?? "")
            } else if trimmed.hasPrefix("#EXT-X-MEDIA-SEQUENCE") {
                sequence = Int(trimmed.split(separator: ":").last.map(String.init) ?? "") ?? 0
            } else if trimmed.hasPrefix("#EXT-X-KEY") {
                let method = attr(trimmed, "METHOD") ?? "NONE"
                if method.uppercased() != "NONE" {
                    let keyURL = attr(trimmed, "URI").flatMap { absoluteURL($0, base: baseURL) }
                    playlist.encryption = HLSEncryption(method: method, keyURL: keyURL, iv: attr(trimmed, "IV"))
                }
            } else if trimmed.hasPrefix("#EXT-X-MAP") {
                if let uri = attr(trimmed, "URI"), let url = absoluteURL(uri, base: baseURL) {
                    playlist.initializationMap = url
                }
            } else if trimmed.hasPrefix("#EXTINF") {
                let payload = trimmed.dropFirst("#EXTINF:".count)
                let value = payload.split(separator: ",").first.map(String.init) ?? ""
                pendingDuration = Double(value.trimmingCharacters(in: .whitespaces))
            } else if trimmed == "#EXT-X-ENDLIST" {
                sawEndList = true
            } else if !trimmed.isEmpty, !trimmed.hasPrefix("#") {
                if let url = absoluteURL(trimmed, base: baseURL) {
                    playlist.segments.append(HLSMediaSegment(url: url, duration: pendingDuration, sequence: sequence))
                    sequence += 1
                    if let duration = pendingDuration { playlist.totalDuration += duration }
                }
                pendingDuration = nil
            }
        }
        playlist.isLive = !sawEndList
        return playlist
    }

    /// Reads `KEY=value` or `KEY="quoted value"` from an HLS attribute list.
    static func attr(_ line: String, _ key: String) -> String? {
        let marker = key + "="
        var searchRange = line.startIndex..<line.endIndex
        while let range = line.range(of: marker, range: searchRange) {
            let before = range.lowerBound
            let validBoundary = before == line.startIndex
                || line[line.index(before: before)] == ","
                || line[line.index(before: before)] == ":"
            guard validBoundary else {
                searchRange = range.upperBound..<line.endIndex
                continue
            }
            let start = range.upperBound
            guard start < line.endIndex else { return nil }
            if line[start] == "\"" {
                let valueStart = line.index(after: start)
                guard let end = line[valueStart...].firstIndex(of: "\"") else { return nil }
                return String(line[valueStart..<end])
            } else {
                let end = line[start...].firstIndex(of: ",") ?? line.endIndex
                return String(line[start..<end]).trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    static func absoluteURL(_ value: String, base: URL) -> URL? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed), url.scheme != nil { return url }
        return URL(string: trimmed, relativeTo: base)?.absoluteURL
    }

    static func cleanLanguage(_ code: String) -> String {
        let trimmed = code.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "-orig", with: "")
        let lower = trimmed.lowercased()
        if ["und", "zxx", "mul", "qaa", "none", "unknown"].contains(lower) { return "" }
        return trimmed
    }

    static func isOriginalLabel(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower.contains("original") || lower.contains("orijinal") || lower.contains("(orig)")
            || lower.contains("оригинал") || lower.contains("原声") || lower.contains("オリジナル")
            || lower.contains("원본") || lower.contains("الأصلية")
    }
}

extension AudioRendition {
    /// Human label shown in the audio track menu.
    var displayName: String {
        if isOriginal { return "\(name) (original)" }
        return name
    }
}
