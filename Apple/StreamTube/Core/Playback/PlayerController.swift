import Foundation
import AVFoundation
import Combine
import MediaPlayer
#if os(iOS)
import UIKit
#endif

/// Owns the AVPlayer for one watch screen: resolves the video, plays HLS or a
/// progressive fallback, and layers on resume positions, SponsorBlock skips,
/// captions, playback speed, quality limits and history saving.
@MainActor
final class PlayerController: NSObject, ObservableObject {
    let player = AVPlayer()

    @Published private(set) var isPlaying = false
    @Published private(set) var isBuffering = false
    @Published private(set) var isReady = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var info: PlayableInfo?
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var pendingSkip: SponsorSegment?
    @Published private(set) var segments: [SponsorSegment] = []
    @Published private(set) var captionText: String?
    @Published private(set) var availableCaptions: [CaptionTrack] = []
    @Published private(set) var selectedCaption: CaptionTrack?
    @Published private(set) var qualityOptions: [HLSVariant] = []
    @Published private(set) var preferredQuality: Int = 0
    @Published private(set) var isLive = false
    @Published var playbackRate: Float = 1.0 {
        didSet {
            if isPlaying { player.rate = playbackRate }
        }
    }

    /// Called when the video finishes and looping is off.
    var onEnded: (() -> Void)?

    private let api = YouTubeAPI.shared
    private let http = HTTPClient.shared
    private var settings = AppSettings()
    private var library: LibraryStore?
    private var options = InnerTubeRequestOptions.default
    private var placeholder = VideoItem(id: "")
    private var loadTask: Task<Void, Never>?
    private var sponsorTask: Task<Void, Never>?
    private var captionTask: Task<Void, Never>?
    private var currentItem: AVPlayerItem?
    private var currentAssetURL: URL?
    private var pendingSeek: Double?
    private var autoPlayOnReady = true
    private var lastSavedAt = Date.distantPast
    private var captionCues: [CaptionCue] = []
    private var handledSkips: Set<String> = []
    private var timeObserver: Any?
    private var lifetimeCancellables = Set<AnyCancellable>()
    private var itemCancellables = Set<AnyCancellable>()

