import Foundation

/// Resolved metadata and playable source for one video.
struct PlayableInfo: Sendable {
    var id: String
    var title: String = ""
    var description: String = ""
    var channelId: String = ""
    var channelName: String = ""
    var viewCount: Int = -1
    var durationSec: Int = 0
    var thumbnail: String = ""
    var isLive: Bool = false
    var captions: [CaptionTrack] = []
    var playback: PlaybackSource?
}

enum StreamResolverError: LocalizedError, Sendable {
    case unplayable(String)
    case noStreams(String)

    var errorDescription: String? {
        switch self {
        case .unplayable(let message), .noStreams(let message): return message
        }
    }
}

/// Resolves a video to an HLS manifest AVPlayer can play.
///
/// YouTube hands its visionOS and iOS apps an HLS master playlist with variants
/// up to 4K and separate audio renditions. No PO token or JavaScript challenge
/// is needed for that path. If both refuse (age-restricted videos, some live
/// streams, region locks) we fall back to a muxed progressive format from the
/// Android clients, which AVPlayer can also open.
struct StreamResolver: Sendable {
    let client: InnerTubeClient
    let http: HTTPClient

    init(client: InnerTubeClient = InnerTubeClient(), http: HTTPClient = .shared) {
        self.client = client
        self.http = http
    }

    func resolve(videoId: String, options: InnerTubeRequestOptions) async throws -> PlayableInfo {
        var failures: [String] = []
        var progressiveFallback: PlayableInfo?

        // 1. visionOS: fastest, returns HLS without extra visitor dances.
        do {
            let response = try await client.call(
                "player",
                client: .visionOS,
                body: body(videoId),
                options: options
            )
            if let error = InnerTubeClient.playabilityError(response, label: "visionOS") {
                failures.append(error.localizedDescription)
            } else {
                if let hls = J.s(response, "/streamingData/hlsManifestUrl"), !hls.isEmpty {
                    if let info = try? await hlsInfo(hlsURL: hls, response: response, label: "visionOS") {
                        return info
                    }
                    failures.append("visionOS: HLS manifest unavailable")
                }
                if progressiveFallback == nil, let info = progressiveInfo(from: response, label: "visionOS") {
                    progressiveFallback = info
                }
            }
        } catch {
            failures.append("visionOS: \(error.localizedDescription)")
        }

        // 2. iOS: same HLS playback and also serves videos made for kids.
        // YouTube sometimes omits the manifest for a visitor in a SABR-only
        // experiment, so retry fresh visitors and the general visitor id.
        let generalVisitor = await client.visitorID() ?? ""
        let visitors: [VisitorMode] = [.none, .none, generalVisitor.isEmpty ? .none : VisitorMode.value(generalVisitor)]
        for visitor in visitors {
            do {
                let response = try await client.call(
                    "player",
                    client: .ios,
                    body: body(videoId),
                    options: options,
                    visitor: visitor
                )
                if let error = InnerTubeClient.playabilityError(response, label: "iOS") {
                    failures.append(error.localizedDescription)
                    break
                }
                if let hls = J.s(response, "/streamingData/hlsManifestUrl"), !hls.isEmpty {
                    if let info = try? await hlsInfo(hlsURL: hls, response: response, label: "iOS") {
                        return info
                    }
                    failures.append("iOS: HLS manifest unavailable")
                    break
                }
                if progressiveFallback == nil, let info = progressiveInfo(from: response, label: "iOS") {
                    progressiveFallback = info
                }
            } catch {
                failures.append("iOS: \(error.localizedDescription)")
                break
            }
        }

        // 3. Android VR / Android: HLS for some live events, else a muxed file.
        for (kind, label) in [(InnerTubeClientKind.androidVR, "Android VR"), (.android, "Android")] {
            do {
                let response = try await client.call(
                    "player",
                    client: kind,
                    body: body(videoId),
                    options: options
                )
                if let error = InnerTubeClient.playabilityError(response, label: label) {
                    failures.append(error.localizedDescription)
                    continue
                }
                if let hls = J.s(response, "/streamingData/hlsManifestUrl"), !hls.isEmpty {
                    if let info = try? await hlsInfo(hlsURL: hls, response: response, label: label) {
                        return info
                    }
                    failures.append("\(label): HLS manifest unavailable")
                }
                if let info = progressiveInfo(from: response, label: label) {
                    progressiveFallback = progressiveFallback ?? info
                }
                if progressiveFallback != nil { break }
            } catch {
                failures.append("\(label): \(error.localizedDescription)")
            }
        }

        if let fallback = progressiveFallback { return fallback }

        // Prefer the most useful error: a sign-in / bot-check message tells the
        // user what to do, while "no HLS manifest" does not.
        let unique = failures.reduce(into: [String]()) { result, item in
            if !item.isEmpty, !result.contains(item) { result.append(item) }
        }
        let message = unique.first(where: { $0.lowercased().contains("bot") || $0.lowercased().contains("sign in") })
            ?? unique.last
            ?? "YouTube did not return a playable stream for this video."
        throw StreamResolverError.unplayable(message)
    }

    private func body(_ videoId: String) -> [String: Any] {
        ["videoId": videoId, "contentCheckOk": true, "racyCheckOk": true]
    }

