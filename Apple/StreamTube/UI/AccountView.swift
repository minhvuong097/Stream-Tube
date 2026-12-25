import SwiftUI
import Foundation
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct AccountView: View {
    @EnvironmentObject private var accountStore: AccountStore
    @EnvironmentObject private var libraryStore: LibraryStore
    @EnvironmentObject private var settingsStore: SettingsStore
    @Environment(\.openURL) private var openURL

    @State private var deviceCode: DeviceCodeInfo?
    @State private var isStarting = false
    @State private var isPolling = false
    @State private var errorMessage: String?
    @State private var notice: String?
    @State private var pollTask: Task<Void, Never>?
    @State private var isSyncing = false
    @State private var showSignOutConfirm = false
    @State private var copiedCode = false

    private var options: InnerTubeRequestOptions {
        InnerTubeRequestOptions(language: settingsStore.settings.apiLanguage, region: settingsStore.settings.apiRegion)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if accountStore.isSignedIn {
                    signedInContent
                } else {
                    signedOutContent
                }
                infoSection
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Account")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .confirmationDialog("Sign out of YouTube?", isPresented: $showSignOutConfirm, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) {
                Task { await signOut() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The saved login token is removed from this device. Your subscriptions, playlists, history and downloads stay on this device.")
        }
        .onDisappear {
            stopPolling()
        }
    }

    // MARK: Signed in

    @ViewBuilder
    private var signedInContent: some View {
        if let account = accountStore.account {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    RemoteAvatar(url: account.avatar, size: 64, name: account.name)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(account.name)
                            .font(.title3.weight(.bold))
                            .lineLimit(2)
                        if let handle = account.handle, !handle.isEmpty {
                            Text(handle)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Label("Connected with YouTube TV sign-in", systemImage: "checkmark.shield.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                    Spacer(minLength: 0)
                }

                if let notice = notice {
                    banner(notice, systemImage: "checkmark.circle.fill", color: .green)
                }
                if let errorMessage = errorMessage {
                    banner(errorMessage, systemImage: "exclamationmark.triangle.fill", color: .orange)
                }

                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    Text("Import your subscriptions")
                        .font(.headline)
                    Text("Bring the channels you follow on YouTube into StreamTube's local subscription feed. This only adds channels; it does not remove any you already have on this device.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await syncSubscriptions() }
                    } label: {
                        if isSyncing {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Importing…")
                            }
                        } else {
                            Label("Import subscriptions", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSyncing)
                }

                Divider()

                Button(role: .destructive) {
                    showSignOutConfirm = true
                } label: {
                    Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .buttonStyle(.bordered)
            }
            .padding(16)
            .cardBackground()
        }
    }

    // MARK: Signed out

    @ViewBuilder
    private var signedOutContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 38))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect your YouTube account")
                        .font(.title3.weight(.bold))
                    Text("Use a code on youtube.com/activate. No password is entered in StreamTube.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let notice = notice {
                banner(notice, systemImage: "info.circle.fill", color: .accentColor)
            }
            if let errorMessage = errorMessage {
                banner(errorMessage, systemImage: "exclamationmark.triangle.fill", color: .orange)
            }

            if let code = deviceCode {
                codePanel(code)
            } else {
                Button {
                    Task { await beginSignIn() }
                } label: {
                    if isStarting {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("Requesting code…")
                        }
                    } else {
                        Label("Get sign-in code", systemImage: "key.fill")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isStarting)

                VStack(alignment: .leading, spacing: 8) {
                    instruction(1, "Tap “Get sign-in code” above.")
                    instruction(2, "Open youtube.com/activate on this device or your phone and sign in.")
                    instruction(3, "Enter the code shown here and approve access. This screen updates automatically.")
                }
                .padding(.top, 2)
            }
        }
        .padding(16)
        .cardBackground()
    }

    private func codePanel(_ code: DeviceCodeInfo) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your sign-in code")
                .font(.headline)

            Text(code.userCode)
                .font(.system(size: 34, weight: .bold, design: .monospaced))
                .kerning(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.gray.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel("Sign-in code \(code.userCode)")

            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(expiryText(code, now: context.date))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    if let url = code.activateURL {
                        openURL(url)
                    }
                } label: {
                    Label("Open youtube.com/activate", systemImage: "safari")
                }
                .buttonStyle(.borderedProminent)

                Button {
                    copyCode(code.userCode)
                } label: {
                    Label(copiedCode ? "Copied" : "Copy code", systemImage: copiedCode ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.bordered)
            }

            if isPolling {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Waiting for approval on YouTube…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button("Cancel") {
                        stopPolling()
                    }
                    .font(.footnote)
                }
                .padding(.top, 2)
            }

            Text("Tip: if youtube.com/activate shows a different code, type the code above manually. Codes expire after about 30 minutes.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Info

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How StreamTube uses your account")
                .font(.headline)
            bullet("tv", "StreamTube signs in with YouTube's TV device flow. The refresh token is kept in the iOS/macOS Keychain.")
            bullet("hand.thumbsup", "Like and dislike videos, and subscribe or unsubscribe from channels.")
            bullet("arrow.triangle.2.circlepath", "Import the channels you follow into your local subscription feed.")
            bullet("house", "Your home feed can use YouTube's signed-in recommendations when available.")
            bullet("eye.slash", "Comments and browsing otherwise stay read-only. Without an account, StreamTube works fully for watching, local subscriptions, playlists, history and downloads.")
        }
        .padding(16)
        .cardBackground()
    }

    private func banner(_ text: String, systemImage: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(color)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func instruction(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(number).")
                .font(.subheadline.weight(.semibold))
                .frame(width: 20, alignment: .leading)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bullet(_ systemImage: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: systemImage)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .padding(.top, 1)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func expiryText(_ code: DeviceCodeInfo, now: Date) -> String {
        let remaining = max(0, Int(code.expiresAt.timeIntervalSince(now)))
        if remaining == 0 { return "Code expired. Tap Cancel and request a new code." }
        let minutes = remaining / 60
        let seconds = remaining % 60
        return String(format: "Code expires in %d:%02d", minutes, seconds)
    }

    // MARK: Sign-in flow

    @MainActor
    private func beginSignIn() async {
        guard !isStarting else { return }
        isStarting = true
        errorMessage = nil
        notice = nil
        copiedCode = false
        do {
            let code = try await accountStore.startSignIn()
            deviceCode = code
            isStarting = false
            isPolling = true
            pollTask?.cancel()
            pollTask = Task { await pollLoop(code) }
        } catch {
            isStarting = false
            isPolling = false
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func pollLoop(_ code: DeviceCodeInfo) async {
        var interval: UInt64 = UInt64(max(1, code.intervalSec)) * 1_000_000_000
        while !Task.isCancelled {
            if Date() >= code.expiresAt {
                errorMessage = "The sign-in code expired. Request a new code to try again."
                break
            }
            do {
                try await Task.sleep(nanoseconds: interval)
            } catch {
                return
            }
            if Task.isCancelled { return }
            do {
                let outcome = try await accountStore.poll(code)
                if Task.isCancelled { return }
                switch outcome {
                case .pending:
                    continue
                case .slowDown:
                    interval = min(interval + 5_000_000_000, 30_000_000_000)
                    continue
                case .approved(let info):
                    deviceCode = nil
                    isPolling = false
                    pollTask = nil
                    notice = "Signed in as \(info.name). You can now like videos and import your subscriptions."
                    return
                }
            } catch {
                if Task.isCancelled { return }
                deviceCode = nil
                isPolling = false
                pollTask = nil
                errorMessage = error.localizedDescription
                return
            }
        }
        if !Task.isCancelled {
            deviceCode = nil
            isPolling = false
            pollTask = nil
        }
    }

    @MainActor
    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
        deviceCode = nil
        isPolling = false
    }

    @MainActor
    private func copyCode(_ code: String) {
        #if os(iOS)
        UIPasteboard.general.string = code
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        #endif
        copiedCode = true
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            copiedCode = false
        }
    }

    @MainActor
    private func syncSubscriptions() async {
        guard !isSyncing else { return }
        isSyncing = true
        errorMessage = nil
        notice = nil
        do {
            let channels = try await accountStore.subscribedChannels(options: options)
            if channels.isEmpty {
                notice = "YouTube didn't return any channels to import."
            } else {
                for channel in channels {
                    libraryStore.subscribe(channel)
                }
                notice = "Imported \(channels.count) channel\(channels.count == 1 ? "" : "s"). They are in Subscriptions and the Library tab."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isSyncing = false
    }

    @MainActor
    private func signOut() async {
        stopPolling()
        await accountStore.signOut()
        errorMessage = nil
        notice = "Signed out. Your local library stays on this device."
    }
}
