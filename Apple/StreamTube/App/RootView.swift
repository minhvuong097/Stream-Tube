import SwiftUI
import Combine

struct RootView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore
    @EnvironmentObject private var accountStore: AccountStore
    @EnvironmentObject private var downloadManager: DownloadManager

    @State private var deepLink: Route?

    var body: some View {
        Group {
            #if os(iOS)
            PhoneRootView()
            #else
            MacRootView()
            #endif
        }
        .sheet(item: $deepLink) { route in
            NavigationStack {
                RouteView(route: route)
                    .streamTubeDestinations()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { deepLink = nil }
                        }
                    }
            }
            .environmentObject(settingsStore)
            .environmentObject(libraryStore)
            .environmentObject(accountStore)
            .environmentObject(downloadManager)
            .tint(AppTheme.accent(settingsStore.settings))
            .preferredColorScheme(AppTheme.colorScheme(settingsStore.settings.theme))
        }
        .onOpenURL { url in
            if let link = LinkParser.parse(url.absoluteString) {
                deepLink = Route.from(link)
            }
        }
        .task {
            downloadManager.resumePending()
        }
        .onAppear {
            let proxy = settingsStore.settings.proxy
            Task { await HTTPClient.shared.updateProxy(proxy) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .streamTubeProxyChanged)) { notification in
            guard let proxy = notification.object as? ProxySettings else { return }
            Task { await HTTPClient.shared.updateProxy(proxy) }
        }
    }
}

// MARK: - iPhone / iPad

private enum PhoneTab: Hashable {
    case home, search, shorts, subscriptions, library
}

struct PhoneRootView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @State private var selection: PhoneTab = .home

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack {
                HomeView().streamTubeDestinations()
            }
            .tabItem { Label("Home", systemImage: "house.fill") }
            .tag(PhoneTab.home)

            NavigationStack {
                SearchView().streamTubeDestinations()
            }
            .tabItem { Label("Search", systemImage: "magnifyingglass") }
            .tag(PhoneTab.search)

            if settingsStore.settings.showShortsTab {
                NavigationStack {
                    ShortsView().streamTubeDestinations()
                }
                .tabItem { Label("Shorts", systemImage: "play.square.stack.fill") }
                .tag(PhoneTab.shorts)
            }

            NavigationStack {
                SubscriptionsView().streamTubeDestinations()
            }
            .tabItem { Label("Subscriptions", systemImage: "play.rectangle.on.rectangle.fill") }
            .tag(PhoneTab.subscriptions)

            NavigationStack {
                LibraryView().streamTubeDestinations()
            }
            .tabItem { Label("Library", systemImage: "books.vertical.fill") }
            .tag(PhoneTab.library)
        }
        .onChange(of: settingsStore.settings.showShortsTab) { _, show in
            if !show && selection == .shorts { selection = .home }
        }
    }
}

// MARK: - Mac

private enum MacSection: String, CaseIterable, Identifiable, Hashable {
    case home, shorts, search, subscriptions, library, downloads, account, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .shorts: return "Shorts"
        case .search: return "Search"
        case .subscriptions: return "Subscriptions"
        case .library: return "Library"
        case .downloads: return "Downloads"
        case .account: return "Account"
        case .settings: return "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house.fill"
        case .shorts: return "play.square.stack.fill"
        case .search: return "magnifyingglass"
        case .subscriptions: return "play.rectangle.on.rectangle.fill"
        case .library: return "books.vertical.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .account: return "person.crop.circle.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

#if os(macOS)
struct MacRootView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @State private var section: MacSection = .home
    @State private var path = NavigationPath()

    var body: some View {
        NavigationSplitView {
            List(selection: $section) {
                Section("Watch") {
                    Label("Home", systemImage: MacSection.home.systemImage).tag(MacSection.home)
                    if settingsStore.settings.showShortsTab {
                        Label("Shorts", systemImage: MacSection.shorts.systemImage).tag(MacSection.shorts)
                    }
                    Label("Search", systemImage: MacSection.search.systemImage).tag(MacSection.search)
                }
                Section("Your YouTube") {
                    Label("Subscriptions", systemImage: MacSection.subscriptions.systemImage).tag(MacSection.subscriptions)
                    Label("Library", systemImage: MacSection.library.systemImage).tag(MacSection.library)
                    Label("Downloads", systemImage: MacSection.downloads.systemImage).tag(MacSection.downloads)
                }
                Section("App") {
                    Label("Account", systemImage: MacSection.account.systemImage).tag(MacSection.account)
                    Label("Settings", systemImage: MacSection.settings.systemImage).tag(MacSection.settings)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 215, max: 260)
        } detail: {
            NavigationStack(path: $path) {
                sectionView
                    .streamTubeDestinations()
            }
            .id(section)
        }
        .onChange(of: section) { _, _ in
            path = NavigationPath()
        }
        .onReceive(NotificationCenter.default.publisher(for: .streamTubeOpenSettings)) { _ in
            section = .settings
        }
        .onChange(of: settingsStore.settings.showShortsTab) { _, show in
            if !show && section == .shorts { section = .home }
        }
    }

    @ViewBuilder
    private var sectionView: some View {
        switch section {
        case .home: HomeView()
        case .shorts: ShortsView()
        case .search: SearchView()
        case .subscriptions: SubscriptionsView()
        case .library: LibraryView()
        case .downloads: DownloadsView()
        case .account: AccountView()
        case .settings: SettingsView()
        }
    }
}
#endif
