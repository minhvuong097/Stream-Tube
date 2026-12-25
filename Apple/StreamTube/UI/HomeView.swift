import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore
    @EnvironmentObject private var accountStore: AccountStore

    @State private var items: [ContentItem] = []
    @State private var continuation: String?
    @State private var usingAccountFeed = false
    @State private var isLoading = false
    @State private var loadingMore = false
    @State private var errorMessage: String?
    @State private var didLoad = false
    @State private var generation = 0

    private var displayedItems: [ContentItem] {
        libraryStore.filter(items, settings: settingsStore.settings)
    }

    private var options: InnerTubeRequestOptions {
        InnerTubeRequestOptions(language: settingsStore.settings.apiLanguage, region: settingsStore.settings.apiRegion)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if displayedItems.isEmpty {
                    if isLoading {
                        LoadingView(text: "Loading your feed…")
                    } else if let errorMessage = errorMessage {
                        ErrorStateView(message: errorMessage) { Task { await reload() } }
                    } else {
                        EmptyStateView(
                            systemImage: "house",
                            title: "Nothing to show right now",
                            message: items.isEmpty
                                ? "Pull to refresh, or check your connection."
                                : "Your content filters hid every item in this feed. You can adjust them in Settings."
                        )
                    }
                } else {
                    continueWatchingSection
                    feedGrid
                    if loadingMore {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 1400)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Home")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                NavigationLink(value: Route.downloads) {
                    Image(systemName: "arrow.down.circle")
                }
                .accessibilityLabel("Downloads")

                NavigationLink(value: Route.account) {
                    RemoteAvatar(url: accountStore.account?.avatar, size: 24, name: accountStore.account?.name ?? "Account")
                }
                .accessibilityLabel("Account")

                NavigationLink(value: Route.settings) {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
        .refreshable { await reload() }
        .task {
            if !didLoad {
                didLoad = true
                await reload()
            }
        }
        .onChange(of: settingsStore.settings.contentLanguage) { _, _ in Task { await reload() } }
        .onChange(of: settingsStore.settings.contentRegion) { _, _ in Task { await reload() } }
    }

    @ViewBuilder
    private var continueWatchingSection: some View {
        let records = Array(libraryStore.continueWatching.prefix(12))
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Continue watching").font(.title3.weight(.bold))
                    Spacer()
                    NavigationLink(value: Route.history) {
                        Text("History").font(.subheadline)
                    }
                }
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

    private var feedGrid: some View {
        let visible = displayedItems
        return LazyVGrid(columns: GridMetrics.columns, alignment: .leading, spacing: 20) {
            ForEach(visible) { item in
                ContentItemCard(item: item)
                    .onAppear {
                        if item.id == visible.last?.id {
                            Task { await loadMore() }
                        }
                    }
            }
        }
    }

    @MainActor
    private func reload() async {
        generation += 1
        let token = generation
        if items.isEmpty { isLoading = true }
        errorMessage = nil
        let base = options
        var accountOptions = base
        accountOptions.bearerToken = await accountStore.validToken()
        do {
            var page: ItemPage
            var viaAccount = false
            if accountOptions.bearerToken != nil,
               let accountPage = try? await YouTubeAPI.shared.accountHome(continuation: nil, options: accountOptions) {
                page = accountPage
                viaAccount = true
            } else {
                page = try await YouTubeAPI.shared.home(continuation: nil, options: base)
            }
            guard token == generation else { return }
            items = page.items
            continuation = page.continuation
            usingAccountFeed = viaAccount
            errorMessage = nil
        } catch {
            guard token == generation else { return }
            if items.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
        if token == generation { isLoading = false }
    }

    @MainActor
    private func loadMore() async {
        guard let token = continuation, !loadingMore, !isLoading else { return }
        loadingMore = true
        let gen = generation
        let base = options
        do {
            let page: ItemPage
            if usingAccountFeed {
                var accountOptions = base
                accountOptions.bearerToken = await accountStore.validToken()
                page = try await YouTubeAPI.shared.accountHome(continuation: token, options: accountOptions)
            } else {
                page = try await YouTubeAPI.shared.homeContinuation(token, options: base)
            }
            guard gen == generation else { return }
            var seen = Set(items.map { $0.id })
            let fresh = page.items.filter { seen.insert($0.id).inserted }
            items.append(contentsOf: fresh)
            if let next = page.continuation, next != token {
                continuation = next
            } else {
                continuation = nil
            }
        } catch {
            // A failed "load more" leaves the current feed in place; scrolling to the end tries again.
        }
        if gen == generation {
            loadingMore = false
        }
    }
}

struct ContinueWatchingCard: View {
    let record: WatchRecord

    var body: some View {
        NavigationLink(value: Route.watch(id: record.videoId, start: Int(record.positionSec))) {
            VStack(alignment: .leading, spacing: 6) {
                ThumbnailView(
                    url: record.thumbnail,
                    durationText: record.durationSec > 0 ? Parsing.durationText(Double(record.durationSec)) : nil,
                    progress: record.progress
                )
                .frame(width: 220)
                Text(record.title.isEmpty ? "Untitled" : record.title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(width: 220, alignment: .leading)
                Text(record.channelName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 220, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }
}
