import Foundation
import Combine

enum DownloadError: LocalizedError, Sendable {
    case noStream
    case cancelled
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .noStream: return "YouTube did not return a downloadable stream."
        case .cancelled: return "Cancelled"
        case .unsupported(let message): return message
        }
    }
}

/// Offline downloads for streams YouTube serves as HLS: the master/variant
/// playlists and every segment are saved locally, then rewritten as relative
/// playlists AVPlayer can open from disk. Progressive fallbacks are saved as MP4.
@MainActor
final class DownloadManager: ObservableObject {
    @Published private(set) var items: [DownloadItem] = []

    private let api = YouTubeAPI.shared
    private let http = HTTPClient.shared
    private var worker: Task<Void, Never>?
    private var cancelledIDs: Set<UUID> = []

    private var itemsFile: URL {
        AppPaths.supportDirectory.appendingPathComponent("downloads.json")
    }

    init() {
        if let data = try? Data(contentsOf: itemsFile),
           let decoded = try? JSONPersistence.decode([DownloadItem].self, from: data) {
            items = decoded.map { item in
                var copy = item
                if copy.status == .downloading { copy.status = .queued }
                return copy
            }
            save()
        }
    }

    // MARK: Public API

    @discardableResult
    func enqueue(video: VideoItem, quality: Int, audioOnly: Bool, options: InnerTubeRequestOptions, settings: AppSettings) -> UUID {
        // Replace a previous unfinished attempt for the same video and settings.
        if let existing = items.first(where: { $0.videoId == video.id && $0.qualityHeight == quality && $0.audioOnly == audioOnly && $0.status != .completed && $0.status != .downloading }) {
            restart(existing.id)
            return existing.id
        }
        let item = DownloadItem(
            videoId: video.id,
            title: video.title,
            channelName: video.channelName,
            thumbnail: video.thumbnail.isEmpty ? VideoItem.thumbnail(for: video.id) : video.thumbnail,
            durationSec: video.durationSec,
            qualityHeight: quality,
            audioOnly: audioOnly,
            contentLanguage: options.language,
            contentRegion: options.region,
            status: .queued
        )
        items.insert(item, at: 0)
        save()
        startNextIfNeeded()
        return item.id
    }

    /// Queues items that were left unfinished when the app was closed.
    func resumePending() {
        for index in items.indices where items[index].status == .queued {
            items[index].errorMessage = nil
        }
        startNextIfNeeded()
    }

    func cancel(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        cancelledIDs.insert(id)
        if items[index].status == .queued || items[index].status == .downloading {
            items[index].status = .cancelled
            items[index].progress = 0
            items[index].localPlaylistName = nil
            items[index].errorMessage = nil
            save()
        }
    }

    func retry(_ id: UUID) {
        restart(id)
    }

