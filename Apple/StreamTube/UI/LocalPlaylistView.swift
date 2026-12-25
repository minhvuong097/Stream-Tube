import SwiftUI

struct LocalPlaylistView: View {
    let playlistID: UUID

    @EnvironmentObject private var libraryStore: LibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var showRename = false
    @State private var renameText = ""
    @State private var showDeleteConfirm = false

    private var playlist: LocalPlaylist? {
        libraryStore.playlist(id: playlistID)
    }

    var body: some View {
        Group {
            if let playlist = playlist {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        header(playlist)
                        if playlist.items.isEmpty {
                            EmptyStateView(
                                systemImage: playlist.systemIcon,
                                title: "No videos yet",
                                message: "Use the Save button on any watch screen to add videos to “\(playlist.name)”."
                            )
                        } else {
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(Array(playlist.items.enumerated()), id: \.element.id) { index, video in
                                    HStack(alignment: .top, spacing: 6) {
                                        Text("\(index + 1)")
                                            .font(.subheadline.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                            .frame(width: 26, alignment: .trailing)
                                            .padding(.top, 4)
                                        VideoRow(video: video, removeLabel: "Remove from playlist") {
                                            libraryStore.removeFromPlaylist(playlistID, videoId: video.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .frame(maxWidth: 1000)
                    .frame(maxWidth: .infinity)
                }
            } else {
                EmptyStateView(
                    systemImage: "list.bullet",
                    title: "Playlist not found",
                    message: "This playlist may have been deleted."
                )
            }
        }
        .navigationTitle(playlist?.name ?? "Playlist")
        .toolbar {
            if let playlist = playlist, !playlist.isSystem {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            renameText = playlist.name
                            showRename = true
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Label("Delete playlist", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Playlist options")
                }
            }
        }
        .alert("Rename playlist", isPresented: $showRename) {
            TextField("Playlist name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                libraryStore.renamePlaylist(playlistID, name: renameText)
            }
        }
        .confirmationDialog("Delete this playlist?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete playlist", role: .destructive) {
                libraryStore.deletePlaylist(playlistID)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only the playlist is removed. Its videos stay in your history and downloads.")
        }
    }

    private func header(_ playlist: LocalPlaylist) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: playlist.systemIcon)
                    .font(.title2)
                    .foregroundStyle(.tint)
                Text(playlist.name)
                    .font(.title2.weight(.bold))
                    .lineLimit(2)
            }
            Text("\(playlist.items.count) video\(playlist.items.count == 1 ? "" : "s") • \(playlist.isSystem ? "Built-in playlist" : "Updated \(Parsing.relativeText(playlist.updatedAt))")")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }
}

struct HistoryView: View {
    @EnvironmentObject private var libraryStore: LibraryStore
    @State private var showClearConfirm = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if libraryStore.data.history.isEmpty {
                    EmptyStateView(
                        systemImage: "clock.arrow.circlepath",
                        title: "No watch history",
                        message: "Videos you watch appear here with your progress, so you can pick up where you left off."
                    )
                } else {
                    ForEach(libraryStore.data.history) { record in
                        VideoRow(
                            video: record.videoItem,
                            progress: record.progress,
                            removeLabel: "Remove from history",
                            onRemove: { libraryStore.removeHistory(videoId: record.videoId) }
                        )
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Label("Clear history", systemImage: "trash")
                }
                .disabled(libraryStore.data.history.isEmpty)
            }
        }
        .confirmationDialog("Clear your watch history?", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) {
                libraryStore.clearHistory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every resume position stored on this device is removed. This does not change your YouTube history.")
        }
    }
}
