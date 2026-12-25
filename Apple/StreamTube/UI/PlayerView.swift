import SwiftUI
import AVFoundation
import AVKit
import Combine
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
import QuartzCore
#endif

/// Native player surface with the system controls, used on the watch screen and
/// for offline playback.
struct NativePlayerView: View {
    let player: AVPlayer

    var body: some View {
        #if os(iOS)
        SystemPlayerControllerView(player: player)
        #else
        SystemPlayerView(player: player)
        #endif
    }
}

#if os(iOS)
private struct SystemPlayerControllerView: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.videoGravity = .resizeAspect
        controller.showsPlaybackControls = true
        controller.allowsPictureInPicturePlayback = true
        controller.updatesNowPlayingInfoCenter = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player {
            controller.player = player
        }
    }
}
#else
private struct SystemPlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .inline
        view.videoGravity = .resizeAspect
        view.allowsPictureInPicturePlayback = true
        view.updatesNowPlayingInfoCenter = false
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player {
            view.player = player
        }
    }
}
#endif

/// Bare AVPlayerLayer without controls, used by Shorts so the app can draw
/// its own overlay controls.
struct PlayerLayerView: View {
    let player: AVPlayer
    var videoGravity: AVLayerVideoGravity = .resizeAspectFill

    var body: some View {
        #if os(iOS)
        PlayerLayerUIView(player: player, videoGravity: videoGravity)
        #else
        PlayerLayerNSView(player: player, videoGravity: videoGravity)
        #endif
    }
}

#if os(iOS)
private final class PlayerContainerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

private struct PlayerLayerUIView: UIViewRepresentable {
    let player: AVPlayer
    let videoGravity: AVLayerVideoGravity

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        return view
    }

    func updateUIView(_ view: PlayerContainerView, context: Context) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
        view.playerLayer.videoGravity = videoGravity
    }
}
#else
private final class PlayerContainerNSView: NSView {
    override func makeBackingLayer() -> CALayer {
        let layer = AVPlayerLayer()
        layer.backgroundColor = NSColor.black.cgColor
        return layer
    }

    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    override func layout() {
        super.layout()
        playerLayer.frame = bounds
    }
}

private struct PlayerLayerNSView: NSViewRepresentable {
    let player: AVPlayer
    let videoGravity: AVLayerVideoGravity

    func makeNSView(context: Context) -> PlayerContainerNSView {
        let view = PlayerContainerNSView()
        view.wantsLayer = true
        view.playerLayer.player = player
        view.playerLayer.videoGravity = videoGravity
        return view
    }

    func updateNSView(_ view: PlayerContainerNSView, context: Context) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
        view.playerLayer.videoGravity = videoGravity
    }
}
#endif

/// Plays a completed offline download from its local playlist or MP4 file.
struct LocalPlayerSheet: View {
    let item: DownloadItem
    let url: URL

    @Environment(\.dismiss) private var dismiss
    @State private var player = AVPlayer()
    @State private var isPlaying = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    NativePlayerView(player: player)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .background(Color.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    if let errorMessage = errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }

                    HStack(spacing: 12) {
                        Button {
                            if isPlaying {
                                player.pause()
                            } else {
                                if let duration = player.currentItem?.duration.seconds, duration.isFinite, duration > 0,
                                   player.currentTime().seconds >= duration - 0.5 {
                                    player.seek(to: .zero)
                                }
                                player.play()
                            }
                        } label: {
                            Label(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            player.seek(to: .zero)
                            player.play()
                        } label: {
                            Label("Restart", systemImage: "backward.end.fill")
                        }
                        .buttonStyle(.bordered)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title.isEmpty ? "Downloaded video" : item.title)
                            .font(.headline)
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .navigationTitle("Offline playback")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 760, idealWidth: 900, minHeight: 560, idealHeight: 660)
        #endif
        .onAppear {
            let asset = AVURLAsset(url: url)
            let playable = AVPlayerItem(asset: asset)
            player.replaceCurrentItem(with: playable)
            player.play()
        }
        .onReceive(player.publisher(for: \.timeControlStatus).receive(on: RunLoop.main)) { status in
            isPlaying = status == .playing
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime)) { note in
            if let error = note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error {
                errorMessage = error.localizedDescription
            }
        }
        .onDisappear {
            player.pause()
            player.replaceCurrentItem(with: nil)
        }
    }

    private var subtitle: String {
        var parts: [String] = []
        if !item.channelName.isEmpty { parts.append(item.channelName) }
        if item.audioOnly {
            parts.append("Audio")
        } else if item.qualityHeight > 0 {
            parts.append("\(item.qualityHeight)p")
        }
        if item.fileSizeBytes > 0 { parts.append(Parsing.byteCount(item.fileSizeBytes)) }
        return parts.joined(separator: " • ")
    }
}
