import Foundation
import Combine

/// The on-device library: subscriptions, watch history with resume positions,
/// playlists, search history and blocked channels. Everything lives in one JSON
/// file under Application Support.
@MainActor
final class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    @Published var data: LibraryData {
        didSet {
            guard !isLoading else { return }
            save()
        }
    }

    private var isLoading = false

    init() {
        isLoading = true
        defer { isLoading = false }
        var loaded = LibraryData()
        if let raw = try? Data(contentsOf: AppPaths.libraryFile),
           let decoded = try? JSONPersistence.decodeMergingDefaults(LibraryData.self, from: raw, defaults: LibraryData()) {
            loaded = decoded
        }
        // The three built-in playlists always exist, in a fixed order.
        var playlists = LocalPlaylist.systemPlaylists()
        for playlist in loaded.playlists where !playlist.isSystem {
            playlists.append(playlist)
        }
        for system in LocalPlaylist.systemPlaylists() {
            if let existing = loaded.playlists.first(where: { $0.id == system.id }) {
                if let index = playlists.firstIndex(where: { $0.id == system.id }) {
                    playlists[index] = existing
                }
            }
        }
        loaded.playlists = playlists
        data = loaded
    }

    private func save() {
        do {
            try JSONPersistence.write(data, to: AppPaths.libraryFile)
        } catch {
            #if DEBUG
            print("[StreamTube] Could not save library: \(error)")
            #endif
        }
    }

    private func update(_ change: (inout LibraryData) -> Void) {
        var copy = data
        change(&copy)
        data = copy
    }

    // MARK: Subscriptions

    func isSubscribed(_ channelId: String) -> Bool {
        !channelId.isEmpty && data.subscriptions.contains { $0.channelId == channelId }
    }

    func subscribe(_ channel: ChannelItem) {
        guard !channel.id.isEmpty else { return }
        update { library in
            if let index = library.subscriptions.firstIndex(where: { $0.channelId == channel.id }) {
                library.subscriptions[index].name = channel.name
                library.subscriptions[index].avatar = channel.avatar ?? library.subscriptions[index].avatar
            } else {
                library.subscriptions.insert(
                    Subscription(channelId: channel.id, name: channel.name, avatar: channel.avatar),
                    at: 0
                )
            }
        }
    }

    func unsubscribe(_ channelId: String) {
        update { library in
            library.subscriptions.removeAll { $0.channelId == channelId }
        }
    }

    func toggleSubscription(_ channel: ChannelItem) {
        if isSubscribed(channel.id) {
            unsubscribe(channel.id)
        } else {
            subscribe(channel)
        }
    }

    // MARK: History and resume positions

    func historyRecord(for videoId: String) -> WatchRecord? {
        data.history.first { $0.videoId == videoId }
    }

    /// Resume position in seconds, when there is unfinished progress worth restoring.
    func resumePosition(for videoId: String) -> Double? {
        guard let record = historyRecord(for: videoId), !record.completed, !record.isLive,
              record.positionSec > 5, record.durationSec > 0 else { return nil }
        let remaining = Double(record.durationSec) - record.positionSec
        guard remaining > 10 else { return nil }
        return record.positionSec
    }

    /// Records playback progress. Called every few seconds while watching.
    func recordProgress(video: VideoItem, position: Double, duration: Double, completed: Bool? = nil) {
        let videoId = video.id
        guard !videoId.isEmpty else { return }
        let effectiveDuration = duration > 1 ? duration : Double(video.durationSec)
        let isCompleted = completed ?? (effectiveDuration > 0 && position >= effectiveDuration * 0.95)
        update { library in
            let existingIndex = library.history.firstIndex { $0.videoId == videoId }
            let existing = existingIndex.map { library.history[$0] }
            let record = WatchRecord(
                videoId: videoId,
                title: video.title.isEmpty ? (existing?.title ?? "") : video.title,
                channelName: video.channelName.isEmpty ? (existing?.channelName ?? "") : video.channelName,
                channelId: video.channelId.isEmpty ? (existing?.channelId ?? "") : video.channelId,
                thumbnail: video.thumbnail.isEmpty ? (existing?.thumbnail ?? VideoItem.thumbnail(for: videoId)) : video.thumbnail,
                durationSec: effectiveDuration > 1 ? Int(effectiveDuration) : (existing?.durationSec ?? video.durationSec),
                watchedAt: Date(),
                positionSec: isCompleted ? (effectiveDuration > 1 ? effectiveDuration : position) : max(0, position),
                completed: isCompleted,
                isShort: video.isShort || (existing?.isShort ?? false),
                isLive: video.isLive || (existing?.isLive ?? false)
            )
            if let index = existingIndex {
                library.history.remove(at: index)
            }
            library.history.insert(record, at: 0)
            if library.history.count > 300 {
                library.history = Array(library.history.prefix(300))
            }
        }
    }

    /// Records a visit so a video appears in history even before playback starts.
    func touchHistory(video: VideoItem) {
        guard !video.id.isEmpty else { return }
        let existing = historyRecord(for: video.id)
        guard existing == nil else {
            // Refresh the timestamp without losing progress.
            update { library in
                if let index = library.history.firstIndex(where: { $0.videoId == video.id }) {
                    let old = library.history[index]
                    library.history.remove(at: index)
                    var updated = old
                    updated.watchedAt = Date()
                    if updated.title.isEmpty { updated.title = video.title }
                    if updated.channelName.isEmpty { updated.channelName = video.channelName }
                    if updated.channelId.isEmpty { updated.channelId = video.channelId }
                    library.history.insert(updated, at: 0)
                }
            }
            return
        }
        update { library in
            library.history.insert(
                WatchRecord(
                    videoId: video.id,
                    title: video.title,
                    channelName: video.channelName,
                    channelId: video.channelId,
                    thumbnail: video.thumbnail.isEmpty ? VideoItem.thumbnail(for: video.id) : video.thumbnail,
                    durationSec: video.durationSec,
                    watchedAt: Date(),
                    positionSec: 0,
                    completed: false,
                    isShort: video.isShort,
                    isLive: video.isLive
                ),
                at: 0
            )
            if library.history.count > 300 { library.history = Array(library.history.prefix(300)) }
        }
    }

    func removeHistory(videoId: String) {
        update { $0.history.removeAll { $0.videoId == videoId } }
    }

    func clearHistory() {
        update { $0.history.removeAll() }
    }

    var continueWatching: [WatchRecord] {
        data.history.filter { record in
            !record.completed && !record.isLive && record.durationSec > 0
                && record.positionSec > 5 && record.positionSec < Double(record.durationSec) - 10
        }
    }

    // MARK: Playlists

    func playlist(id: UUID) -> LocalPlaylist? {
        data.playlists.first { $0.id == id }
    }

    func addToPlaylist(_ playlistID: UUID, video: VideoItem) {
        update { library in
            guard let index = library.playlists.firstIndex(where: { $0.id == playlistID }) else { return }
            if !library.playlists[index].items.contains(where: { $0.id == video.id }) {
                library.playlists[index].items.insert(video, at: 0)
                library.playlists[index].updatedAt = Date()
            }
        }
    }

    func removeFromPlaylist(_ playlistID: UUID, videoId: String) {
        update { library in
            guard let index = library.playlists.firstIndex(where: { $0.id == playlistID }) else { return }
            library.playlists[index].items.removeAll { $0.id == videoId }
            library.playlists[index].updatedAt = Date()
        }
    }

    func contains(_ playlistID: UUID, videoId: String) -> Bool {
        playlist(id: playlistID)?.items.contains { $0.id == videoId } ?? false
    }

    @discardableResult
    func toggleInPlaylist(_ playlistID: UUID, video: VideoItem) -> Bool {
        if contains(playlistID, videoId: video.id) {
            removeFromPlaylist(playlistID, videoId: video.id)
            return false
        }
        addToPlaylist(playlistID, video: video)
        return true
    }

    @discardableResult
    func createPlaylist(name: String) -> LocalPlaylist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let playlist = LocalPlaylist(
            id: UUID(),
            name: trimmed.isEmpty ? "New playlist" : trimmed,
            createdAt: Date(),
            updatedAt: Date(),
            items: []
        )
        update { $0.playlists.append(playlist) }
        return playlist
    }

    func renamePlaylist(_ playlistID: UUID, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        update { library in
            guard let index = library.playlists.firstIndex(where: { $0.id == playlistID }) else { return }
            library.playlists[index].name = trimmed
            library.playlists[index].updatedAt = Date()
        }
    }

    func deletePlaylist(_ playlistID: UUID) {
        guard !LocalPlaylist.systemIDs.contains(playlistID) else { return }
        update { $0.playlists.removeAll { $0.id == playlistID && !$0.isSystem } }
    }

    var userPlaylists: [LocalPlaylist] {
        data.playlists.filter { !$0.isSystem }
    }

    var watchLater: LocalPlaylist? { playlist(id: LocalPlaylist.watchLaterID) }
    var liked: LocalPlaylist? { playlist(id: LocalPlaylist.likedID) }
    var favorites: LocalPlaylist? { playlist(id: LocalPlaylist.favoritesID) }

    // MARK: Search history

    func addSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        update { library in
            library.searches.removeAll { $0.query.caseInsensitiveCompare(trimmed) == .orderedSame }
            library.searches.insert(SearchRecord(query: trimmed), at: 0)
            if library.searches.count > 40 { library.searches = Array(library.searches.prefix(40)) }
        }
    }

    func removeSearch(_ id: UUID) {
        update { $0.searches.removeAll { $0.id == id } }
    }

    func clearSearches() {
        update { $0.searches.removeAll() }
    }

    // MARK: Blocked channels

    func isBlocked(_ channelId: String) -> Bool {
        !channelId.isEmpty && data.blockedChannels.contains { $0.channelId == channelId }
    }

    func blockChannel(_ channel: ChannelItem) {
        guard !channel.id.isEmpty, !isBlocked(channel.id) else { return }
        update { library in
            library.blockedChannels.append(BlockedChannel(channelId: channel.id, name: channel.name))
        }
    }

    func blockChannel(id: String, name: String) {
        guard !id.isEmpty, !isBlocked(id) else { return }
        update { library in
            library.blockedChannels.append(BlockedChannel(channelId: id, name: name))
        }
    }

    func unblockChannel(_ channelId: String) {
        update { $0.blockedChannels.removeAll { $0.channelId == channelId } }
    }

    // MARK: Filtering feeds

    /// Applies the user's content filters to any list of items.
    func filter(_ items: [ContentItem], settings: AppSettings) -> [ContentItem] {
        let keywords = settings.blockedKeywords
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        let notInterested = Set(settings.notInterested)
        return items.filter { item in
            switch item {
            case .video(let video):
                if settings.hideShorts && video.isShort { return false }
                if settings.hideLive && video.isLive { return false }
                if settings.hideUpcoming && video.isUpcoming { return false }
                if !video.channelId.isEmpty && isBlocked(video.channelId) { return false }
                if notInterested.contains(video.id) { return false }
                if settings.hideWatched, let record = historyRecord(for: video.id), record.completed { return false }
                if !keywords.isEmpty {
                    let haystack = (video.title + " " + video.channelName).lowercased()
                    if keywords.contains(where: { haystack.contains($0) }) { return false }
                }
                return true
            case .channel(let channel):
                if isBlocked(channel.id) { return false }
                if !keywords.isEmpty, keywords.contains(where: { channel.name.lowercased().contains($0) }) { return false }
                return true
            case .playlist(let playlist):
                if !keywords.isEmpty, keywords.contains(where: { playlist.name.lowercased().contains($0) }) { return false }
                return true
            }
        }
    }

    /// Remembers a "not interested" video so it disappears from feeds.
    func markNotInterested(_ videoId: String, settingsStore: SettingsStore) {
        guard !videoId.isEmpty, !settingsStore.settings.notInterested.contains(videoId) else { return }
        settingsStore.update { settings in
            settings.notInterested.append(videoId)
            if settings.notInterested.count > 500 {
                settings.notInterested = Array(settings.notInterested.suffix(500))
            }
        }
    }
}
