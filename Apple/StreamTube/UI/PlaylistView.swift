import SwiftUI

struct PlaylistView: View {
    let playlistId: String

    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore

    @State private var details: PlaylistDetails?
    @State private var videos: [VideoItem] = []
    @State private var continuation: String?
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var didLoad = false
    @State private var generation = 0
    @State private var descriptionExpanded = false

    private let api = YouTubeAPI.shared

    private var settings: AppSettings { settingsStore.settings }

    private var options: InnerTubeRequestOptions {
        InnerTubeRequestOptions(language: settings.apiLanguage, region: settings.apiRegion)
    }

    private var displayedVideos: [VideoItem] {
        libraryStore.filter(videos.map { ContentItem.video($0) }, settings: settings).compactMap { $0.video }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if let details = details {
                    header(details)
                    content
                } else if isLoading {
                    LoadingView(text: "Loading playlist…")
                } else if let errorMessage = errorMessage {
                    ErrorStateView(message: errorMessage) {
                        Task { await load(force: true) }
                    }
                } else {
                    EmptyStateView(
                        systemImage: "play.square.stack",
                        title: "Playlist unavailable",
                        message: "This playlist couldn't be loaded. It may be private or removed."
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(details?.name ?? "Playlist")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await load(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(isLoading)
                .accessibilityLabel("Refresh playlist")
            }
        }
        .task {
            if !didLoad {
                didLoad = true
                await load(force: false)
            }
        }
    }

    // MARK: Header

    private func header(_ details: PlaylistDetails) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ThumbnailView(
                url: details.thumbnail ?? videos.first?.thumbnail,
                durationText: countLabel(details)
            )
            .frame(maxWidth: 420, alignment: .leading)

            Text(details.name.isEmpty ? "Playlist" : details.name)
                .font(.title2.weight(.bold))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                if let uploaderId = details.uploaderId, !uploaderId.isEmpty {
                    NavigationLink(value: Route.channel(id: uploaderId)) {
                        HStack(spacing: 5) {
                            Image(systemName: "person.circle")
                            Text(details.uploader.isEmpty ? "View channel" : details.uploader)
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                } else if !details.uploader.isEmpty {
                    Text(details.uploader)
                        .font(.subheadline.weight(.semibold))
                }
                if let count = countLabel(details) {
                    Text(count)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if !details.description.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(details.description)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(descriptionExpanded ? nil : 4)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if details.description.count > 220 || details.description.filter({ $0 == "\n" }).count >= 3 {
                        Button(descriptionExpanded ? "Show less" : "Show more") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                descriptionExpanded.toggle()
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()
        }
    }

    private func countLabel(_ details: PlaylistDetails) -> String? {
        if details.count >= 0 { return "\(details.count) videos" }
        if !videos.isEmpty { return "\(videos.count) videos loaded" }
        return nil
    }

    // MARK: Videos

    @ViewBuilder
    private var content: some View {
        if isLoading && videos.isEmpty {
            LoadingView(text: "Loading videos…")
        } else if let errorMessage = errorMessage, videos.isEmpty {
            ErrorStateView(message: errorMessage) {
                Task { await load(force: true) }
            }
        } else if displayedVideos.isEmpty {
            EmptyStateView(
                systemImage: "rectangle.stack",
                title: "No videos to show",
                message: videos.isEmpty
                    ? "This playlist doesn't contain any playable videos."
                    : "Your content filters hid every video in this playlist. You can adjust them in Settings."
            )
        } else {
            let visible = displayedVideos
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(Array(visible.enumerated()), id: \.offset) { index, video in
                    HStack(alignment: .top, spacing: 6) {
                        Text("\(index + 1)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 26, alignment: .trailing)
                            .padding(.top, 4)
                        VideoRow(video: video)
                    }
                    .onAppear {
                        if index == visible.count - 1 {
                            Task { await loadMore() }
                        }
                    }
                }
            }
            if isLoadingMore {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else if continuation == nil, !videos.isEmpty {
                Text("You've reached the end of the playlist.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
        }
    }

    // MARK: Loading

    @MainActor
    private func load(force: Bool) async {
        if isLoading && !force { return }
        generation += 1
        let gen = generation
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        let requestOptions = options
        do {
            let result = try await api.playlist(playlistId: playlistId, options: requestOptions)
            guard gen == generation else { return }
            details = result
            videos = result.items
            continuation = result.continuation
            errorMessage = nil
            if force { descriptionExpanded = false }
        } catch {
            guard gen == generation else { return }
            if details == nil {
                errorMessage = error.localizedDescription
            }
        }
        if gen == generation {
            isLoading = false
        }
    }

    @MainActor
    private func loadMore() async {
        guard !isLoading, !isLoadingMore, let token = continuation, !token.isEmpty else { return }
        let gen = generation
        let requestOptions = options
        isLoadingMore = true
        do {
            let page = try await api.playlistContinuation(token, options: requestOptions)
            guard gen == generation else { return }
            let nextVideos = page.items.compactMap { $0.video }
            videos.append(contentsOf: nextVideos)
            if let next = page.continuation, next != token {
                continuation = next
            } else {
                continuation = nil
            }
        } catch {
            // Keep the loaded videos; scrolling to the end tries again.
        }
        if gen == generation {
            isLoadingMore = false
        }
    }
}