    func remove(_ id: UUID) {
        cancelledIDs.insert(id)
        items.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: AppPaths.downloadsDirectory(for: id))
        save()
        startNextIfNeeded()
    }

    func clearFinished() {
        let finished = items.filter { $0.status == .completed || $0.status == .failed || $0.status == .cancelled }
        for item in finished {
            try? FileManager.default.removeItem(at: AppPaths.downloadsDirectory(for: item.id))
        }
        let ids = Set(finished.map { $0.id })
        items.removeAll { ids.contains($0.id) }
        save()
    }

    /// Where a completed download plays from on disk.
    func localURL(for item: DownloadItem) -> URL? {
        guard item.status == .completed, let name = item.localPlaylistName else { return nil }
        let url = AppPaths.downloadsDirectory(for: item.id).appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // MARK: Queue

    private func restart(_ id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        cancelledIDs.remove(id)
        items[index].status = .queued
        items[index].progress = 0
        items[index].errorMessage = nil
        items[index].localPlaylistName = nil
        save()
        startNextIfNeeded()
    }

    private func startNextIfNeeded() {
        guard worker == nil else { return }
        guard let next = items.first(where: { $0.status == .queued }) else { return }
        worker = Task { [weak self] in
            await self?.runQueue(startingWith: next.id)
        }
    }

    private func runQueue(startingWith firstID: UUID) async {
        var nextID: UUID? = firstID
        while let id = nextID {
            await process(id)
            nextID = items.first(where: { $0.status == .queued })?.id
        }
        worker = nil
    }

    // MARK: Processing

    private func process(_ id: UUID) async {
        guard let item = items.first(where: { $0.id == id }) else { return }
        cancelledIDs.remove(id)
        update(id, save: true) { item in
            item.status = .downloading
            item.progress = 0
            item.errorMessage = nil
        }
        let directory = AppPaths.downloadsDirectory(for: id)
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        do {
            let options = InnerTubeRequestOptions(language: item.contentLanguage, region: item.contentRegion)
            let resolved = try await api.resolve(videoId: item.videoId, options: options)
            try checkCancelled(id)
            guard let playback = resolved.playback else { throw DownloadError.noStream }

            update(id, save: false) { item in
                if !resolved.title.isEmpty { item.title = resolved.title }
                if !resolved.channelName.isEmpty { item.channelName = resolved.channelName }
                if !resolved.thumbnail.isEmpty { item.thumbnail = resolved.thumbnail }
                if resolved.durationSec > 0 { item.durationSec = resolved.durationSec }
            }

            let headers = [
                "User-Agent": APIEnvironment.browserUserAgent,
                "Origin": APIEnvironment.origin,
                "Referer": APIEnvironment.origin + "/",
            ]
            var relativePath = "video.mp4"
            var totalBytes: Int64 = 0
            var chosenHeight = item.qualityHeight

            switch playback.kind {
            case .hlsMaster:
                relativePath = try await downloadHLS(
                    playback,
                    itemID: id,
                    directory: directory,
                    headers: headers,
                    preferredHeight: item.qualityHeight,
                    audioOnly: item.audioOnly,
                    totalBytes: &totalBytes,
                    chosenHeight: &chosenHeight
                )
            case .hlsMedia:
                guard let mediaURL = URL(string: playback.url) else { throw DownloadError.noStream }
                let text = try await http.getText(mediaURL.absoluteString, headers: headers)
                let media = HLSPlaylistParser.parseMedia(text, baseURL: mediaURL)
                try validateMedia(media)
                let result = try await downloadMediaPlaylist(
                    media,
                    prefix: "v",
                    directory: directory,
                    headers: headers,
                    itemID: id,
                    progressRange: 0.02...0.98
                )
                totalBytes = result.bytes
                relativePath = result.playlistName
            case .progressive:
                guard let variant = pickProgressive(playback.variants, height: item.qualityHeight, audioOnly: item.audioOnly),
                      let url = URL(string: variant.url) else { throw DownloadError.noStream }
                updateProgress(id, fraction: 0.15)
                let data = try await http.getData(url.absoluteString, headers: headers)
                try checkCancelled(id)
                try data.write(to: directory.appendingPathComponent("video.mp4"), options: [.atomic])
                totalBytes = Int64(data.count)
                chosenHeight = variant.height
                relativePath = "video.mp4"
            }

            try checkCancelled(id)
            update(id, save: true) { item in
                item.status = .completed
                item.progress = 1
                item.localPlaylistName = relativePath
                item.fileSizeBytes = totalBytes
                item.completedAt = Date()
                item.qualityHeight = chosenHeight
                item.errorMessage = nil
            }
        } catch is CancellationError {
            markCancelled(id, directory: directory)
        } catch DownloadError.cancelled {
            markCancelled(id, directory: directory)
        } catch {
            markFailed(id, message: error.localizedDescription, directory: directory)
        }
        cancelledIDs.remove(id)
    }

    private func markCancelled(_ id: UUID, directory: URL) {
        try? FileManager.default.removeItem(at: directory)
        // A cancelled item stays in the list so the user can retry or remove it.
        update(id, save: true) { item in
            if item.status == .downloading { item.status = .cancelled }
            item.progress = 0
            item.localPlaylistName = nil
        }
    }

    private func markFailed(_ id: UUID, message: String, directory: URL) {
        try? FileManager.default.removeItem(at: directory)
        update(id, save: true) { item in
            item.status = .failed
            item.errorMessage = message
            item.localPlaylistName = nil
        }
    }

    private func checkCancelled(_ id: UUID) throws {
        if Task.isCancelled || cancelledIDs.contains(id) { throw DownloadError.cancelled }
    }

    // MARK: Stream selection

    private func chooseVariant(_ variants: [HLSVariant], preferredHeight: Int) -> HLSVariant? {
        guard !variants.isEmpty else { return nil }
        if preferredHeight <= 0 {
            let maxHeight = variants.map { $0.height }.max() ?? 0
            let candidates = variants.filter { $0.height == maxHeight }
            return candidates.sorted { lhs, rhs in
                let lhsSDR = !lhs.isHDR
                let rhsSDR = !rhs.isHDR
                if lhsSDR != rhsSDR { return lhsSDR }
                return lhs.bandwidth > rhs.bandwidth
            }.first
        }
        let fitting = variants.filter { $0.height > 0 && $0.height <= preferredHeight }
        let pool = fitting.isEmpty ? variants : fitting
        let targetHeight = pool.map { $0.height }.max() ?? 0
        return pool.filter { $0.height == targetHeight }.sorted { lhs, rhs in
            let lhsSDR = !lhs.isHDR
            let rhsSDR = !rhs.isHDR
            if lhsSDR != rhsSDR { return lhsSDR }
            return lhs.bandwidth > rhs.bandwidth
        }.first
    }

    private func pickProgressive(_ variants: [HLSVariant], height: Int, audioOnly: Bool) -> HLSVariant? {
        guard !variants.isEmpty else { return nil }
        if audioOnly {
            // Progressive formats are muxed; the smallest one is the audio-only stand-in.
            return variants.min { ($0.height, $0.bandwidth) < ($1.height, $1.bandwidth) }
        }
        if height > 0 {
            let fitting = variants.filter { $0.height > 0 && $0.height <= height }
            if let best = fitting.max(by: { ($0.height, $0.bandwidth) < ($1.height, $1.bandwidth) }) {
                return best
            }
        }
        return variants.max { ($0.height, $0.bandwidth) < ($1.height, $1.bandwidth) }
    }

    private func chooseAudio(_ audio: [AudioRendition]) -> AudioRendition? {
        let withURI = audio.filter { $0.uri != nil && !($0.uri ?? "").isEmpty }
        if let original = withURI.first(where: { $0.isOriginal }) { return original }
        if let preferred = withURI.first(where: { $0.isDefault }) { return preferred }
        if let auto = withURI.first(where: { $0.isAutoSelect }) { return auto }
        return withURI.first
    }

    private func validateMedia(_ media: HLSMediaPlaylist) throws {
        if media.isLive { throw DownloadError.unsupported("Live streams can't be downloaded.") }
        if media.encryption != nil { throw DownloadError.unsupported("This stream is encrypted and can't be downloaded.") }
        guard !media.segments.isEmpty else { throw DownloadError.noStream }
    }

    // MARK: HLS download

    private struct MediaResult {
        var playlistName: String
        var bytes: Int64
        var duration: Double
    }

    private func downloadHLS(
        _ playback: PlaybackSource,
        itemID: UUID,
        directory: URL,
        headers: [String: String],
        preferredHeight: Int,
        audioOnly: Bool,
        totalBytes: inout Int64,
        chosenHeight: inout Int
    ) async throws -> String {
        guard let masterURL = URL(string: playback.url) else { throw DownloadError.noStream }
        let masterText = try await http.getText(masterURL.absoluteString, headers: headers)
        try checkCancelled(itemID)
        let master = HLSPlaylistParser.parseMaster(masterText, baseURL: masterURL)
        guard !master.variants.isEmpty else {
            // The "master" may actually be a media playlist.
            let media = HLSPlaylistParser.parseMedia(masterText, baseURL: masterURL)
            try validateMedia(media)
            let result = try await downloadMediaPlaylist(media, prefix: "v", directory: directory, headers: headers, itemID: itemID, progressRange: 0.02...0.98)
            totalBytes = result.bytes
            chosenHeight = 0
            return result.playlistName
        }

        // Audio-only: when YouTube provides a separate audio rendition, save only that.
        if audioOnly, let audio = chooseAudio(master.audio), let uri = audio.uri, let audioURL = URL(string: uri) {
            let audioText = try await http.getText(audioURL.absoluteString, headers: headers)
            try checkCancelled(itemID)
            let audioMedia = HLSPlaylistParser.parseMedia(audioText, baseURL: audioURL)
            if audioMedia.isLive == false, audioMedia.encryption == nil, !audioMedia.segments.isEmpty {
                let result = try await downloadMediaPlaylist(audioMedia, prefix: "a", directory: directory, headers: headers, itemID: itemID, progressRange: 0.05...0.98, isAudio: true)
                totalBytes = result.bytes
                chosenHeight = 0
                updateProgress(itemID, fraction: 1.0)
                return result.playlistName
            }
        }

        let variant = chooseVariant(master.variants, preferredHeight: audioOnly ? 360 : preferredHeight)
        guard let variant = variant, let variantURL = URL(string: variant.url) else { throw DownloadError.noStream }
        let videoText = try await http.getText(variantURL.absoluteString, headers: headers)
        try checkCancelled(itemID)
        let videoMedia = HLSPlaylistParser.parseMedia(videoText, baseURL: variantURL)
        try validateMedia(videoMedia)
        let videoResult = try await downloadMediaPlaylist(
            videoMedia,
            prefix: "v",
            directory: directory,
            headers: headers,
            itemID: itemID,
            progressRange: 0.02...0.8,
            isAudio: false
        )
        totalBytes = videoResult.bytes
        chosenHeight = variant.height

        var audioName: String?
        var audioBandwidth = 0
        var audioLanguage: String?
        var audioDisplayName = ""
        if !audioOnly, let audio = chooseAudio(master.audio), let uri = audio.uri, let audioURL = URL(string: uri) {
            let audioText = try await http.getText(audioURL.absoluteString, headers: headers)
            try checkCancelled(itemID)
            let audioMedia = HLSPlaylistParser.parseMedia(audioText, baseURL: audioURL)
            if !audioMedia.isLive, audioMedia.encryption == nil, !audioMedia.segments.isEmpty {
                let audioResult = try await downloadMediaPlaylist(
                    audioMedia,
                    prefix: "a",
                    directory: directory,
                    headers: headers,
                    itemID: itemID,
                    progressRange: 0.8...0.97,
                    isAudio: true
                )
                audioName = audioResult.playlistName
                totalBytes += audioResult.bytes
                audioBandwidth = Int(Double(audioResult.bytes) * 8 / max(audioResult.duration, 1))
                audioLanguage = audio.language.isEmpty ? master.originalAudioLanguage : audio.language
                audioDisplayName = audio.name.isEmpty ? "Audio" : audio.name
            }
        }

        var lines = ["#EXTM3U", "#EXT-X-VERSION:7"]
        var streamInfo = "#EXT-X-STREAM-INF:BANDWIDTH=\(max(variant.bandwidth + audioBandwidth, 1))"
        if variant.width > 0, variant.height > 0 {
            streamInfo += ",RESOLUTION=\(variant.width)x\(variant.height)"
        }
        if variant.fps > 0 {
            streamInfo += String(format: ",FRAME-RATE=%.3f", Double(variant.fps))
        }
        if let audioName = audioName {
            let group = "audio"
            let name = audioDisplayName.replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: "\n", with: " ")
            let language = (audioLanguage ?? "").replacingOccurrences(of: "\"", with: "")
            var media = "#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID=\"\(group)\",NAME=\"\(name)\",DEFAULT=YES,AUTOSELECT=YES"
            if !language.isEmpty { media += ",LANGUAGE=\"\(language)\"" }
            media += ",URI=\"\(audioName)\""
            lines.append(media)
            streamInfo += ",AUDIO=\"\(group)\""
        }
        lines.append(streamInfo)
        lines.append(videoResult.playlistName)
        let masterOut = directory.appendingPathComponent("master.m3u8")
        try lines.joined(separator: "\n").write(to: masterOut, atomically: true, encoding: .utf8)
        updateProgress(itemID, fraction: 1.0)
        return "master.m3u8"
    }

    private func downloadMediaPlaylist(
        _ media: HLSMediaPlaylist,
        prefix: String,
        directory: URL,
        headers: [String: String],
        itemID: UUID,
        progressRange: ClosedRange<Double>,
        isAudio: Bool = false
    ) async throws -> MediaResult {
        let total = media.segments.count + (media.initializationMap == nil ? 0 : 1)
        var done = 0
        var bytes: Int64 = 0
        let fileExtension = media.initializationMap == nil ? "ts" : "m4s"
        let largest = media.segments.compactMap { $0.duration }.max() ?? Double(media.targetDuration ?? 6)
        let targetDuration = max(Int(ceil(largest)), media.targetDuration ?? 1)
        var lines = [
            "#EXTM3U",
            "#EXT-X-VERSION:7",
            "#EXT-X-TARGETDURATION:\(targetDuration)",
            "#EXT-X-MEDIA-SEQUENCE:0",
            "#EXT-X-PLAYLIST-TYPE:VOD",
        ]
        var totalDuration = 0.0

        if let mapURL = media.initializationMap {
            try checkCancelled(itemID)
            let data = try await http.getData(mapURL.absoluteString, headers: headers)
            try checkCancelled(itemID)
            let name = "\(prefix)-init.mp4"
            try data.write(to: directory.appendingPathComponent(name), options: [.atomic])
            bytes += Int64(data.count)
            lines.append("#EXT-X-MAP:URI=\"\(name)\"")
            done += 1
            updateProgress(itemID, fraction: progressRange.lowerBound + (progressRange.upperBound - progressRange.lowerBound) * Double(done) / Double(max(total, 1)))
        }

        for (index, segment) in media.segments.enumerated() {
            try checkCancelled(itemID)
            let data = try await http.getData(segment.url.absoluteString, headers: headers)
            try checkCancelled(itemID)
            let name = String(format: "%@-seg-%05d.%@", prefix, index, fileExtension)
            try data.write(to: directory.appendingPathComponent(name), options: [.atomic])
            bytes += Int64(data.count)
            let duration = max(segment.duration ?? 0, 0)
            totalDuration += duration
            lines.append(String(format: "#EXTINF:%.3f,", duration > 0 ? duration : 6))
            lines.append(name)
            done += 1
            let fraction = progressRange.lowerBound + (progressRange.upperBound - progressRange.lowerBound) * Double(done) / Double(max(total, 1))
            updateProgress(itemID, fraction: fraction)
        }

        lines.append("#EXT-X-ENDLIST")
        let name = isAudio ? "audio.m3u8" : "video.m3u8"
        try lines.joined(separator: "\n").write(to: directory.appendingPathComponent(name), atomically: true, encoding: .utf8)
        return MediaResult(playlistName: name, bytes: bytes, duration: totalDuration)
    }

    // MARK: State updates

    private func updateProgress(_ id: UUID, fraction: Double) {
        update(id, save: false) { item in
            if item.status == .downloading {
                item.progress = min(max(fraction, item.progress), 1.0)
            }
        }
    }

    private func update(_ id: UUID, save shouldSave: Bool, _ change: (inout DownloadItem) -> Void) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[index])
        if shouldSave { save() }
    }

    private func save() {
        do {
            try JSONPersistence.write(items, to: itemsFile)
        } catch {
            #if DEBUG
            print("[StreamTube] Could not save downloads: \(error)")
            #endif
        }
    }
}
