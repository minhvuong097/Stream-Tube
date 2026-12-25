import SwiftUI

/// Every pushable screen in the app. Tabs and the macOS sidebar pick roots;
/// anything else is pushed onto a NavigationStack with `RouteView`.
enum Route: Hashable, Identifiable {
    case watch(id: String, start: Int)
    case channel(id: String)
    case channelLink(url: String)
    case playlist(id: String)
    case localPlaylist(id: UUID)
    case history
    case downloads
    case account
    case settings

    var id: String {
        switch self {
        case .watch(let id, let start): return "watch:\(id):\(start)"
        case .channel(let id): return "channel:\(id)"
        case .channelLink(let url): return "channelLink:\(url)"
        case .playlist(let id): return "playlist:\(id)"
        case .localPlaylist(let id): return "localPlaylist:\(id.uuidString)"
        case .history: return "history"
        case .downloads: return "downloads"
        case .account: return "account"
        case .settings: return "settings"
        }
    }

    static func from(_ link: ResolvedLink) -> Route {
        switch link {
        case .video(let id, let start): return .watch(id: id, start: start)
        case .channel(let id): return .channel(id: id)
        case .channelURL(let url): return .channelLink(url: url)
        case .playlist(let id): return .playlist(id: id)
        }
    }
}

struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .watch(let id, let start):
            WatchView(videoId: id, startSeconds: start)
        case .channel(let id):
            ChannelView(reference: .id(id))
        case .channelLink(let url):
            ChannelView(reference: .url(url))
        case .playlist(let id):
            PlaylistView(playlistId: id)
        case .localPlaylist(let id):
            LocalPlaylistView(playlistID: id)
        case .history:
            HistoryView()
        case .downloads:
            DownloadsView()
        case .account:
            AccountView()
        case .settings:
            SettingsView()
        }
    }
}

extension View {
    /// Registers every Route destination. Attach once per NavigationStack root.
    func streamTubeDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            RouteView(route: route)
        }
    }
}