    private func hlsInfo(hlsURL: String, response: [String: Any], label: String) async throws -> PlayableInfo {
        guard let url = URL(string: hlsURL) else { throw StreamResolverError.noStreams("Invalid HLS URL") }
        let text = try await http.getText(hlsURL, headers: [
            "User-Agent": APIEnvironment.browserUserAgent,
            "Origin": APIEnvironment.origin,
            "Referer": APIEnvironment.origin + "/",
        ])
        let master = HLSPlaylistParser.parseMaster(text, baseURL: url)
        guard !master.variants.isEmpty else {
            throw StreamResolverError.noStreams("\(label): empty HLS master playlist")
        }
        var info = parsePlayer(response)
        info.playback = PlaybackSource(
            url: hlsURL,
            kind: .hlsMaster,
            variants: master.variants,
            audioTracks: master.audio,
            originalAudioLanguage: master.originalAudioLanguage ?? info.playback?.originalAudioLanguage,
            sourceLabel: label,
            isLive: info.isLive
        )
        return info
    }

    private func progressiveInfo(from response: [String: Any], label: String) -> PlayableInfo? {
        var info = parsePlayer(response)
        let formats = J.arr(J.at(response, "/streamingData/formats"))
            .compactMap(Self.parseFormat)
            .filter { !$0.isAudio && $0.url.contains("googlevideo.com") }
        guard let best = formats.sorted(by: { lhs, rhs in
            if lhs.height != rhs.height { return lhs.height > rhs.height }
            return lhs.bitrate > rhs.bitrate
        }).first else { return nil }
        info.playback = PlaybackSource(
            url: best.url,
            kind: .progressive,
            variants: formats.map { format in
                HLSVariant(
                    url: format.url,
                    width: format.width,
                    height: format.height,
                    fps: format.fps,
                    bandwidth: format.bitrate,
                    codecs: format.codecs
                )
            },
            audioTracks: [],
            originalAudioLanguage: nil,
            sourceLabel: label + " (progressive)",
            isLive: info.isLive
        )
        return info
    }

    // MARK: Player response parsing

    static func parsePlayerResponse(_ response: [String: Any]) -> PlayableInfo {
        let video = J.dict(response["videoDetails"]) ?? [:]
        let micro = J.dict(J.at(response, "/microformat/playerMicroformatRenderer")) ?? [:]
        let id = J.str(video["videoId"]) ?? ""
        let lengthText = J.str(video["lengthSeconds"]) ?? ""
        let live = (J.bool(video["isLive"]) ?? false)
            || (J.bool(video["isLiveContent"]) ?? false)
            || (J.bool(micro["isLiveNow"]) ?? false)
        let owner = J.str(video["author"]) ?? ""
        let channelId = J.str(video["channelId"]) ?? ""
        let thumb = J.bestThumb(video["thumbnail"]) ?? VideoItem.thumbnail(for: id)

        var captions: [CaptionTrack] = []
        var seenCaption = Set<String>()
        for track in J.arr(J.at(response, "/captions/playerCaptionsTracklistRenderer/captionTracks")) {
            guard let trackDict = track as? [String: Any] else { continue }
            let base = (J.str(trackDict["baseUrl"]) ?? J.str(trackDict["url"]) ?? "")
                .replacingOccurrences(of: "&fmt=srv3", with: "")
                .replacingOccurrences(of: "&fmt=ttml", with: "")
            if base.isEmpty { continue }
            let language = J.str(trackDict["languageCode"]) ?? "und"
            let name = J.text(trackDict["name"])
            let isAuto = J.str(trackDict["kind"]) == "asr"
            let key = "\(language)-\(isAuto)"
            if !seenCaption.insert(key).inserted { continue }
            captions.append(CaptionTrack(url: base + "&fmt=vtt", languageCode: language, name: name.isEmpty ? language : name, isAutoGenerated: isAuto))
        }

        return PlayableInfo(
            id: id,
            title: J.str(video["title"]) ?? "",
            description: J.str(video["shortDescription"]) ?? "",
            channelId: channelId,
            channelName: owner,
            viewCount: Int(J.str(video["viewCount"]) ?? "") ?? -1,
            durationSec: Int(lengthText) ?? 0,
            thumbnail: thumb,
            isLive: live,
            captions: captions,
            playback: nil
        )
    }

    static func parseFormat(_ value: Any) -> StreamFormat? {
        guard let format = value as? [String: Any], let url = J.str(format["url"]), !url.isEmpty else { return nil }
        let mimeFull = J.str(format["mimeType"]) ?? ""
        var mime = mimeFull
        var codecs = ""
        if let semicolon = mimeFull.firstIndex(of: ";") {
            mime = String(mimeFull[..<semicolon]).trimmingCharacters(in: .whitespaces)
            codecs = String(mimeFull[mimeFull.index(after: semicolon)...])
                .trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "codecs=", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }
        return StreamFormat(
            itag: J.int(format["itag"]) ?? 0,
            url: url,
            mimeType: mime,
            codecs: codecs,
            bitrate: J.int(format["bitrate"]) ?? 0,
            width: J.int(format["width"]) ?? 0,
            height: J.int(format["height"]) ?? 0,
            fps: J.int(format["fps"]) ?? 0,
            qualityLabel: J.str(format["qualityLabel"]) ?? "",
            contentLength: Int(J.str(format["contentLength"]) ?? ""),
            audioLanguage: J.s(format, "/audioTrack/displayName"),
            audioIsDefault: J.bool(J.at(format, "/audioTrack/audioIsDefault")) ?? true,
            isAudio: mime.hasPrefix("audio"),
            isMuxed: false
        )
    }

    private func parsePlayer(_ response: [String: Any]) -> PlayableInfo {
        Self.parsePlayerResponse(response)
    }
}
