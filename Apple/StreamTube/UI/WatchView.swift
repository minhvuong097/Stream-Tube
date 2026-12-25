import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

private enum LikeChoice {
    case none, like, dislike
}

struct WatchView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore
    @EnvironmentObject private var accountStore: AccountStore
    @EnvironmentObject private var downloadManager: DownloadManager

    @StateObject private var controller = PlayerController()

    @State private var videoId: String
    @State private var pendingStart: Double
    @State private var watchNext: WatchNextInfo?
    @State private var isLoadingDetails = false
    @State private var detailsError: String?
    @State private var deArrow: DeArrowBranding?
    @State private var rydVotes: RYDVotes?

    @State private var relatedItems: [ContentItem] = []
    @State private var relatedContinuation: String?
    @State private var isLoadingMoreRelated = false

    @State private var comments: [Comment] = []
    @State private var commentsContinuation: String?
    @State private var commentsCountText: String?
    @State private var commentsSort = 0
    @State private var isLoadingComments = false
    @State private var isLoadingMoreComments = false
    @State private var commentsError: String?

    @State private var descriptionExpanded = false
    @State private var likeChoice: LikeChoice = .none
    @State private var showAccountSheet = false
    @State private var showSignInAlert = false
    @State private var notice: String?
    @State private var noticeIsError = false

    private let api = YouTubeAPI.shared

    init(videoId: String, startSeconds: Int) {
        let start = Double(max(0, startSeconds))
        _videoId = State(initialValue: videoId)
        _pendingStart = State(initialValue: start)
    }

    // MARK: Derived values

    private var settings: AppSettings { settingsStore.settings }

    private var options: InnerTubeRequestOptions {
        InnerTubeRequestOptions(language: settings.apiLanguage, region: settings.apiRegion)
    }

    private var displayTitle: String {
        if settings.daTitles, let title = deArrow?.title, !title.isEmpty { return title }
        if let title = watchNext?.title, !title.isEmpty { return title }
        if let title = controller.info?.title, !title.isEmpty { return title }
        return "Untitled"
    }

    private var displayedRelated: [ContentItem] {
        libraryStore.filter(relatedItems, settings: settings)
    }

    private var posterURL: String {
        if settings.daThumbnails, let time = deArrow?.thumbnailTime {
            let base = settings.daThumbServer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !base.isEmpty {
                return DeArrowService.thumbnailURL(videoID: videoId, time: time, server: base)
            }
        }
        if let url = controller.info?.thumbnail, !url.isEmpty { return url }
        return VideoItem.thumbnail(for: videoId)
    }

    private var shareURL: URL {
        URL(string: "https://www.youtube.com/watch?v=\(videoId)") ?? URL(string: "https://www.youtube.com")!
    }

    private var hasCommentSort: Bool {
        guard let info = watchNext else { return false }
        return info.commentsSortTop != nil && info.commentsSortNew != nil
    }

    private var shouldShowComments: Bool {
        guard !settings.hideComments, watchNext != nil else { return false }
        return commentsContinuation != nil || !comments.isEmpty || isLoadingComments || commentsError != nil
    }

    // MARK: Body

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                playerSection

                if let info = watchNext {
                    videoHeader(info)
                    actionRow(info)
                    if let notice = notice {
                        noticeBanner(notice)
                    }
                    channelRow(info)
                    descriptionSection(info)
                    if shouldShowComments {
                        commentsSection
                    }
                    if !settings.hideRelated, !displayedRelated.isEmpty {
                        relatedSection
                    }
                } else if isLoadingDetails {
                    LoadingView(text: "Loading video…")
                } else if let detailsError = detailsError {
                    ErrorStateView(message: detailsError) {
                        Task { await retryDetails() }
                    }
                }
            }
            .padding(.bottom, 28)
            .frame(maxWidth: 1180)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(displayTitle)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: videoId) {
            await startVideo()
        }
        .onAppear {
            controller.onEnded = { handlePlaybackEnded() }
        }
        .onDisappear {
            controller.onEnded = nil
            controller.stop()
        }
        .onChange(of: settingsStore.settings) { _, newSettings in
            controller.applySettings(newSettings)
        }
        .sheet(isPresented: $showAccountSheet) {
            NavigationStack {
                AccountView()
                    .streamTubeDestinations()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { showAccountSheet = false }
                        }
                    }
            }
        }
        .alert("Sign in to YouTube", isPresented: $showSignInAlert) {
            Button("Not now", role: .cancel) {}
            Button("Sign in") { showAccountSheet = true }
        } message: {
            Text("Liking and disliking videos needs your YouTube account. You can connect it in a few seconds with a code on youtube.com/activate.")
        }
    }

    // MARK: Player

    private var playerSection: some View {
        ZStack {
            Color.black
            NativePlayerView(player: controller.player)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !controller.isReady, controller.errorMessage == nil {
                posterOverlay
            }

            if let errorMessage = controller.errorMessage {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.orange)
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(4)
                    HStack(spacing: 10) {
                        Button("Try again") {
                            reloadPlayer()
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Open on YouTube") {
                            if let url = URL(string: "https://www.youtube.com/watch?v=\(videoId)") {
                                openExternally(url)
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(18)
                .background(Color.black.opacity(0.72))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(16)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .background(Color.black)
        .clipped()
        .overlay(alignment: .bottomLeading) {
            if let caption = controller.captionText, !caption.isEmpty {
                Text(caption)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.72))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(.horizontal, 18)
                    .padding(.bottom, 58)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let segment = controller.pendingSkip {
                skipPrompt(segment)
            }
        }
    }

    private var posterOverlay: some View {
        ZStack {
            RemoteImage(url: posterURL, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 8) {
                ProgressView()
                    .tint(.white)
                Text(controller.isBuffering ? "Loading stream…" : "Preparing player…")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.black.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .allowsHitTesting(false)
    }

    private func skipPrompt(_ segment: SponsorSegment) -> some View {
        let label = SponsorCategory.byKey(segment.category)?.label ?? segment.category.capitalized
        return HStack(spacing: 8) {
            Text("\(label) segment")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Button("Skip") {
                controller.skipPendingSegment()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            Button {
                controller.dismissPendingSegment()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(5)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ignore this segment")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.76))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(12)
    }

    // MARK: Title and meta

    private func videoHeader(_ info: WatchNextInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(displayTitle)
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if settings.daTitles, let title = deArrow?.title, !title.isEmpty, title != info.title {
                HStack(spacing: 4) {
                    Image(systemName: "wand.and.stars")
                    Text("Community title via DeArrow")
                    if !info.title.isEmpty {
                        Button("Show original") {
                            settingsStore.update { $0.daTitles = false }
                        }
                        .font(.caption2.weight(.semibold))
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                if info.isLive {
                    Text("LIVE")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.red)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                if !metaLine(info).isEmpty {
                    Text(metaLine(info))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            if settings.rydEnabled, let votes = rydVotes {
                HStack(spacing: 4) {
                    Image(systemName: "hand.thumbsdown")
                    Text(rydText(votes))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
    }

    private func metaLine(_ info: WatchNextInfo) -> String {
        var parts: [String] = []
        if !settings.hideViewCounts, !info.viewsText.isEmpty {
            parts.append(info.viewsText)
        }
        if !info.dateText.isEmpty {
            parts.append(info.dateText)
        }
        if let source = controller.info?.playback?.sourceLabel, !source.isEmpty {
            parts.append(source)
        }
        return parts.joined(separator: " • ")
    }

    private func rydText(_ votes: RYDVotes) -> String {
        let likeCount = Parsing.compactCount(votes.likes)
        let dislikeCount = Parsing.compactCount(votes.dislikes)
        let percent = Int((votes.likeRatio * 100).rounded())
        if settings.rydPercentage {
            return "\(percent)% likes (\(likeCount)) • \(dislikeCount) dislikes"
        }
        return "\(likeCount) likes • \(dislikeCount) dislikes"
    }

    // MARK: Actions

    private func actionRow(_ info: WatchNextInfo) -> some View {
        let video = makeVideoItem(info)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    likeTapped(.like)
                } label: {
                    actionLabel("Like", likeChoice == .like ? "hand.thumbsup.fill" : "hand.thumbsup", active: likeChoice == .like)
                }
                .buttonStyle(.plain)

                Button {
                    likeTapped(.dislike)
                } label: {
                    actionLabel("Dislike", likeChoice == .dislike ? "hand.thumbsdown.fill" : "hand.thumbsdown", active: likeChoice == .dislike)
                }
                .buttonStyle(.plain)

                ShareLink(item: shareURL) {
                    actionLabel("Share", "square.and.arrow.up")
                }
                .buttonStyle(.plain)

                Menu {
                    ForEach(libraryStore.data.playlists) { playlist in
                        Button {
                            let added = libraryStore.toggleInPlaylist(playlist.id, video: video)
                            showNotice(added ? "Added to \(playlist.name)" : "Removed from \(playlist.name)")
                        } label: {
                            Label(
                                playlist.name,
                                systemImage: libraryStore.contains(playlist.id, videoId: video.id) ? "checkmark.circle.fill" : playlist.systemIcon
                            )
                        }
                    }
                } label: {
                    actionLabel("Save", "bookmark")
                }
                .buttonStyle(.plain)

                Menu {
                    Button {
                        enqueueDownload(video: video, quality: settings.dlQuality, audioOnly: settings.dlAudioOnly)
                    } label: {
                        Label("Download \(downloadSummary)", systemImage: "arrow.down.circle")
                    }
                    Divider()
                    ForEach(QualityOption.allCases.filter { $0 != .auto }) { option in
                        Button("Video \(option.label)") {
                            enqueueDownload(video: video, quality: option.rawValue, audioOnly: false)
                        }
                    }
                    Divider()
                    Button {
                        enqueueDownload(video: video, quality: 0, audioOnly: true)
                    } label: {
                        Label("Audio only", systemImage: "music.note")
                    }
                } label: {
                    actionLabel("Download", "arrow.down.circle")
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
        }
    }

    private var downloadSummary: String {
        if settings.dlAudioOnly { return settings.dlQuality > 0 ? "(audio, \(settings.dlQuality)p source)" : "(audio, best source)" }
        return settings.dlQuality > 0 ? "(\(settings.dlQuality)p)" : "(best available)"
    }

    private func actionLabel(_ title: String, _ systemImage: String, active: Bool = false) -> some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(active ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(active ? Color.accentColor : Color.gray.opacity(0.15))
            .clipShape(Capsule())
    }

    private func noticeBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: noticeIsError ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .foregroundStyle(noticeIsError ? Color.orange : Color.accentColor)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                notice = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(10)
        .background(Color.gray.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 16)
    }

    // MARK: Channel row

    private func channelRow(_ info: WatchNextInfo) -> some View {
        HStack(spacing: 12) {
            if !info.channelId.isEmpty {
                NavigationLink(value: Route.channel(id: info.channelId)) {
                    RemoteAvatar(url: info.channelAvatar, size: 44, name: info.channelName)
                }
                .buttonStyle(.plain)
            } else {
                RemoteAvatar(url: info.channelAvatar, size: 44, name: info.channelName)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(info.channelName.isEmpty ? "Unknown channel" : info.channelName)
                    .font(.headline)
                    .lineLimit(1)
                if let subtitle = channelSubtitle(info) {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            if !info.channelId.isEmpty {
                subscribeButton(info)
                Menu {
                    if libraryStore.isSubscribed(info.channelId) {
                        Button(role: .destructive) {
                            libraryStore.unsubscribe(info.channelId)
                            if accountStore.isSignedIn {
                                syncUnsubscribe(channelId: info.channelId)
                            }
                        } label: {
                            Label("Unsubscribe", systemImage: "minus.circle")
                        }
                    }
                    Button {
                        libraryStore.blockChannel(id: info.channelId, name: info.channelName)
                        showNotice("Channel blocked. Its videos will be hidden from your feeds.")
                    } label: {
                        Label("Block channel from feeds", systemImage: "hand.raised")
                    }
                    Button {
                        libraryStore.markNotInterested(videoId, settingsStore: settingsStore)
                        showNotice("Marked as not interested. This video is hidden from your feeds.")
                    } label: {
                        Label("Not interested in this video", systemImage: "hand.thumbsdown")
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
        .padding(12)
        .cardBackground()
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private func subscribeButton(_ info: WatchNextInfo) -> some View {
        let subscribed = libraryStore.isSubscribed(info.channelId)
        if subscribed {
            Button {
                toggleSubscribe(info)
            } label: {
                Label("Subscribed", systemImage: "checkmark")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.bordered)
        } else {
            Button {
                toggleSubscribe(info)
            } label: {
                Text("Subscribe")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func channelSubtitle(_ info: WatchNextInfo) -> String? {
        if let text = info.channelSubscribersText, !text.isEmpty { return text }
        if info.channelSubscribers >= 0 { return "\(Parsing.compactCount(info.channelSubscribers)) subscribers" }
        return nil
    }

    // MARK: Description and chapters

    @ViewBuilder
    private func descriptionSection(_ info: WatchNextInfo) -> some View {
        let hasDescription = !settings.hideDescription && !info.description.isEmpty
        let chapters = settings.hideChapters ? [] : info.chapters
        if hasDescription || !chapters.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if hasDescription {
                    HStack {
                        Text("Description").font(.headline)
                        Spacer()
                    }
                    Text(info.description)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(descriptionExpanded ? nil : 4)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if info.description.count > 220 || info.description.filter({ $0 == "\n" }).count >= 3 {
                        Button(descriptionExpanded ? "Show less" : "Show more") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                descriptionExpanded.toggle()
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.plain)
                    }
                }

                if hasDescription, !chapters.isEmpty {
                    Divider()
                }

                if !chapters.isEmpty {
                    Text("Chapters").font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(chapters) { chapter in
                                Button {
                                    controller.seek(to: chapter.startTime)
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        if let thumb = chapter.thumbnail, !thumb.isEmpty {
                                            RemoteImage(url: thumb)
                                                .frame(width: 128, height: 72)
                                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        }
                                        Text(Parsing.durationText(chapter.startTime))
                                            .font(.caption2.monospacedDigit().weight(.semibold))
                                            .foregroundStyle(Color.accentColor)
                                        Text(chapter.title)
                                            .font(.caption)
                                            .foregroundStyle(.primary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .frame(width: 128, alignment: .leading)
                                    .padding(8)
                                    .background(Color.gray.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(14)
            .cardBackground()
            .padding(.horizontal, 16)
        }
    }

    // MARK: Comments

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Comments").font(.title3.weight(.bold))
                if let count = commentsCountText, !count.isEmpty {
                    Text(count).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if hasCommentSort {
                    Picker("Sort comments", selection: $commentsSort) {
                        Text("Top comments").tag(0)
                        Text("Newest first").tag(1)
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .onChange(of: commentsSort) { _, newValue in
                        Task { await loadComments(reset: true, sort: newValue) }
                    }
                }
            }

            if isLoadingComments && comments.isEmpty {
                LoadingView(text: "Loading comments…")
            } else if comments.isEmpty, let commentsError = commentsError {
                VStack(spacing: 8) {
                    Text(commentsError)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Try again") {
                        Task { await loadComments(reset: true, sort: commentsSort) }
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            } else if comments.isEmpty {
                Text("No comments to show.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(comments) { comment in
                        CommentRow(comment: comment)
                    }
                }
                if commentsContinuation != nil {
                    Button {
                        Task { await loadComments(reset: false) }
                    } label: {
                        if isLoadingMoreComments {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Load more comments")
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(isLoadingMoreComments)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(14)
        .cardBackground()
        .padding(.horizontal, 16)
    }

    // MARK: Related

    private var relatedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Up next").font(.title3.weight(.bold))
            let visible = displayedRelated
            LazyVGrid(columns: GridMetrics.columns, alignment: .leading, spacing: 20) {
                ForEach(visible) { item in
                    ContentItemCard(item: item)
                        .onAppear {
                            if item.id == visible.last?.id {
                                Task { await loadMoreRelated() }
                            }
                        }
                }
            }
            if isLoadingMoreRelated {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 8)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: Loading flow

    @MainActor
    private func resetDetails() {
        watchNext = nil
        detailsError = nil
        deArrow = nil
        rydVotes = nil
        relatedItems = []
        relatedContinuation = nil
        isLoadingMoreRelated = false
        comments = []
        commentsContinuation = nil
        commentsCountText = nil
        commentsSort = 0
        isLoadingComments = false
        isLoadingMoreComments = false
        commentsError = nil
        descriptionExpanded = false
        likeChoice = .none
        notice = nil
        noticeIsError = false
    }

    @MainActor
    private func startVideo() async {
        let currentId = videoId
        resetDetails()
        isLoadingDetails = true
        let currentSettings = settingsStore.settings
        let requestOptions = options

        controller.onEnded = { handlePlaybackEnded() }
        controller.load(
            videoId: currentId,
            placeholder: VideoItem(id: currentId),
            startAt: pendingStart,
            options: requestOptions,
            settings: currentSettings,
            library: libraryStore
        )
        pendingStart = 0

        await fetchWatchNext(videoId: currentId, options: requestOptions)
    }

    @MainActor
    private func retryDetails() async {
        resetDetails()
        isLoadingDetails = true
        await fetchWatchNext(videoId: videoId, options: options)
    }

    @MainActor
    private func fetchWatchNext(videoId targetId: String, options requestOptions: InnerTubeRequestOptions) async {
        let currentSettings = settingsStore.settings

        if currentSettings.rydEnabled {
            Task {
                let votes = await RYDService.shared.votes(videoID: targetId)
                if videoId == targetId { rydVotes = votes }
            }
        }
        if currentSettings.daTitles || currentSettings.daThumbnails {
            let server = currentSettings.daServer
            Task {
                let branding = await DeArrowService.shared.branding(videoID: targetId, server: server)
                if videoId == targetId { deArrow = branding }
            }
        }

        do {
            let info = try await api.watchNext(videoId: targetId, options: requestOptions, bearerToken: nil)
            guard targetId == videoId else { return }
            watchNext = info
            relatedItems = info.related
            relatedContinuation = info.relatedContinuation
            commentsContinuation = info.commentsContinuation
            commentsCountText = info.commentCountText
            isLoadingDetails = false
            detailsError = nil

            let video = makeVideoItem(info)
            if settingsStore.settings.saveWatchHistory {
                libraryStore.touchHistory(video: video)
                if let resume = libraryStore.resumePosition(for: targetId) {
                    // Playback itself resumes through PlayerController; nothing else to do here.
                    _ = resume
                }
            }
            if !settingsStore.settings.hideComments, info.commentsContinuation != nil {
                await loadComments(reset: true, sort: 0)
            }
        } catch {
            guard targetId == videoId else { return }
            isLoadingDetails = false
            detailsError = error.localizedDescription
        }
    }

    @MainActor
    private func reloadPlayer() {
        controller.load(
            videoId: videoId,
            placeholder: VideoItem(id: videoId),
            startAt: 0,
            options: options,
            settings: settingsStore.settings,
            library: libraryStore
        )
    }

    // MARK: Data actions

    @MainActor
    private func loadComments(reset: Bool, sort: Int? = nil) async {
        let currentId = videoId
        let activeSort = sort ?? commentsSort
        let token: String?
        if reset {
            let info = watchNext
            token = activeSort == 1 ? (info?.commentsSortNew ?? info?.commentsContinuation) : (info?.commentsSortTop ?? info?.commentsContinuation)
            guard let token = token, !token.isEmpty else { return }
            isLoadingComments = true
            isLoadingMoreComments = false
            comments = []
            commentsContinuation = nil
            commentsError = nil
        } else {
            guard let next = commentsContinuation, !isLoadingMoreComments else { return }
            token = next
            isLoadingMoreComments = true
        }
        guard let requestToken = token else { return }
        let requestOptions = options
        do {
            let page = try await api.comments(continuation: requestToken, options: requestOptions)
            guard currentId == videoId else { return }
            if reset {
                comments = page.comments
                if let count = page.countText, !count.isEmpty { commentsCountText = count }
            } else {
                var seen = Set(comments.map { $0.id })
                comments.append(contentsOf: page.comments.filter { seen.insert($0.id).inserted })
            }
            commentsContinuation = page.continuation
            commentsError = nil
        } catch {
            guard currentId == videoId else { return }
            if reset || comments.isEmpty {
                commentsError = error.localizedDescription
            }
        }
        if currentId == videoId {
            isLoadingComments = false
            isLoadingMoreComments = false
        }
    }

    @MainActor
    private func loadMoreRelated() async {
        guard let token = relatedContinuation, !isLoadingMoreRelated, !isLoadingDetails else { return }
        isLoadingMoreRelated = true
        let currentId = videoId
        let requestOptions = options
        do {
            let page = try await api.relatedContinuation(token, options: requestOptions)
            guard currentId == videoId else { return }
            var seen = Set(relatedItems.map { $0.id })
            relatedItems.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            if let next = page.continuation, next != token {
                relatedContinuation = next
            } else {
                relatedContinuation = nil
            }
        } catch {
            // Keep the current list; scrolling to the end tries again.
        }
        if currentId == videoId {
            isLoadingMoreRelated = false
        }
    }

    @MainActor
    private func handlePlaybackEnded() {
        guard settingsStore.settings.autoplayNext else { return }
        let candidates = displayedRelated.compactMap { item -> VideoItem? in
            guard let video = item.video else { return nil }
            return video.id != videoId && !video.isLive && !video.isUpcoming && !video.isShort ? video : nil
        }
        guard let next = candidates.first else { return }
        pendingStart = 0
        videoId = next.id
    }

    // MARK: User actions

    @MainActor
    private func showNotice(_ text: String, error: Bool = false) {
        notice = text
        noticeIsError = error
        Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if notice == text {
                notice = nil
            }
        }
    }

    @MainActor
    private func makeVideoItem(_ info: WatchNextInfo) -> VideoItem {
        VideoItem(
            id: videoId,
            title: displayTitle,
            channelName: info.channelName.isEmpty ? (controller.info?.channelName ?? "") : info.channelName,
            channelId: info.channelId.isEmpty ? (controller.info?.channelId ?? "") : info.channelId,
            channelAvatar: info.channelAvatar,
            thumbnail: VideoItem.thumbnail(for: videoId),
            durationSec: controller.info?.durationSec ?? 0,
            viewCount: info.resolvedViewCount >= 0 ? info.resolvedViewCount : info.viewCount,
            uploadedText: info.dateText,
            uploadedAt: info.uploadedAt,
            isLive: info.isLive,
            isShort: false,
            verified: false
        )
    }

    @MainActor
    private func likeTapped(_ choice: LikeChoice) {
        guard let info = watchNext else { return }
        guard accountStore.isSignedIn else {
            showSignInAlert = true
            return
        }
        let newChoice: LikeChoice = likeChoice == choice ? .none : choice
        let kind: String
        switch newChoice {
        case .like: kind = "like"
        case .dislike: kind = "dislike"
        case .none: kind = "removelike"
        }
        Task {
            do {
                try await accountStore.rate(videoId: videoId, kind: kind)
                likeChoice = newChoice
                switch newChoice {
                case .like: showNotice("Liked on YouTube.")
                case .dislike: showNotice("Disliked on YouTube.")
                case .none: showNotice("Rating removed on YouTube.")
                }
            } catch {
                showNotice(error.localizedDescription, error: true)
            }
        }
    }

    @MainActor
    private func toggleSubscribe(_ info: WatchNextInfo) {
        guard !info.channelId.isEmpty else { return }
        let channel = ChannelItem(
            id: info.channelId,
            name: info.channelName,
            avatar: info.channelAvatar,
            subscribers: info.channelSubscribers,
            verified: false
        )
        let wasSubscribed = libraryStore.isSubscribed(info.channelId)
        libraryStore.toggleSubscription(channel)
        let nowSubscribed = !wasSubscribed
        if accountStore.isSignedIn {
            Task {
                do {
                    try await accountStore.setSubscribed(channelId: info.channelId, on: nowSubscribed)
                    showNotice(nowSubscribed ? "Subscribed on this device and synced to YouTube." : "Unsubscribed on this device and on YouTube.")
                } catch {
                    showNotice("Saved on this device. Syncing with YouTube failed: \(error.localizedDescription)", error: true)
                }
            }
        } else {
            showNotice(nowSubscribed ? "Subscribed on this device. Sign in to sync with YouTube." : "Unsubscribed.")
        }
    }

    @MainActor
    private func syncUnsubscribe(channelId: String) {
        Task {
            do {
                try await accountStore.setSubscribed(channelId: channelId, on: false)
            } catch {
                showNotice("Removed on this device. YouTube sync failed: \(error.localizedDescription)", error: true)
            }
        }
    }

    @MainActor
    private func enqueueDownload(video: VideoItem, quality: Int, audioOnly: Bool) {
        let id = downloadManager.enqueue(
            video: video,
            quality: quality,
            audioOnly: audioOnly,
            options: options,
            settings: settingsStore.settings
        )
        _ = id
        if audioOnly {
            showNotice("Audio download queued. Track it in Downloads.")
        } else if quality > 0 {
            showNotice("Download queued at up to \(quality)p. Track it in Downloads.")
        } else {
            showNotice("Download queued at the best available quality. Track it in Downloads.")
        }
    }

    #if os(iOS)
    private func openExternally(_ url: URL) {
        UIApplication.shared.open(url)
    }
    #else
    private func openExternally(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
    #endif
}

// MARK: - Comment row

struct CommentRow: View {
    let comment: Comment

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RemoteAvatar(url: comment.authorAvatar, size: 34, name: comment.author)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(comment.author)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    if comment.isVerified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if comment.isCreator {
                        Text("Creator")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.gray.opacity(0.16))
                            .clipShape(Capsule())
                    }
                    Text(comment.publishedText)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                if comment.isPinned {
                    Label("Pinned", systemImage: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(comment.text)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(8)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                HStack(spacing: 12) {
                    if !comment.likeText.isEmpty {
                        Label(comment.likeText, systemImage: "hand.thumbsup")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if comment.isHearted {
                        Label("Loved by creator", systemImage: "heart.fill")
                            .font(.caption)
                            .foregroundStyle(.pink)
                    }
                    if comment.replyCount > 0 {
                        Text("\(comment.replyCount) repl\(comment.replyCount == 1 ? "y" : "ies")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
