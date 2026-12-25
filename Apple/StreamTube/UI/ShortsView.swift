import SwiftUI

struct ShortsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore

    @State private var items: [VideoItem] = []
    @State private var nextToken: String?
    @State private var currentID: String?
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var didLoad = false
    @State private var generation = 0

    private var options: InnerTubeRequestOptions {
        InnerTubeRequestOptions(language: settingsStore.settings.apiLanguage, region: settingsStore.settings.apiRegion)
    }

    var body: some View {
        Group {
            if items.isEmpty {
                emptyOrLoading
            } else {
                pager
            }
        }
        .navigationTitle("Shorts")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await load(reset: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(isLoading)
                .accessibilityLabel("Refresh Shorts")
            }
        }
        .task {
            if !didLoad {
                didLoad = true
                await load(reset: true)
            }
        }
        .onChange(of: settingsStore.settings.contentLanguage) { _, _ in
            Task { await load(reset: true) }
        }
        .onChange(of: settingsStore.settings.contentRegion) { _, _ in
            Task { await load(reset: true) }
        }
    }

    // MARK: States

    @ViewBuilder
    private var emptyOrLoading: some View {
        if isLoading {
            ScrollView { LoadingView(text: "Loading Shorts…") }
        } else if let errorMessage = errorMessage {
            ScrollView {
                ErrorStateView(message: errorMessage) {
                    Task { await load(reset: true) }
                }
            }
        } else {
            ScrollView {
                EmptyStateView(
                    systemImage: "play.square.stack",
                    title: "No Shorts right now",
                    message: "YouTube didn't return any Shorts for this feed. Pull refresh or try again in a moment."
                )
            }
            .refreshable { await load(reset: true) }
        }
    }

    private var pager: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            ShortsCard(
                                video: item,
                                isActive: currentID == item.id,
                                size: geometry.size,
                                onEnded: { advance(from: item.id) },
                                onAppear: {
                                    if item.id == items.last?.id {
                                        Task { await load(reset: false) }
                                    }
                                }
                            )
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .id(item.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $currentID)
                .background(Color.black)

                if isLoadingMore {
                    ProgressView()
                        .tint(.white)
                        .padding(10)
                        .background(Color.black.opacity(0.55))
                        .clipShape(Circle())
                        .padding(.bottom, 18)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .background(Color.black)
        }
        .background(Color.black)
    }

    // MARK: Data

    @MainActor
    private func load(reset: Bool) async {
        if reset {
            generation += 1
            items = []
            currentID = nil
            nextToken = nil
            errorMessage = nil
            isLoading = true
            isLoadingMore = false
        } else {
            guard !isLoading, !isLoadingMore, let token = nextToken, !token.isEmpty else { return }
            isLoadingMore = true
        }
        let gen = generation
        let requestOptions = options
        do {
            let page: (items: [VideoItem], next: String?)
            if reset {
                page = try await YouTubeAPI.shared.shortsFeed(sequence: nil, seed: nil, options: requestOptions)
            } else {
                guard let token = nextToken else {
                    isLoadingMore = false
                    return
                }
                page = try await YouTubeAPI.shared.shortsFeed(sequence: token, seed: nil, options: requestOptions)
            }
            guard gen == generation else { return }
            var seen = Set(items.map { $0.id })
            let fresh = page.items.filter { seen.insert($0.id).inserted }
            if reset {
                items = fresh
                currentID = items.first?.id
            } else {
                items.append(contentsOf: fresh)
            }
            nextToken = page.next.flatMap { $0.isEmpty ? nil : $0 }
            errorMessage = nil
        } catch {
            guard gen == generation else { return }
            if reset || items.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
        if gen == generation {
            isLoading = false
            isLoadingMore = false
        }
    }

    @MainActor
    private func advance(from id: String) {
        guard settingsStore.settings.shortsAutoAdvance else { return }
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let nextIndex = index + 1
        if nextIndex < items.count {
            withAnimation(.easeInOut(duration: 0.28)) {
                currentID = items[nextIndex].id
            }
        } else if nextToken != nil {
            Task {
                await load(reset: false)
                if nextIndex < items.count {
                    withAnimation(.easeInOut(duration: 0.28)) {
                        currentID = items[nextIndex].id
                    }
                }
            }
        }
    }
}

// MARK: - One Short

private struct ShortsCard: View {
    let video: VideoItem
    let isActive: Bool
    let size: CGSize
    let onEnded: () -> Void
    let onAppear: () -> Void

    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore
    @EnvironmentObject private var accountStore: AccountStore