    override init() {
        super.init()
        player.automaticallyWaitsToMinimizeStalling = true
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let seconds = time.seconds
            Task { @MainActor [weak self] in self?.tick(seconds) }
        }
        player.publisher(for: \.timeControlStatus)
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    self.isPlaying = status == .playing
                    self.isBuffering = status == .waitingToPlayAtSpecifiedRate
                    self.updateNowPlaying()
                }
            }
            .store(in: &lifetimeCancellables)
        #if os(iOS)
        configureRemoteCommands()
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    if !self.settings.backgroundPlay { self.player.pause() }
                }
            }
            .store(in: &lifetimeCancellables)
        #endif
    }

    // MARK: Loading

    func load(videoId: String, placeholder: VideoItem, startAt: Double, options: InnerTubeRequestOptions, settings: AppSettings, library: LibraryStore) {
        loadTask?.cancel()
        sponsorTask?.cancel()
        captionTask?.cancel()
        cleanupItem()
        self.placeholder = placeholder.id.isEmpty ? VideoItem(id: videoId, thumbnail: VideoItem.thumbnail(for: videoId)) : placeholder
        self.options = options
        self.settings = settings
        self.library = library
        self.playbackRate = Float(max(0.25, min(settings.defaultSpeed, 3.0)))
        self.preferredQuality = settings.preferredQuality
        resolvedInfo = nil
        info = nil
        errorMessage = nil
        isReady = false
        isLive = false
        duration = 0
        currentTime = 0
        isBuffering = true
        pendingSkip = nil
        segments = []
        captionCues = []
        captionText = nil
        availableCaptions = []
        selectedCaption = nil
        qualityOptions = []
        handledSkips = []
        lastSavedAt = .distantPast
        self.startAt = startAt

        loadTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let resolved = try await self.api.resolve(videoId: videoId, options: options)
                guard !Task.isCancelled else { return }
                self.applyResolved(resolved, videoId: videoId)
            } catch {
                guard !Task.isCancelled else { return }
                if error is CancellationError { return }
                self.isBuffering = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private var resolvedInfo: PlayableInfo?
    private var startAt: Double = 0
    private var hasStarted = false

    private func applyResolved(_ resolved: PlayableInfo, videoId: String) {
        guard let playback = resolved.playback, !playback.url.isEmpty else {
            errorMessage = "YouTube did not return a playable stream for this video."
            isBuffering = false
            return
        }
        resolvedInfo = resolved
        info = resolved
        if settings.rememberSpeedPerChannel, !resolved.channelId.isEmpty {
            playbackRate = Float(max(0.25, min(settings.speed(for: resolved.channelId), 3.0)))
        }
        if placeholder.title.isEmpty { placeholder.title = resolved.title }
        if placeholder.channelName.isEmpty { placeholder.channelName = resolved.channelName }
        if placeholder.channelId.isEmpty { placeholder.channelId = resolved.channelId }
        if placeholder.durationSec == 0 { placeholder.durationSec = resolved.durationSec }
        isLive = resolved.isLive || playback.isLive
        availableCaptions = resolved.captions
        qualityOptions = playback.variants

        let resume = resolvedResumePosition(videoId: videoId)
        let initialStart: Double = startAt > 1 ? startAt : (resume ?? 0)

        // Progressive fallback: pick the URL matching the quality preference.
        var targetURLString = playback.url
        if playback.kind == .progressive, let chosen = progressiveVariant(for: playback.variants, height: preferredQuality) {
            targetURLString = chosen.url
        }
        guard let url = URL(string: targetURLString) else {
            errorMessage = "The stream URL is invalid."
            isBuffering = false
            return
        }
        #if os(iOS)
        configureAudioSession()
        #endif
        beginPlayback(url: url, startAt: initialStart, autoPlay: true)

        if settings.captionsByDefault, let track = defaultCaption() {
            selectCaption(track)
        }
        reloadSponsorSegments()
    }

    private func resolvedResumePosition(videoId: String) -> Double? {
        guard settings.resumePlayback, !isLive, let library = library else { return nil }
        return library.resumePosition(for: videoId)
    }

    private func defaultCaption() -> CaptionTrack? {
        let preferred = options.language.lowercased()
        let manual = availableCaptions.filter { !$0.isAutoGenerated }
        if let match = manual.first(where: { $0.languageCode.lowercased().hasPrefix(preferred) }) { return match }
        if let match = availableCaptions.first(where: { !$0.isAutoGenerated && $0.languageCode.lowercased().hasPrefix(preferred) }) { return match }
        return manual.first ?? availableCaptions.first
    }

    private var streamHeaders: [String: String] {
        [
            "User-Agent": APIEnvironment.browserUserAgent,
            "Origin": APIEnvironment.origin,
            "Referer": APIEnvironment.origin + "/",
        ]
    }

    private func beginPlayback(url: URL, startAt: Double, autoPlay: Bool) {
        itemCancellables.removeAll()
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": streamHeaders])
        let item = AVPlayerItem(asset: asset)
        item.preferredPeakBitRate = peakBitRate(for: preferredQuality)
        currentItem = item
        currentAssetURL = url
        pendingSeek = startAt > 1 ? startAt : nil
        autoPlayOnReady = autoPlay
        hasStarted = true

        item.publisher(for: \.status)
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                Task { @MainActor [weak self] in
                    guard let self = self, self.currentItem === item else { return }
                    switch status {
                    case .readyToPlay:
                        self.itemReady(item)
                    case .failed:
                        self.isBuffering = false
                        self.errorMessage = item.error?.localizedDescription ?? "This video could not be played."
                    default:
                        break
                    }
                }
            }
            .store(in: &itemCancellables)

        item.publisher(for: \.isPlaybackLikelyToKeepUp)
            .receive(on: RunLoop.main)
            .sink { [weak self] likely in
                Task { @MainActor [weak self] in
                    guard let self = self, self.currentItem === item else { return }
                    if likely { self.isBuffering = false }
                }
            }
            .store(in: &itemCancellables)

        NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: item)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self = self, self.currentItem === item else { return }
                    self.handleEnded()
                }
            }
            .store(in: &itemCancellables)

        NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime, object: item)
            .receive(on: RunLoop.main)
            .sink { [weak self] note in
                Task { @MainActor [weak self] in
                    guard let self = self, self.currentItem === item else { return }
                    let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
                    self.errorMessage = error?.localizedDescription ?? "Playback stopped unexpectedly."
                }
            }
            .store(in: &itemCancellables)

        player.replaceCurrentItem(with: item)
        if !autoPlay {
            player.pause()
        }
    }

    private func itemReady(_ item: AVPlayerItem) {
        let seconds = item.duration.seconds
        if seconds.isFinite && seconds > 0 {
            duration = seconds
        }
        if isLive {
            duration = 0
        }
        isReady = true
        isBuffering = false
        errorMessage = nil
        selectOriginalAudioIfNeeded(item)
        startPlaybackOnReady()
        updateNowPlaying()
    }

    /// When the viewer asked for the original audio track, pick the HLS audio
    /// rendition matching the language YouTube marked as original.
    private func selectOriginalAudioIfNeeded(_ item: AVPlayerItem) {
        guard settings.forceOriginalAudio,
              let language = resolvedInfo?.playback?.originalAudioLanguage, !language.isEmpty,
              let group = item.asset.mediaSelectionGroup(forMediaCharacteristic: .audible) else { return }
        let options = group.options
        let match = options.first { option in
            if let code = option.locale?.languageCode, code.caseInsensitiveCompare(language) == .orderedSame { return true }
            if let tag = option.extendedLanguageTag, tag.lowercased().hasPrefix(language.lowercased()) { return true }
            return option.displayName.caseInsensitiveCompare(language) == .orderedSame
        }
        if let match = match {
            item.select(match, in: group)
        }
    }

    private func startPlaybackOnReady() {
        guard let item = currentItem, item.status == .readyToPlay else {
            if autoPlayOnReady { player.rate = playbackRate }
            return
        }
        let shouldPlay = autoPlayOnReady
        let rate = playbackRate
        if let target = pendingSeek {
            pendingSeek = nil
            let clamped = duration > 0 ? min(max(target, 0), max(duration - 1, 0)) : max(target, 0)
            player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self = self, shouldPlay else { return }
                    self.player.rate = rate
                }
            }
        } else if shouldPlay {
            player.rate = rate
        }
    }

    private func cleanupItem() {
        player.pause()
        itemCancellables.removeAll()
        player.replaceCurrentItem(with: nil)
        currentItem = nil
        currentAssetURL = nil
        pendingSeek = nil
        captionCues = []
        captionText = nil
    }

    /// Stops playback and saves the current position. Called when leaving the watch screen.
    func stop() {
        saveProgress(completed: duration > 0 && currentTime >= duration * 0.95)
        autoPlayOnReady = false
        player.pause()
    }

    // MARK: Transport

    func play() {
        if !isLive, duration > 0, currentTime >= duration - 0.5 {
            seek(to: 0)
        }
        autoPlayOnReady = true
        if let item = currentItem, item.status == .readyToPlay {
            if pendingSeek != nil {
                startPlaybackOnReady()
            } else {
                player.rate = playbackRate
            }
        } else {
            // AVPlayer starts as soon as the item is ready.
            player.rate = playbackRate
        }
    }

    func pause() {
        autoPlayOnReady = false
        player.pause()
    }

    func togglePlayPause() {
        if isPlaying { pause() } else { play() }
    }

    func seek(to seconds: Double) {
        let upper = (!isLive && duration > 0) ? duration : max(seconds, 0)
        let clamped = min(max(seconds, 0), upper)
        currentTime = clamped
        pendingSkip = nil
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func skip(by delta: Double) {
        seek(to: currentTime + delta)
    }

    func setSpeed(_ speed: Double) {
        playbackRate = Float(max(0.25, min(speed, 3.0)))
    }

    // MARK: Quality

    private func progressiveVariant(for variants: [HLSVariant], height: Int) -> HLSVariant? {
        guard !variants.isEmpty else { return nil }
        if height > 0 {
            let fitting = variants.filter { $0.height > 0 && $0.height <= height }
            if let best = fitting.max(by: { ($0.height, $0.bandwidth) < ($1.height, $1.bandwidth) }) { return best }
        }
        return variants.max(by: { ($0.height, $0.bandwidth) < ($1.height, $1.bandwidth) })
    }

    private func peakBitRate(for height: Int) -> Double {
        guard height > 0 else { return 0 }
        let known = qualityOptions.filter { $0.bandwidth > 0 && $0.height > 0 }
        guard !known.isEmpty else { return 0 }
        let fitting = known.filter { $0.height <= height }
        if let best = fitting.max(by: { $0.bandwidth < $1.bandwidth }) {
            // A small headroom keeps AVPlayer from dropping below the chosen rung.
            return Double(best.bandwidth) * 1.05
        }
        if let lowest = known.min(by: { $0.bandwidth < $1.bandwidth }) {
            return Double(lowest.bandwidth) * 1.05
        }
        return 0
    }

    func setQuality(_ height: Int) {
        preferredQuality = max(0, height)
        guard let playback = resolvedInfo?.playback else { return }
        if playback.kind == .progressive {
            guard let variant = progressiveVariant(for: playback.variants, height: preferredQuality),
                  variant.url != currentAssetURL?.absoluteString,
                  let url = URL(string: variant.url) else { return }
            let resume = currentTime
            let shouldPlay = autoPlayOnReady || isPlaying
            beginPlayback(url: url, startAt: resume, autoPlay: shouldPlay)
        } else {
            currentItem?.preferredPeakBitRate = peakBitRate(for: preferredQuality)
        }
    }

    // MARK: Settings and SponsorBlock

    func applySettings(_ newSettings: AppSettings) {
        let previous = settings
        settings = newSettings
        let channelId = resolvedInfo?.channelId ?? ""
        if newSettings.defaultSpeed != previous.defaultSpeed
            || newSettings.rememberSpeedPerChannel != previous.rememberSpeedPerChannel
            || newSettings.speedByChannel[channelId] != previous.speedByChannel[channelId] {
            playbackRate = Float(max(0.25, min(newSettings.speed(for: channelId), 3.0)))
        }
        if newSettings.preferredQuality != previous.preferredQuality {
            setQuality(newSettings.preferredQuality)
        }
        if !newSettings.sbEnabled {
            pendingSkip = nil
            sponsorTask?.cancel()
            segments = []
        } else if previous.sbServer != newSettings.sbServer || previous.sbActions != newSettings.sbActions || previous.sbMinDuration != newSettings.sbMinDuration {
            reloadSponsorSegments()
        }
        if !newSettings.backgroundPlay {
            // Nothing to stop unless the app moves to the background; handled by the notification observer.
        }
    }

    private func reloadSponsorSegments() {
        guard settings.sbEnabled, let videoId = resolvedInfo?.id, !videoId.isEmpty else { return }
        let categories = SponsorCategory.all.map { $0.key }.filter { settings.sbAction(for: $0) != .off }
        guard !categories.isEmpty else {
            segments = []
            return
        }
        let server = settings.sbServer
        let minimum = settings.sbMinDuration
        sponsorTask?.cancel()
        sponsorTask = Task { [weak self] in
            guard let fetched = try? await SponsorBlockService.shared.segments(videoID: videoId, server: server, categories: categories) else { return }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self = self, self.resolvedInfo?.id == videoId else { return }
                self.segments = fetched.filter { $0.duration >= minimum }
            }
        }
    }

    private func evaluateSponsorBlock(at time: Double) {
        guard settings.sbEnabled, !segments.isEmpty else {
            if pendingSkip != nil { pendingSkip = nil }
            return
        }
        var nextPending: SponsorSegment?
        for segment in segments {
            let action = settings.sbAction(for: segment.category)
            guard action != .off else { continue }
            let inside = time >= segment.startTime - 0.15 && time < segment.endTime - 0.35
            guard inside else { continue }
            if action == .skip, segment.isSkip, segment.duration >= settings.sbMinDuration {
                if !handledSkips.contains(segment.id) {
                    handledSkips.insert(segment.id)
                    seek(to: segment.endTime)
                    markSponsorViewed(segment)
                    return
                }
            } else if action == .ask || (action == .skip && !segment.isSkip) {
                if !handledSkips.contains(segment.id), nextPending == nil {
                    nextPending = segment
                }
            }
        }
        if pendingSkip?.id != nextPending?.id {
            pendingSkip = nextPending
        }
    }

    /// Skips the segment the "Skip" prompt is offering.
    func skipPendingSegment() {
        guard let segment = pendingSkip else { return }
        handledSkips.insert(segment.id)
        pendingSkip = nil
        seek(to: segment.endTime)
        markSponsorViewed(segment)
    }

    func dismissPendingSegment() {
        guard let segment = pendingSkip else { return }
        handledSkips.insert(segment.id)
        pendingSkip = nil
    }

    private func markSponsorViewed(_ segment: SponsorSegment) {
        guard segment.isSkip, !segment.uuid.isEmpty else { return }
        let server = settings.sbServer
        let userID = settings.sbUserID
        Task { await SponsorBlockService.shared.markViewed(server: server, uuid: segment.uuid, userID: userID) }
    }

    // MARK: Captions

    func selectCaption(_ track: CaptionTrack?) {
        captionTask?.cancel()
        selectedCaption = track
        captionCues = []
        captionText = nil
        guard let track = track else { return }
        let headers = streamHeaders
        captionTask = Task { [weak self] in
            let text = try? await HTTPClient.shared.getText(track.url, headers: headers)
            guard !Task.isCancelled else { return }
            let cues = text.map { CaptionParser.parse($0) } ?? []
            guard let self = self, self.selectedCaption == track else { return }
            self.captionCues = cues
            self.updateCaption(at: self.currentTime)
        }
    }

    private func updateCaption(at time: Double) {
        guard selectedCaption != nil, !captionCues.isEmpty else {
            if captionText != nil { captionText = nil }
            return
        }
        var found: String?
        for cue in captionCues {
            if time >= cue.start && time < cue.end {
                found = cue.text
                break
            }
            if cue.start > time { break }
        }
        if captionText != found {
            captionText = found
        }
    }

    // MARK: Time updates and history

    private func tick(_ seconds: Double) {
        guard hasStarted, currentItem != nil else { return }
        if seconds.isFinite {
            currentTime = max(0, seconds)
        }
        if let item = currentItem {
            let itemDuration = item.duration.seconds
            if !isLive, itemDuration.isFinite, itemDuration > 0, abs(itemDuration - duration) > 0.5 {
                duration = itemDuration
            }
        }
        if let pending = pendingSkip, !(currentTime >= pending.startTime - 0.15 && currentTime < pending.endTime - 0.35) {
            pendingSkip = nil
        }
        // Let segments be skipped again after the user rewinds before them.
        if !segments.isEmpty {
            for segment in segments where handledSkips.contains(segment.id) && currentTime < segment.startTime - 2 {
                handledSkips.remove(segment.id)
            }
        }
        evaluateSponsorBlock(at: currentTime)
        updateCaption(at: currentTime)
        if !isLive, duration > 0, Date().timeIntervalSince(lastSavedAt) >= 5 {
            saveProgress(completed: false)
        }
    }

    private func progressVideo() -> VideoItem {
        var video = placeholder
        if let resolved = resolvedInfo {
            if video.title.isEmpty { video.title = resolved.title }
            if video.channelName.isEmpty { video.channelName = resolved.channelName }
            if video.channelId.isEmpty { video.channelId = resolved.channelId }
            if video.durationSec == 0 { video.durationSec = resolved.durationSec }
            if video.thumbnail.isEmpty { video.thumbnail = resolved.thumbnail }
            video.isLive = isLive
        }
        return video
    }

    private func saveProgress(completed: Bool) {
        guard settings.saveWatchHistory, let library = library, !placeholder.id.isEmpty else { return }
        let effectiveDuration = duration > 1 ? duration : Double(progressVideo().durationSec)
        guard effectiveDuration > 1 else { return }
        lastSavedAt = Date()
        library.recordProgress(video: progressVideo(), position: currentTime, duration: effectiveDuration, completed: completed)
    }

    private func handleEnded() {
        currentTime = duration
        if !isLive { saveProgress(completed: true) }
        if settings.loop {
            seek(to: 0)
            autoPlayOnReady = true
            play()
        } else {
            autoPlayOnReady = false
            onEnded?()
        }
    }

    // MARK: Audio session and remote controls

    #if os(iOS)
    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.play() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayPause() }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [10]
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.skip(by: 10) }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.skip(by: -10) }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let position = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor [weak self] in self?.seek(to: position.positionTime) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard hasStarted, currentItem != nil else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var nowPlaying: [String: Any] = [
            MPMediaItemPropertyTitle: progressVideo().title,
            MPMediaItemPropertyArtist: progressVideo().channelName,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(playbackRate) : 0.0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
        ]
        if duration > 0 {
            nowPlaying[MPMediaItemPropertyPlaybackDuration] = duration
        }
        if isLive {
            nowPlaying[MPNowPlayingInfoPropertyIsLiveStream] = true
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlaying
    }
    #else
    private func updateNowPlaying() {}
    #endif
}
