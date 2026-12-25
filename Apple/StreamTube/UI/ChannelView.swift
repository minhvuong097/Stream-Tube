import SwiftUI

enum ChannelReference: Hashable {
    case id(String)
    case url(String)
}

private enum ChannelViewError: LocalizedError {
    case unresolvedLink
    case missingId

    var errorDescription: String? {
        switch self {
        case .unresolvedLink: return "Couldn't find a channel for that link."
        case .missingId: return "This channel link doesn't include a channel id."
        }
    }
}

struct ChannelView: View {
    let reference: ChannelReference

    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore
    @EnvironmentObject private var accountStore: AccountStore

    @State private var details: ChannelDetails?
    @State private var tabs: [ChannelTab] = []
    @State private var selectedTabID = ""
    @State private var items: [ContentItem] = []
    @State private var continuation: String?
    @State private var isLoading = false
    @State private var isLoadingTab = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var didLoad = false
    @State private var generation = 0
    @State private var descriptionExpanded = false
    @State private var notice: String?

    private let api = YouTubeAPI.shared

    private var settings: AppSettings { settingsStore.settings }

    private var options: InnerTubeRequestOptions {
        InnerTubeRequestOptions(language: settings.apiLanguage, region: settings.apiRegion)
    }

    private var displayedItems: [ContentItem] {
        libraryStore.filter(items, settings: settings)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if let details = details {
                    header(details)
                    if !tabs.isEmpty {
                        tabStrip
                    }
                    content(details)
                } else if isLoading {
                    LoadingView(text: "Loading channel…")
                } else if let errorMessage = errorMessage {
                    ErrorStateView(message: errorMessage) {
                        Task { await load(force: true) }
                    }
                } else {
                    EmptyStateView(
                        systemImage: "person.2",
                        title: "Channel unavailable",
                        message: "This channel couldn't be loaded."
                    )
                }
            }
            .padding(.bottom, 28)
            .frame(maxWidth: 1300)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(details?.name ?? "Channel")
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
                .disabled(isLoading || isLoadingTab)
                .accessibilityLabel("Refresh channel")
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

    private func header(_ details: ChannelDetails) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let banner = details.banner, !banner.isEmpty {
                RemoteImage(url: banner)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }

            HStack(alignment: .top, spacing: 14) {
                RemoteAvatar(url: details.avatar, size: 72, name: details.name)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text(details.name.isEmpty ? "Channel" : details.name)
                            .font(.title2.weight(.bold))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if details.verified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let handle = details.handle, !handle.isEmpty {
                        Text(handle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if let stats = statsLine(details) {
                        Text(stats)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 8)
                subscriptionControls(details)
            }
            .padding(.horizontal, 16)

            if !details.description.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(details.description)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(descriptionExpanded ? nil : 3)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if details.description.count > 160 || details.description.filter({ $0 == "\n" }).count >= 2 {
                        Button(descriptionExpanded ? "Show less" : "Show more") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                descriptionExpanded.toggle()
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            if let notice = notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
            }
        }
    }

    private func statsLine(_ details: ChannelDetails) -> String? {
        var parts: [String] = []
        if details.subscribers >= 0 {
            parts.append("\(Parsing.compactCount(details.subscribers)) subscribers")
        }
        if details.videoCount >= 0 {
            parts.append("\(Parsing.compactCount(details.videoCount)) videos")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " • ")
    }