    @StateObject private var controller = PlayerController()
    @State private var didLoad = false
    @State private var isMuted = false

    private var titleText: String {
        if let title = controller.info?.title, !title.isEmpty { return title }
        return video.title
    }

    private var channelName: String {
        controller.info?.channelName ?? video.channelName
    }

    private var channelId: String {
        controller.info?.channelId ?? video.channelId
    }

    private var options: InnerTubeRequestOptions {
        InnerTubeRequestOptions(language: settingsStore.settings.apiLanguage, region: settingsStore.settings.apiRegion)
    }

    private var shortsSettings: AppSettings {
        var copy = settingsStore.settings
        // With auto-advance on, reaching the end hands control back to the feed.
        copy.loop = !copy.shortsAutoAdvance
        return copy
    }

    var body: some View {
        ZStack {
            Color.black

            playerSurface

            LinearGradient(
                colors: [Color.black.opacity(0.55), Color.clear],
                startPoint: .top,
                endPoint: .center
            )
            .allowsHitTesting(false)

            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.78)],
                startPoint: .center,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            if controller.isReady && !controller.isPlaying && controller.errorMessage == nil {
                Image(systemName: "play.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(.white)
                    .padding(22)
                    .background(Color.black.opacity(0.45))
                    .clipShape(Circle())
                    .allowsHitTesting(false)
            }

            if let errorMessage = controller.errorMessage {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.title)
                        .foregroundStyle(.orange)
                    Text("Couldn't play this Short")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                    Button("Try again") {
                        didLoad = false
                        activate()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(18)
                .frame(maxWidth: 300)
                .background(Color.black.opacity(0.74))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            overlayControls
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .onAppear {
            onAppear()
            if isActive { activate() }
        }
        .onChange(of: isActive) { _, active in
            if active {
                activate()
            } else {
                controller.pause()
            }
        }
        .onChange(of: settingsStore.settings) { _, _ in
            controller.applySettings(shortsSettings)
        }
        .onDisappear {
            controller.pause()
            controller.stop()
        }
    }

    private var playerSurface: some View {
        ZStack {
            PlayerLayerView(player: controller.player, videoGravity: .resizeAspectFill)
                .frame(width: size.width, height: size.height)

            if !controller.isReady && controller.errorMessage == nil {
                RemoteImage(url: video.thumbnail, contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                ProgressView()
                    .tint(.white)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .contentShape(Rectangle())
        .onTapGesture {
            if controller.isPlaying {
                controller.pause()
            } else {
                controller.play()
            }
        }
    }

    private var overlayControls: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Spacer()
                Button {
                    isMuted.toggle()
                    controller.player.isMuted = isMuted
                } label: {
                    Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Color.black.opacity(0.45))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isMuted ? "Unmute" : "Mute")

                NavigationLink(value: Route.watch(id: video.id, start: 0)) {
                    Image(systemName: "arrow.up.right.square")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Color.black.opacity(0.45))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open in watch view")
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    if !titleText.isEmpty {
                        Text(titleText)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                            .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                    }
                    HStack(spacing: 8) {
                        if !channelName.isEmpty {
                            if !channelId.isEmpty {
                                NavigationLink(value: Route.channel(id: channelId)) {
                                    Text(channelName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                }
                                .buttonStyle(.plain)
                            } else {
                                Text(channelName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                        }
                        if !channelId.isEmpty {
                            let subscribed = libraryStore.isSubscribed(channelId)
                            Button {
                                toggleSubscribe()
                            } label: {
                                Text(subscribed ? "Subscribed" : "Subscribe")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(subscribed ? Color.white : Color.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(subscribed ? Color.white.opacity(0.22) : Color.white)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 22)
        }
    }

    @MainActor
    private func activate() {
        if !didLoad {
            didLoad = true
            let settings = shortsSettings
            controller.onEnded = onEnded
            controller.player.isMuted = isMuted
            controller.load(
                videoId: video.id,
                placeholder: video,
                startAt: 0,
                options: options,
                settings: settings,
                library: libraryStore
            )
        } else {
            controller.play()
        }
    }

    @MainActor
    private func toggleSubscribe() {
        guard !channelId.isEmpty else { return }
        let channel = ChannelItem(id: channelId, name: channelName, avatar: nil)
        let wasSubscribed = libraryStore.isSubscribed(channelId)
        libraryStore.toggleSubscription(channel)
        let nowSubscribed = !wasSubscribed
        if accountStore.isSignedIn {
            let id = channelId
            Task {
                try? await accountStore.setSubscribed(channelId: id, on: nowSubscribed)
            }
        }
    }
}
