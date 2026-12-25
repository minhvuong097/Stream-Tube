import SwiftUI

extension LocalPlaylist {
    var systemIcon: String {
        if id == Self.watchLaterID { return "clock.fill" }
        if id == Self.likedID { return "hand.thumbsup.fill" }
        if id == Self.favoritesID { return "star.fill" }
        return "list.bullet"
    }
}

struct LibraryView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore
    @EnvironmentObject private var accountStore: AccountStore
    @EnvironmentObject private var downloadManager: DownloadManager

    @State private var showNewPlaylist = false
    @State private var newPlaylistName = ""

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                accountCard
                continueSection
                playlistsSection
                historySection
                downloadsRow
                settingsRow
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: 1300)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Library")
        .alert("New playlist", isPresented: $showNewPlaylist) {
            TextField("Playlist name", text: $newPlaylistName)
            Button("Cancel", role: .cancel) { newPlaylistName = "" }
            Button("Create") {
                libraryStore.createPlaylist(name: newPlaylistName)
                newPlaylistName = ""
            }
        } message: {
            Text("Give your playlist a name. You can add videos to it from any watch screen.")
        }
    }

    // MARK: Account

    private var accountCard: some View {
        NavigationLink(value: Route.account) {
            HStack(spacing: 14) {
                RemoteAvatar(
                    url: accountStore.account?.avatar,
                    size: 54,
                    name: accountStore.account?.name ?? "Account"
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text(accountStore.account?.name ?? "Sign in to YouTube")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(accountStore.isSignedIn
                         ? (accountStore.account?.handle ?? "Likes, subscriptions and personalized feeds are synced.")
                         : "Connect your account to sync subscriptions, likes and your home feed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .cardBackground()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Continue watching

    @ViewBuilder
    private var continueSection: some View {
        let records = Array(libraryStore.continueWatching.prefix(12))
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Continue watching").font(.title3.weight(.bold))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(records) { record in
                            ContinueWatchingCard(record: record)
                        }
                    }
                }
            }
        }
    }

    // MARK: Playlists

    private var playlistsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Playlists").font(.title3.weight(.bold))
                Spacer()
                Button {
                    newPlaylistName = ""
                    showNewPlaylist = true
                } label: {
                    Label("New playlist", systemImage: "plus")
                }
                .font(.subheadline)
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 230, maximum: 360), spacing: 16, alignment: .top)],
                alignment: .leading,
                spacing: 18
            ) {
                ForEach(libraryStore.data.playlists) { playlist in
                    LocalPlaylistCard(playlist: playlist)
                }
            }
        }
    }

    // MARK: History

    @ViewBuilder
    private var historySection: some View {
        if !libraryStore.data.history.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("History").font(.title3.weight(.bold))
                    Spacer()
                    NavigationLink(value: Route.history) {
                        Text("See all").font(.subheadline)
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(libraryStore.data.history.prefix(4)) { record in
                        VideoRow(
                            video: record.videoItem,
                            progress: record.progress,
                            onRemove: { libraryStore.removeHistory(videoId: record.videoId) }
                        )
                    }
                }
            }
        }
    }

    // MARK: Downloads and settings

    private var downloadsRow: some View {
        NavigationLink(value: Route.downloads) {
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Downloads").font(.headline).foregroundStyle(.primary)
                    Text(downloadSummary).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(14)
            .cardBackground()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var downloadSummary: String {
        let items = downloadManager.items
        let active = items.filter { $0.status == .downloading || $0.status == .queued }.count
        let done = items.filter { $0.status == .completed }.count
        var parts: [String] = []
        if active > 0 { parts.append("\(active) in progress") }
        if done > 0 { parts.append("\(done) available offline") }
        if parts.isEmpty { return "Save videos and audio to watch without a connection." }
        return parts.joined(separator: " • ")
    }

    private var settingsRow: some View {
        NavigationLink(value: Route.settings) {
            HStack(spacing: 14) {
                Image(systemName: "gearshape.fill")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Settings").font(.headline).foregroundStyle(.primary)
                    Text("Playback, SponsorBlock, DeArrow, filters, downloads and network.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(14)
            .cardBackground()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct LocalPlaylistCard: View {
    let playlist: LocalPlaylist

    var body: some View {
        NavigationLink(value: Route.localPlaylist(id: playlist.id)) {
            VStack(alignment: .leading, spacing: 8) {
                ThumbnailView(
                    url: playlist.items.first?.thumbnail,
                    durationText: "\(playlist.items.count) video\(playlist.items.count == 1 ? "" : "s")"
                )
                .overlay(alignment: .bottomLeading) {
                    Image(systemName: playlist.systemIcon)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(Color.black.opacity(0.65))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .padding(6)
                }
                Text(playlist.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(playlist.isSystem ? "Built-in playlist" : "Updated \(Parsing.relativeText(playlist.updatedAt))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
