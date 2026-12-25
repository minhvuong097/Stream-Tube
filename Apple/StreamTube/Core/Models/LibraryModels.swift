import Foundation

struct Subscription: Codable, Hashable, Identifiable, Sendable {
    var channelId: String
    var name: String
    var avatar: String?
    var subscribedAt: Date = Date()

    var id: String { channelId }
    var url: String { "https://www.youtube.com/channel/\(channelId)" }

    var channelItem: ChannelItem {
        ChannelItem(id: channelId, name: name, avatar: avatar)
    }
}

struct WatchRecord: Codable, Hashable, Identifiable, Sendable {
    var videoId: String
    var title: String
    var channelName: String
    var channelId: String
    var thumbnail: String
    var durationSec: Int
    var watchedAt: Date
    var positionSec: Double
    var completed: Bool
    var isShort: Bool
    var isLive: Bool

    var id: String { videoId }

    var progress: Double {
        guard durationSec > 0 else { return 0 }
        return min(max(positionSec / Double(durationSec), 0), 1)
    }

    var videoItem: VideoItem {
        VideoItem(
            id: videoId,
            title: title,
            channelName: channelName,
            channelId: channelId,
            thumbnail: thumbnail,
            durationSec: durationSec,
            isLive: isLive,
            isShort: isShort
        )
    }
}

struct LocalPlaylist: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var items: [VideoItem]

    static let watchLaterID = UUID(uuidString: "A0000000-0000-0000-0000-000000000001")!
    static let likedID = UUID(uuidString: "A0000000-0000-0000-0000-000000000002")!
    static let favoritesID = UUID(uuidString: "A0000000-0000-0000-0000-000000000003")!

    static let systemIDs: Set<UUID> = [watchLaterID, likedID, favoritesID]

    var isSystem: Bool { Self.systemIDs.contains(id) }

    static func systemPlaylists(now: Date = Date()) -> [LocalPlaylist] {
        [
            LocalPlaylist(id: watchLaterID, name: "Watch later", createdAt: now, updatedAt: now, items: []),
            LocalPlaylist(id: likedID, name: "Liked videos", createdAt: now, updatedAt: now, items: []),
            LocalPlaylist(id: favoritesID, name: "Favorites", createdAt: now, updatedAt: now, items: []),
        ]
    }
}

struct SearchRecord: Codable, Hashable, Identifiable, Sendable {
    var id: UUID = UUID()
    var query: String
    var searchedAt: Date = Date()
}

struct BlockedChannel: Codable, Hashable, Identifiable, Sendable {
    var channelId: String
    var name: String
    var blockedAt: Date = Date()
    var id: String { channelId }
}

struct LibraryData: Codable, Equatable, Sendable {
    var schemaVersion: Int = 1
    var subscriptions: [Subscription] = []
    var history: [WatchRecord] = []
    var playlists: [LocalPlaylist] = []
    var searches: [SearchRecord] = []
    var blockedChannels: [BlockedChannel] = []
}

enum DownloadStatus: String, Codable, Sendable {
    case queued, downloading, completed, failed, cancelled
}

struct DownloadItem: Codable, Hashable, Identifiable, Sendable {
    var id: UUID = UUID()
    var videoId: String
    var title: String
    var channelName: String
    var thumbnail: String
    var durationSec: Int
    var qualityHeight: Int
    var audioOnly: Bool
    var contentLanguage: String = "en"
    var contentRegion: String = "US"
    var status: DownloadStatus = .queued
    var progress: Double = 0
    var localPlaylistName: String?
    var fileSizeBytes: Int64 = 0
    var errorMessage: String?
    var createdAt: Date = Date()
    var completedAt: Date?

    var videoItem: VideoItem {
        VideoItem(
            id: videoId,
            title: title,
            channelName: channelName,
            thumbnail: thumbnail,
            durationSec: durationSec
        )
    }

    var hasLocalFile: Bool {
        status == .completed && localPlaylistName != nil
    }
}
