import SwiftUI

@main
struct StreamTubeApp: App {
    @StateObject private var settingsStore = SettingsStore()
    @StateObject private var libraryStore = LibraryStore.shared
    @StateObject private var accountStore = AccountStore.shared
    @StateObject private var downloadManager = DownloadManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settingsStore)
                .environmentObject(libraryStore)
                .environmentObject(accountStore)
                .environmentObject(downloadManager)
                .tint(AppTheme.accent(settingsStore.settings))
                .preferredColorScheme(AppTheme.colorScheme(settingsStore.settings.theme))
        }
        #if os(macOS)
        .defaultSize(width: 1220, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Playback") {
                Button("Settings…") {
                    NotificationCenter.default.post(name: .streamTubeOpenSettings, object: nil)
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
        #endif
    }
}

extension Notification.Name {
    static let streamTubeOpenSettings = Notification.Name("StreamTube.openSettings")
    static let streamTubeOpenSearch = Notification.Name("StreamTube.openSearch")
}
