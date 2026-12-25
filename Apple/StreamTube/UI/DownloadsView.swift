import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject private var downloadManager: DownloadManager

    @State private var playingItem: DownloadItem?
    @State private var showClearConfirm = false
    @State private var showMissingAlert = false

    private var completedCount: Int {
        downloadManager.items.filter { $0.status == .completed }.count
    }

    private var activeCount: Int {
        downloadManager.items.filter { $0.status == .downloading || $0.status == .queued }.count
    }

    private var finishedItemsExist: Bool {
        downloadManager.items.contains { $0.status == .completed || $0.status == .failed || $0.status == .cancelled }
    }

    private var totalBytes: Int64 {
        downloadManager.items.filter { $0.status == .completed }.reduce(0) { $0 + $1.fileSizeBytes }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if downloadManager.items.isEmpty {
                    EmptyStateView(
                        systemImage: "arrow.down.circle",
                        title: "No downloads yet",
                        message: "Open any video and tap Download to save it for offline watching. Video and audio-only downloads are saved on this device."
                    )
                } else {
                    summary
                    ForEach(downloadManager.items) { item in
                        DownloadRow(
                            item: item,
                            onPlay: { play(item) },
                            onCancel: { downloadManager.cancel(item.id) },
                            onRetry: { downloadManager.retry(item.id) },
                            onRemove: { downloadManager.remove(item.id) }
                        )
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Downloads")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) {
                    showClearConfirm = true
                } label: {
                    Label("Clear finished", systemImage: "trash")
                }
                .disabled(!finishedItemsExist)
            }
        }
        .confirmationDialog("Clear finished downloads?", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("Clear finished", role: .destructive) {
                downloadManager.clearFinished()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Completed offline files and failed or cancelled entries are removed from this device.")
        }
        .alert("Download unavailable", isPresented: $showMissingAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The offline file for this download is missing. Remove the entry and download the video again.")
        }
        .sheet(item: $playingItem) { item in
            if let url = downloadManager.localURL(for: item) {
                LocalPlayerSheet(item: item, url: url)
            } else {
                Text("The offline file is missing.")
                    .padding(24)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            if activeCount > 0 {
                Text("\(activeCount) download\(activeCount == 1 ? "" : "s") in progress. Keep StreamTube open until \(activeCount == 1 ? "it finishes" : "they finish").")
                    .font(.subheadline.weight(.medium))
            }
            if completedCount > 0 || totalBytes > 0 {
                Text("\(completedCount) offline • \(Parsing.byteCount(totalBytes)) stored on this device")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .cardBackground()
    }

    private func play(_ item: DownloadItem) {
        guard downloadManager.localURL(for: item) != nil else {
            showMissingAlert = true
            return
        }
        playingItem = item
    }
}

private struct DownloadRow: View {
    let item: DownloadItem
    let onPlay: () -> Void
    let onCancel: () -> Void
    let onRetry: () -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onPlay) {
                ThumbnailView(
                    url: item.thumbnail.isEmpty ? VideoItem.thumbnail(for: item.videoId) : item.thumbnail,
                    durationText: item.durationSec > 0 ? Parsing.durationText(Double(item.durationSec)) : nil,
                    progress: item.status == .completed ? 1 : (item.status == .downloading ? item.progress : nil)
                )
                .frame(width: 160)
            }
            .buttonStyle(.plain)
            .disabled(item.status != .completed)
            .accessibilityLabel(item.status == .completed ? "Play offline" : "Download thumbnail")

            VStack(alignment: .leading, spacing: 6) {
                Text(item.title.isEmpty ? "Untitled" : item.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !item.channelName.isEmpty {
                    Text(item.channelName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                statusView

                HStack(spacing: 8) {
                    switch item.status {
                    case .completed:
                        Button(action: onPlay) {
                            Label("Play", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        Button(role: .destructive, action: onRemove) {
                            Label("Remove", systemImage: "trash")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    case .downloading, .queued:
                        Button(action: onCancel) {
                            Label("Cancel", systemImage: "xmark")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    case .failed, .cancelled:
                        Button(action: onRetry) {
                            Label("Retry", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        Button(role: .destructive, action: onRemove) {
                            Label("Remove", systemImage: "trash")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .cardBackground()
    }

    @ViewBuilder
    private var statusView: some View {
        switch item.status {
        case .queued:
            HStack(spacing: 6) {
                Image(systemName: "clock")
                Text("Waiting in queue…")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        case .downloading:
            VStack(alignment: .leading, spacing: 4) {
                ProgressView(value: min(max(item.progress, 0), 1))
                    .progressViewStyle(.linear)
                Text("Downloading \(Int((item.progress * 100).rounded()))% • \(qualityLabel)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        case .completed:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(completedLabel)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        case .failed:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Download failed")
                }
                .font(.caption.weight(.medium))
                if let message = item.errorMessage, !message.isEmpty {
                    Text(message)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        case .cancelled:
            HStack(spacing: 6) {
                Image(systemName: "xmark.circle")
                Text("Cancelled")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var qualityLabel: String {
        if item.audioOnly { return "Audio" }
        if item.qualityHeight > 0 { return "\(item.qualityHeight)p" }
        return "Best available"
    }

    private var completedLabel: String {
        var parts: [String] = ["Available offline"]
        parts.append(qualityLabel)
        if item.fileSizeBytes > 0 { parts.append(Parsing.byteCount(item.fileSizeBytes)) }
        return parts.joined(separator: " • ")
    }
}
