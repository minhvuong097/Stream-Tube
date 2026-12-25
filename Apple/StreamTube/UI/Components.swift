import SwiftUI

// MARK: - Images

struct RemoteImage: View {
    let url: String?
    var contentMode: ContentMode = .fill

    var body: some View {
        AsyncImage(url: url.flatMap { URL(string: $0) }, transaction: Transaction(animation: .easeIn(duration: 0.15))) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: contentMode)
            case .failure:
                placeholder
            case .empty:
                placeholder
            @unknown default:
                placeholder
            }
        }
    }

    private var placeholder: some View {
        ZStack {
            Color.gray.opacity(0.18)
            Image(systemName: "play.rectangle.fill")
                .font(.title2)
                .foregroundStyle(.secondary.opacity(0.45))
        }
    }
}

struct RemoteAvatar: View {
    let url: String?
    var size: CGFloat = 40
    var name: String = ""

    var body: some View {
        Group {
            if let url = url, !url.isEmpty {
                AsyncImage(url: URL(string: url)) { phase in
                    if let image = phase.image {
                        image.resizable().aspectRatio(contentMode: .fill)
                    } else {
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }

    private var fallback: some View {
        ZStack {
            Color.accentColor.opacity(0.18)
            Text(initials)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(.secondary)
        }
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let value = parts.compactMap { $0.first }.map(String.init).joined()
        return value.isEmpty ? "?" : value.uppercased()
    }
}

// MARK: - Thumbnails

struct ThumbnailView: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    let url: String?
    var durationText: String? = nil
    var isLive: Bool = false
    var progress: Double? = nil
    var aspectRatio: CGFloat = 16 / 9

    var body: some View {
        GeometryReader { geometry in
            RemoteImage(url: url)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .background(Color.gray.opacity(0.16))
        .clipShape(RoundedRectangle(cornerRadius: settingsStore.settings.roundedThumbnails ? 10 : 2, style: .continuous))
        .overlay(alignment: .bottom) {
            if let progress = progress, progress > 0.005 {
                GeometryReader { bar in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.black.opacity(0.35))
                        Rectangle().fill(Color.red)
                            .frame(width: bar.size.width * min(max(progress, 0), 1))
                    }
                }
                .frame(height: 3.5)
                .padding(.horizontal, 6)
                .padding(.bottom, 5)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if isLive {
                badge("LIVE", background: Color.red)
                    .padding(6)
            } else if let durationText = durationText, !durationText.isEmpty {
                badge(durationText, background: Color.black.opacity(0.8))
                    .padding(6)
            }
        }
    }

    private func badge(_ text: String, background: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

// MARK: - Cards

struct VideoCard: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore

    let video: VideoItem
    var showChannel: Bool = true

    var body: some View {
        NavigationLink(value: Route.watch(id: video.id, start: 0)) {
            VStack(alignment: .leading, spacing: 8) {
                ThumbnailView(
                    url: previewURL,
                    durationText: durationLabel,
                    isLive: video.isLive,
                    progress: settingsStore.settings.hideWatched ? nil : libraryStore.historyRecord(for: video.id)?.progress
                )
                Text(video.title.isEmpty ? "Untitled" : video.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if showChannel, !video.channelName.isEmpty {
                    HStack(spacing: 6) {
                        if !settingsStore.settings.hideChannelAvatars {
                            RemoteAvatar(url: video.channelAvatar, size: 22, name: video.channelName)
                        }
                        Text(video.channelName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if video.verified {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if !metaText.isEmpty {
                    Text(metaText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var previewURL: String {
        if video.isShort { return VideoItem.thumbnail(for: video.id) }
        return video.thumbnail.isEmpty ? VideoItem.thumbnail(for: video.id) : video.thumbnail
    }

    private var durationLabel: String? {
        guard !video.isLive, video.durationSec > 0 else { return nil }
        return Parsing.durationText(Double(video.durationSec))
    }

    private var metaText: String {
        var parts: [String] = []
        if !settingsStore.settings.hideViewCounts, video.viewCount >= 0 {
            parts.append("\(Parsing.compactCount(video.viewCount)) views")
        }
        if let uploaded = video.uploadedText, !uploaded.isEmpty {
            parts.append(uploaded)
        } else if let date = video.uploadedAt {
            parts.append(Parsing.relativeText(date))
        }
        if parts.isEmpty, video.isLive { parts.append("Live now") }
        return parts.joined(separator: " • ")
    }
}

struct VideoRow: View {
    @EnvironmentObject private var settingsStore: SettingsStore

    let video: VideoItem
    var progress: Double? = nil
    var showChannel: Bool = true
    var removeLabel: String? = nil
    var onRemove: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            NavigationLink(value: Route.watch(id: video.id, start: 0)) {
                HStack(alignment: .top, spacing: 12) {
                    ThumbnailView(
                        url: previewURL,
                        durationText: durationLabel,
                        isLive: video.isLive,
                        progress: progress
                    )
                    .frame(width: 160)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(video.title.isEmpty ? "Untitled" : video.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if showChannel, !video.channelName.isEmpty {
                            Text(video.channelName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        if !metaText.isEmpty {
                            Text(metaText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let onRemove = onRemove {
                Button(role: .destructive) {
                    onRemove()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(removeLabel ?? "Remove")
            }
        }
    }

    private var previewURL: String {
        if video.isShort { return VideoItem.thumbnail(for: video.id) }
        return video.thumbnail.isEmpty ? VideoItem.thumbnail(for: video.id) : video.thumbnail
    }

    private var durationLabel: String? {
        guard !video.isLive, video.durationSec > 0 else { return nil }
        return Parsing.durationText(Double(video.durationSec))
    }

    private var metaText: String {
        var parts: [String] = []
        if !settingsStore.settings.hideViewCounts, video.viewCount >= 0 {
            parts.append("\(Parsing.compactCount(video.viewCount)) views")
        }
        if let uploaded = video.uploadedText, !uploaded.isEmpty {
            parts.append(uploaded)
        }
        if parts.isEmpty, video.isLive { parts.append("Live now") }
        return parts.joined(separator: " • ")
    }
}

struct ChannelCard: View {
    let channel: ChannelItem

    var body: some View {
        NavigationLink(value: Route.channel(id: channel.id)) {
            VStack(spacing: 8) {
                RemoteAvatar(url: channel.avatar, size: 76, name: channel.name)
                HStack(spacing: 4) {
                    Text(channel.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if channel.verified {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 8)
            .cardBackground()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var subtitle: String {
        if let handle = channel.handle, !handle.isEmpty { return handle }
        if channel.subscribers >= 0 { return "\(Parsing.compactCount(channel.subscribers)) subscribers" }
        return "Channel"
    }
}

struct PlaylistCard: View {
    let playlist: PlaylistItem

    var body: some View {
        NavigationLink(value: Route.playlist(id: playlist.id)) {
            VStack(alignment: .leading, spacing: 8) {
                ThumbnailView(
                    url: playlist.thumbnail,
                    durationText: countLabel
                )
                .overlay(alignment: .bottomLeading) {
                    Image(systemName: "play.square.stack.fill")
                        .font(.title3)
                        .foregroundStyle(.white)
                        .shadow(radius: 2)
                        .padding(8)
                }
                Text(playlist.name.isEmpty ? "Playlist" : playlist.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !playlist.uploader.isEmpty || countLabel != nil {
                    Text([playlist.uploader, countLabel ?? ""].filter { !$0.isEmpty }.joined(separator: " • "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var countLabel: String? {
        guard playlist.count >= 0 else { return nil }
        return "\(playlist.count) videos"
    }
}

struct ContentItemCard: View {
    let item: ContentItem

    var body: some View {
        switch item {
        case .video(let video):
            VideoCard(video: video)
        case .channel(let channel):
            ChannelCard(channel: channel)
        case .playlist(let playlist):
            PlaylistCard(playlist: playlist)
        }
    }
}

// MARK: - Small building blocks

struct Chip: View {
    let title: String
    var isSelected: Bool = false
    var systemImage: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage = systemImage {
                    Image(systemName: systemImage).font(.caption)
                }
                Text(title).font(.subheadline.weight(isSelected ? .semibold : .regular))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? Color.accentColor : Color.gray.opacity(0.16))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct SectionTitle: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.bold))
            Spacer()
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action).font(.subheadline)
            }
        }
    }
}

struct LoadingView: View {
    var text: String = "Loading…"

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(text).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

struct ErrorStateView: View {
    let message: String
    var retryTitle: String = "Try again"
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.largeTitle)
                .foregroundStyle(.orange)
            Text("Something went wrong")
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(retryTitle, action: retry)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
    }
}

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 42))
                .foregroundStyle(.secondary.opacity(0.7))
            Text(title).font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 20)
    }
}

/// Grid used by feeds and search results. One column on phones, several on iPad/Mac.
enum GridMetrics {
    static let columns = [GridItem(.adaptive(minimum: 260, maximum: 440), spacing: 18, alignment: .top)]
    static let rowColumns = [GridItem(.adaptive(minimum: 320, maximum: 520), spacing: 18, alignment: .top)]
}
