import SwiftUI

/// A local subscription feed: every subscribed channel's Atom upload feed is
/// fetched in parallel, merged and sorted newest first.
struct SubscriptionsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore
    @EnvironmentObject private var accountStore: AccountStore

    @State private var videos: [VideoItem] = []
    @State private var isLoading = false
    @State private var isSyncing = false
    @State private var didLoad = false
    @State private var generation = 0
    @State private var feedError: String?
    @State private var notice: String?

    private var options: InnerTubeRequestOptions {
        InnerTubeRequestOptions(language: settingsStore.settings.apiLanguage, region: settingsStore.settings.apiRegion)
    }

    private var subscriptions: [Subscription] {
        libraryStore.data.subscriptions
    }

    private var displayed: [VideoItem] {
        libraryStore.filter(videos.map { ContentItem.video($0) }, settings: settingsStore.settings).compactMap { $0.video }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if subscriptions.isEmpty {
                    emptyState
                } else {
                    channelStrip
                    if let notice = notice {
                        Text(notice)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                    }
                    if isLoading && videos.isEmpty {
                        LoadingView(text: "Loading subscriptions…")
                    } else if let feedError = feedError, displayed.isEmpty {
                        ErrorStateView(message: feedError) { Task { await loadFeed(force: true) } }
                    } else if displayed.isEmpty {
                        EmptyStateView(
                            systemImage: "play.rectangle.on.rectangle",
                            title: "No videos to show",
                            message: "Nothing from your subscriptions matches your filters yet. Try refreshing or loosen the content filters in Settings."
                        )
                    } else {
                        feedGrid
                    }
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: 1400)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Subscriptions")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if accountStore.isSignedIn {
                    Button {
                        Task { await syncFromYouTube() }
                    } label: {
                        if isSyncing {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                    }
                    .disabled(isSyncing)
                    .accessibilityLabel("Import subscriptions from YouTube")
                }
                Button {
                    Task { await loadFeed(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(isLoading || subscriptions.isEmpty)
                .accessibilityLabel("Refresh")
            }
        }
        .refreshable { await loadFeed(force: true) }
        .task {
            if !didLoad {
                didLoad = true
                await loadFeed(force: true)
            }
        }
        .onChange(of: subscriptions.map { $0.channelId }) { _, _ in
            Task { await loadFeed(force: true) }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            EmptyStateView(
                systemImage: "play.rectangle.on.rectangle",
                title: "No subscriptions yet",
                message: "Subscribe to channels you like and their newest uploads will appear here. If you sign in with YouTube, you can import the channels you already follow."
            )
            VStack(spacing: 10) {
                if accountStore.isSignedIn {
                    Button {
                        Task { await syncFromYouTube() }
                    } label: {
                        if isSyncing {
                            ProgressView().controlSize(.small).frame(width: 140)
                        } else {
                            Label("Import subscriptions from YouTube", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSyncing)
                } else {
                    NavigationLink(value: Route.account) {
                        Label("Sign in to import subscriptions", systemImage: "person.crop.circle")
                    }
                    .buttonStyle(.borderedProminent)
                }
                Text("You can also open any channel from Search and tap Subscribe.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if let notice = notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
    }

    private var channelStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(subscriptions) { subscription in
                    NavigationLink(value: Route.channel(id: subscription.channelId)) {
                        VStack(spacing: 5) {
                            RemoteAvatar(url: subscription.avatar, size: 56, name: subscription.name)
                            Text(subscription.name)
                                .font(.caption2)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .frame(width: 72)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private var feedGrid: some View {
        let visible = displayed
        return LazyVGrid(columns: GridMetrics.columns, alignment: .leading, spacing: 20) {
            ForEach(visible) { video in
                VideoCard(video: video)
            }
        }
        .padding(.horizontal, 16)
    }

    @MainActor
    private func loadFeed(force: Bool) async {
        let current = subscriptions
        guard !current.isEmpty else {
            videos = []
            feedError = nil
            isLoading = false
            return
        }
        generation += 1
        let token = generation
        if force || videos.isEmpty { isLoading = true }
        feedError = nil
        let rss = RSSClient()
        let fetched: [VideoItem] = await withTaskGroup(of: [VideoItem].self) { group in
            for subscription in current {
                group.addTask {
                    (try? await rss.channelUploads(channelId: subscription.channelId)) ?? []
                }
            }
            var all: [VideoItem] = []
            for await list in group {
                all.append(contentsOf: list)
            }
            return all
        }
        guard token == generation else { return }
        var seen = Set<String>()
        let merged = fetched
            .filter { seen.insert($0.id).inserted }
            .sorted { ($0.uploadedAt ?? .distantPast) > ($1.uploadedAt ?? .distantPast) }
        videos = Array(merged.prefix(300))
        if fetched.isEmpty {
            feedError = "Couldn't load uploads for your subscriptions. Check your connection and try again."
        }
        isLoading = false
    }

    @MainActor
    private func syncFromYouTube() async {
        guard !isSyncing else { return }
        isSyncing = true
        notice = nil
        defer { isSyncing = false }
        do {
            let channels = try await accountStore.subscribedChannels(options: options)
            if channels.isEmpty {
                notice = "YouTube didn't return any channels to import."
            } else {
                for channel in channels {
                    libraryStore.subscribe(channel)
                }
                notice = "Imported \(channels.count) channel\(channels.count == 1 ? "" : "s") from YouTube."
                await loadFeed(force: true)
            }
        } catch {
            notice = error.localizedDescription
        }
    }
}