    @ViewBuilder
    private func subscriptionControls(_ details: ChannelDetails) -> some View {
        let subscribed = libraryStore.isSubscribed(details.id)
        HStack(spacing: 6) {
            if subscribed {
                Button {
                    toggleSubscribe(details)
                } label: {
                    Label("Subscribed", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
            } else {
                Button {
                    toggleSubscribe(details)
                } label: {
                    Text("Subscribe")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
            }
            Menu {
                if subscribed {
                    Button(role: .destructive) {
                        libraryStore.unsubscribe(details.id)
                        if accountStore.isSignedIn {
                            Task {
                                do {
                                    try await accountStore.setSubscribed(channelId: details.id, on: false)
                                } catch {
                                    notice = "Removed on this device. YouTube sync failed: \(error.localizedDescription)"
                                }
                            }
                        }
                    } label: {
                        Label("Unsubscribe", systemImage: "minus.circle")
                    }
                }
                if libraryStore.isBlocked(details.id) {
                    Button {
                        libraryStore.unblockChannel(details.id)
                        notice = "Channel unblocked."
                    } label: {
                        Label("Unblock channel", systemImage: "hand.raised.slash")
                    }
                } else {
                    Button(role: .destructive) {
                        libraryStore.blockChannel(id: details.id, name: details.name)
                        notice = "Channel blocked. Its videos are hidden from feeds and search."
                    } label: {
                        Label("Block channel from feeds", systemImage: "hand.raised")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(4)
            }
            .accessibilityLabel("Channel options")
        }
    }

    // MARK: Tabs

    private var tabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(tabs) { tab in
                    Chip(title: tab.title, isSelected: tab.id == selectedTabID) {
                        select(tab)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
    }

    // MARK: Items

    @ViewBuilder
    private func content(_ details: ChannelDetails) -> some View {
        if isLoadingTab {
            LoadingView(text: "Loading videos…")
        } else if let errorMessage = errorMessage, items.isEmpty {
            ErrorStateView(message: errorMessage) {
                Task { await reloadSelectedTab() }
            }
        } else if displayedItems.isEmpty {
            EmptyStateView(
                systemImage: "rectangle.stack",
                title: "Nothing to show",
                message: items.isEmpty
                    ? "This tab doesn't have any public items yet."
                    : "Your content filters hid every item in this tab. You can adjust them in Settings."
            )
        } else {
            let visible = displayedItems
            LazyVGrid(columns: GridMetrics.columns, alignment: .leading, spacing: 20) {
                ForEach(visible) { item in
                    ContentItemCard(item: item)
                        .onAppear {
                            if item.id == visible.last?.id {
                                Task { await loadMore() }
                            }
                        }
                }
            }
            .padding(.horizontal, 16)
            if isLoadingMore {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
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
        isLoadingTab = false
        isLoadingMore = false
        errorMessage = nil
        notice = nil
        let requestOptions = options

        do {
            let channelId: String
            switch reference {
            case .id(let id):
                guard !id.isEmpty else { throw ChannelViewError.missingId }
                channelId = id
            case .url(let url):
                guard let resolved = try await api.resolveChannelId(from: url, options: requestOptions), !resolved.isEmpty else {
                    throw ChannelViewError.unresolvedLink
                }
                channelId = resolved
            }
            if force {
                descriptionExpanded = false
            }
            let result = try await api.channel(channelId: channelId, options: requestOptions)
            guard gen == generation else { return }
            details = result.details
            tabs = result.details.tabs
            selectedTabID = tabs.first?.id ?? ""
            items = result.page.items
            continuation = result.page.continuation
            errorMessage = nil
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
    private func select(_ tab: ChannelTab) {
        guard tab.id != selectedTabID || items.isEmpty else { return }
        selectedTabID = tab.id
        Task { await loadTab(tab) }
    }

    @MainActor
    private func reloadSelectedTab() async {
        if let tab = tabs.first(where: { $0.id == selectedTabID }) {
            await loadTab(tab)
        }
    }

    @MainActor
    private func loadTab(_ tab: ChannelTab) async {
        guard let details = details else { return }
        let gen = generation
        let tabID = tab.id
        isLoadingTab = true
        isLoadingMore = false
        errorMessage = nil
        items = []
        continuation = nil
        let requestOptions = options
        do {
            let page = try await api.channelTab(channelId: details.id, params: tab.params, options: requestOptions)
            guard gen == generation, selectedTabID == tabID else { return }
            items = page.items
            continuation = page.continuation
            errorMessage = nil
        } catch {
            guard gen == generation, selectedTabID == tabID else { return }
            errorMessage = error.localizedDescription
            items = []
            continuation = nil
        }
        if gen == generation, selectedTabID == tabID {
            isLoadingTab = false
        }
    }

    @MainActor
    private func loadMore() async {
        guard !isLoadingMore, !isLoadingTab, let token = continuation, !token.isEmpty else { return }
        let gen = generation
        let tabID = selectedTabID
        let requestOptions = options
        isLoadingMore = true
        do {
            let page = try await api.channelContinuation(token, options: requestOptions)
            guard gen == generation, selectedTabID == tabID else { return }
            var seen = Set(items.map { $0.id })
            items.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            if let next = page.continuation, next != token {
                continuation = next
            } else {
                continuation = nil
            }
        } catch {
            // Keep the current items; reaching the end of the grid tries again.
        }
        if gen == generation, selectedTabID == tabID {
            isLoadingMore = false
        }
    }

    // MARK: Actions

    @MainActor
    private func toggleSubscribe(_ details: ChannelDetails) {
        let channel = ChannelItem(
            id: details.id,
            name: details.name,
            avatar: details.avatar,
            subscribers: details.subscribers,
            verified: details.verified,
            handle: details.handle
        )
        let wasSubscribed = libraryStore.isSubscribed(details.id)
        libraryStore.toggleSubscription(channel)
        let nowSubscribed = !wasSubscribed
        if accountStore.isSignedIn {
            let id = details.id
            Task {
                do {
                    try await accountStore.setSubscribed(channelId: id, on: nowSubscribed)
                    notice = nowSubscribed ? "Subscribed on this device and synced to YouTube." : "Unsubscribed on this device and on YouTube."
                } catch {
                    notice = "Saved on this device. Syncing with YouTube failed: \(error.localizedDescription)"
                }
            }
        } else {
            notice = nowSubscribed ? "Subscribed on this device. Sign in from Library → Account to sync with YouTube." : "Unsubscribed."
        }
    }
}
