import SwiftUI
#if os(iOS)
import UIKit
#endif

struct SettingsView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore

    @State private var newKeyword = ""
    @State private var showResetConfirm = false

    private var settings: AppSettings { settingsStore.settings }

    private static let languageOptions: [(code: String, name: String)] = [
        ("en", "English"),
        ("vi", "Tiếng Việt"),
        ("es", "Español"),
        ("fr", "Français"),
        ("de", "Deutsch"),
        ("ja", "日本語"),
        ("ko", "한국어"),
        ("zh-Hans", "简体中文"),
        ("zh-Hant", "繁體中文"),
        ("pt", "Português"),
        ("ru", "Русский"),
        ("hi", "हिन्दी"),
        ("id", "Bahasa Indonesia"),
        ("th", "ไทย"),
        ("ar", "العربية"),
        ("tr", "Türkçe"),
        ("it", "Italiano"),
        ("nl", "Nederlands"),
        ("pl", "Polski"),
        ("uk", "Українська"),
        ("sv", "Svenska"),
    ]

    private static let regionOptions: [(code: String, name: String)] = [
        ("US", "United States"),
        ("VN", "Vietnam"),
        ("GB", "United Kingdom"),
        ("CA", "Canada"),
        ("AU", "Australia"),
        ("IN", "India"),
        ("SG", "Singapore"),
        ("JP", "Japan"),
        ("KR", "South Korea"),
        ("DE", "Germany"),
        ("FR", "France"),
        ("ES", "Spain"),
        ("IT", "Italy"),
        ("BR", "Brazil"),
        ("MX", "Mexico"),
        ("ID", "Indonesia"),
        ("TH", "Thailand"),
        ("PH", "Philippines"),
        ("MY", "Malaysia"),
        ("NL", "Netherlands"),
        ("PL", "Poland"),
        ("RU", "Russia"),
        ("TR", "Turkey"),
        ("SA", "Saudi Arabia"),
        ("AE", "United Arab Emirates"),
        ("ZA", "South Africa"),
        ("SE", "Sweden"),
        ("CH", "Switzerland"),
        ("AT", "Austria"),
        ("BE", "Belgium"),
        ("PT", "Portugal"),
        ("IE", "Ireland"),
        ("NZ", "New Zealand"),
        ("AR", "Argentina"),
        ("CL", "Chile"),
        ("CO", "Colombia"),
        ("TW", "Taiwan"),
        ("HK", "Hong Kong"),
    ]

    var body: some View {
        Form {
            appearanceSection
            contentFiltersSection
            playbackSection
            sponsorBlockSection
            deArrowSection
            rydSection
            downloadsSection
            privacySection
            networkSection
            resetSection
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .confirmationDialog("Reset all settings?", isPresented: $showResetConfirm, titleVisibility: .visible) {
            Button("Reset settings", role: .destructive) {
                settingsStore.reset()
                newKeyword = ""
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Playback, filters, SponsorBlock, network and appearance settings return to defaults. Your library, history, account and downloads are kept.")
        }
    }

    // MARK: Appearance

    @ViewBuilder
    private var appearanceSection: some View {
        Section {
            Picker("Theme", selection: binding(\.theme)) {
                ForEach(ThemeMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.menu)

            VStack(alignment: .leading, spacing: 8) {
                Text("Accent color")
                    .font(.subheadline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(AppTheme.accentChoices.indices, id: \.self) { index in
                            let choice = AppTheme.accentChoices[index]
                            let selected = settings.accentHex.caseInsensitiveCompare(choice.hex) == .orderedSame
                            Button {
                                settingsStore.update { $0.accentHex = choice.hex }
                            } label: {
                                Circle()
                                    .fill(Color(hex: choice.hex))
                                    .frame(width: 30, height: 30)
                                    .overlay {
                                        if selected {
                                            Image(systemName: "checkmark")
                                                .font(.caption.weight(.bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                                    .overlay {
                                        Circle()
                                            .stroke(selected ? Color.primary : Color.clear, lineWidth: 2)
                                            .padding(-3)
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(choice.name)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, 3)
                }
            }

            Toggle("Rounded thumbnails", isOn: binding(\.roundedThumbnails))
            Toggle("Show Shorts tab", isOn: binding(\.showShortsTab))
        } header: {
            Text("Appearance")
        } footer: {
            Text("The accent color tints buttons, selected chips and progress bars across the app.")
        }
    }

    // MARK: Content filters

    @ViewBuilder
    private var contentFiltersSection: some View {
        Section {
            Toggle("Hide Shorts in feeds", isOn: binding(\.hideShorts))
            Toggle("Hide live streams", isOn: binding(\.hideLive))
            Toggle("Hide upcoming and premieres", isOn: binding(\.hideUpcoming))
            Toggle("Hide fully watched videos", isOn: binding(\.hideWatched))
            Toggle("Hide channel avatars", isOn: binding(\.hideChannelAvatars))
            Toggle("Hide view counts", isOn: binding(\.hideViewCounts))
            Toggle("Hide comments", isOn: binding(\.hideComments))
            Toggle("Hide related videos", isOn: binding(\.hideRelated))
            Toggle("Hide description", isOn: binding(\.hideDescription))
            Toggle("Hide chapters", isOn: binding(\.hideChapters))
        } header: {
            Text("Content filters")
        } footer: {
            Text("Filters apply to the home feed, search results, subscriptions, channel tabs, playlists and related videos.")
        }

        Section {
            HStack(spacing: 8) {
                TextField("Add a word or phrase to hide", text: $newKeyword)
                    .autocorrectionDisabled()
                    .onSubmit { addKeyword() }
                Button("Add") { addKeyword() }
                    .disabled(newKeyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if settings.blockedKeywords.isEmpty {
                Text("No blocked keywords yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(settings.blockedKeywords, id: \.self) { keyword in
                    HStack {
                        Text(keyword)
                        Spacer()
                        Button(role: .destructive) {
                            settingsStore.update { $0.blockedKeywords.removeAll { $0 == keyword } }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(keyword)")
                    }
                }
            }
        } header: {
            Text("Blocked keywords")
        } footer: {
            Text("Videos, channels and playlists whose title, channel name or name contains one of these words are hidden from every feed.")
        }

        Section {
            if libraryStore.data.blockedChannels.isEmpty {
                Text("No blocked channels.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(libraryStore.data.blockedChannels) { channel in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(channel.name.isEmpty ? channel.channelId : channel.name)
                            Text("Blocked \(Parsing.relativeText(channel.blockedAt))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Unblock") {
                            libraryStore.unblockChannel(channel.channelId)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            if !settings.notInterested.isEmpty {
                Button("Clear \"not interested\" marks (\(settings.notInterested.count))") {
                    settingsStore.update { $0.notInterested = [] }
                }
            }
        } header: {
            Text("Blocked channels")
        } footer: {
            Text("Block a channel from its channel page or from the watch screen. Blocking is local to this device.")
        }
    }

    // MARK: Playback

    @ViewBuilder
    private var playbackSection: some View {
        Section {
            Picker("Preferred quality", selection: binding(\.preferredQuality)) {
                ForEach(qualityChoices, id: \.self) { value in
                    Text(qualityLabel(value)).tag(value)
                }
            }
            .pickerStyle(.menu)

            Picker("Default speed", selection: binding(\.defaultSpeed)) {
                ForEach(speedChoices, id: \.self) { value in
                    Text(speedLabel(value)).tag(value)
                }
            }
            .pickerStyle(.menu)

            Toggle("Remember speed per channel", isOn: binding(\.rememberSpeedPerChannel))
            Toggle("Autoplay next video", isOn: binding(\.autoplayNext))
            Toggle("Loop videos", isOn: binding(\.loop))
            Toggle("Resume from where you left off", isOn: binding(\.resumePlayback))
            Toggle("Keep playing in background", isOn: binding(\.backgroundPlay))
            Toggle("Prefer original audio track", isOn: binding(\.forceOriginalAudio))
            Toggle("Captions on by default", isOn: binding(\.captionsByDefault))
            Toggle("Shorts auto-advance", isOn: binding(\.shortsAutoAdvance))
        } header: {
            Text("Playback")
        } footer: {
            Text("Streams play as HLS when YouTube provides it, with a progressive fallback. Background audio and remote controls use the system Now Playing panel; keep playing in background lets audio continue when the app is not on screen.")
        }
    }

    // MARK: SponsorBlock

    @ViewBuilder
    private var sponsorBlockSection: some View {
        Section {
            Toggle("Enable SponsorBlock", isOn: binding(\.sbEnabled))
            ForEach(SponsorCategory.all) { category in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color(hex: category.colorHex))
                            .frame(width: 10, height: 10)
                        Text(category.label)
                            .font(.subheadline.weight(.semibold))
                    }
                    Text(category.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Picker("Action for \(category.label)", selection: sponsorActionBinding(for: category.key)) {
                        ForEach(SegmentAction.allCases) { action in
                            Text(action.label).tag(action)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 2)
                .disabled(!settings.sbEnabled)
            }
            Picker("Minimum segment length", selection: binding(\.sbMinDuration)) {
                ForEach(minimumDurationChoices, id: \.self) { value in
                    Text(value <= 0 ? "Any length" : "At least \(Int(value))s").tag(value)
                }
            }
            .pickerStyle(.menu)
            .disabled(!settings.sbEnabled)
        } header: {
            Text("SponsorBlock")
        } footer: {
            Text("Segments come from the SponsorBlock community API for the categories above. \"Skip automatically\" jumps past segments as they start; \"Show a skip button\" offers a button; \"Show on seek bar only\" keeps the segment saved without interrupting playback.")
        }

        Section {
            TextField("SponsorBlock server", text: binding(\.sbServer))
                .autocorrectionDisabled()
            TextField("Hashed user ID (optional, for skip statistics)", text: binding(\.sbUserID))
                .autocorrectionDisabled()
        } header: {
            Text("SponsorBlock server")
        } footer: {
            Text("Only change the server if you use a mirror. Skipped segments are reported as viewed when the API returns a UUID.")
        }
    }

    // MARK: DeArrow

    @ViewBuilder
    private var deArrowSection: some View {
        Section {
            Toggle("Community titles", isOn: binding(\.daTitles))
            Toggle("Community thumbnails", isOn: binding(\.daThumbnails))
            TextField("DeArrow API server", text: binding(\.daServer))
                .autocorrectionDisabled()
            TextField("DeArrow thumbnail server", text: binding(\.daThumbServer))
                .autocorrectionDisabled()
        } header: {
            Text("DeArrow")
        } footer: {
            Text("DeArrow replaces clickbait titles and thumbnails with community suggestions. Titles replace the video heading on the watch screen, and thumbnails replace the loading poster. Original titles stay one tap away.")
        }
    }

    // MARK: Return YouTube Dislike

    @ViewBuilder
    private var rydSection: some View {
        Section {
            Toggle("Show Return YouTube Dislike estimates", isOn: binding(\.rydEnabled))
            Toggle("Show like percentage", isOn: binding(\.rydPercentage))
                .disabled(!settings.rydEnabled)
        } header: {
            Text("Return YouTube Dislike")
        } footer: {
            Text("Dislike counts are community estimates from returnyoutubedislikeapi.com. They are shown on the watch screen next to the title.")
        }
    }

    // MARK: Downloads

    @ViewBuilder
    private var downloadsSection: some View {
        Section {
            Picker("Default download quality", selection: binding(\.dlQuality)) {
                ForEach(downloadQualityChoices, id: \.self) { value in
                    Text(value == 0 ? "Best available" : "\(value)p").tag(value)
                }
            }
            .pickerStyle(.menu)
            Toggle("Download audio only by default", isOn: binding(\.dlAudioOnly))
        } header: {
            Text("Downloads")
        } footer: {
            Text("The Download button on the watch screen uses these defaults and also lets you pick another quality for one video. Downloads are stored on this device; live streams and encrypted HLS playlists can't be saved.")
        }
    }

    // MARK: History and privacy

    @ViewBuilder
    private var privacySection: some View {
        Section {
            Toggle("Save watch history and resume positions", isOn: binding(\.saveWatchHistory))
            Toggle("Save search history", isOn: binding(\.saveSearchHistory))
            Button(role: .destructive) {
                libraryStore.clearHistory()
            } label: {
                Text("Clear watch history (\(libraryStore.data.history.count))")
            }
            .disabled(libraryStore.data.history.isEmpty)
            Button(role: .destructive) {
                libraryStore.clearSearches()
            } label: {
                Text("Clear search history (\(libraryStore.data.searches.count))")
            }
            .disabled(libraryStore.data.searches.isEmpty)
        } header: {
            Text("History & privacy")
        } footer: {
            Text("History, subscriptions, playlists and searches stay in JSON files in this app's Application Support folder. Sign-in tokens live in the Keychain, never in those files. Turning off watch history stops recording new progress; existing history stays until you clear it.")
        }
    }

    // MARK: Network and region

    @ViewBuilder
    private var networkSection: some View {
        Section {
            Picker("Proxy", selection: binding(\.proxyType)) {
                ForEach(ProxyType.allCases) { type in
                    Text(type.label).tag(type)
                }
            }
            .pickerStyle(.menu)
            if settings.proxyType != .none {
                TextField("Proxy host", text: binding(\.proxyHost))
                    .autocorrectionDisabled()
                TextField("Port", text: proxyPortBinding)
            }
        } header: {
            Text("Proxy")
        } footer: {
            Text("The proxy applies to API calls, SponsorBlock, DeArrow and downloads. Video playback uses the system HTTP stack. Leave the proxy off if unsure.")
        }

        Section {
            Picker("Content language", selection: binding(\.contentLanguage)) {
                ForEach(languageChoices.indices, id: \.self) { index in
                    let option = languageChoices[index]
                    Text("\(option.name) (\(option.code))").tag(option.code)
                }
            }
            .pickerStyle(.menu)
            Picker("Content region", selection: binding(\.contentRegion)) {
                ForEach(regionChoices.indices, id: \.self) { index in
                    let option = regionChoices[index]
                    Text("\(option.name) (\(option.code))").tag(option.code)
                }
            }
            .pickerStyle(.menu)
        } header: {
            Text("Language & region")
        } footer: {
            Text("Language and region are sent with YouTube requests so feeds, search, titles and captions come back in the right language and for the right country.")
        }
    }

    // MARK: Reset

    @ViewBuilder
    private var resetSection: some View {
        Section {
            Button(role: .destructive) {
                showResetConfirm = true
            } label: {
                Label("Reset all settings", systemImage: "arrow.counterclockwise")
            }
        } footer: {
            Text("This does not sign you out, delete downloads or clear your library.")
        }
    }

    // MARK: Bindings

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { settingsStore.settings[keyPath: keyPath] },
            set: { newValue in
                settingsStore.update { $0[keyPath: keyPath] = newValue }
            }
        )
    }

    private func sponsorActionBinding(for key: String) -> Binding<SegmentAction> {
        Binding(
            get: { settingsStore.settings.sbAction(for: key) },
            set: { action in
                settingsStore.update { $0.sbActions[key] = action }
            }
        )
    }

    private var proxyPortBinding: Binding<String> {
        Binding(
            get: {
                let port = settingsStore.settings.proxyPort
                return port > 0 ? String(port) : ""
            },
            set: { text in
                let digits = text.filter { $0.isNumber }
                let value = min(Int(digits.prefix(5)) ?? 0, 65535)
                settingsStore.update { $0.proxyPort = value }
            }
        )
    }

    // MARK: Choices

    private var qualityChoices: [Int] {
        Array(Set([0, 360, 480, 720, 1080, 1440, 2160, settings.preferredQuality])).sorted()
    }

    private func qualityLabel(_ value: Int) -> String {
        value == 0 ? "Auto (up to 4K)" : "\(value)p"
    }

    private var speedChoices: [Double] {
        Array(Set([0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, settings.defaultSpeed])).sorted()
    }

    private func speedLabel(_ value: Double) -> String {
        if value == 1.0 { return "Normal (1×)" }
        var text = String(format: "%.2f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return "\(text)×"
    }

    private var minimumDurationChoices: [Double] {
        Array(Set([0.0, 1.0, 2.0, 3.0, 5.0, 10.0, 15.0, settings.sbMinDuration])).sorted()
    }

    private var downloadQualityChoices: [Int] {
        Array(Set([0, 360, 480, 720, 1080, 1440, 2160, settings.dlQuality])).sorted()
    }

    private var languageChoices: [(code: String, name: String)] {
        let current = settings.contentLanguage
        var options = Self.languageOptions
        if !options.contains(where: { $0.code.caseInsensitiveCompare(current) == .orderedSame }) {
            options.insert((current, current), at: 0)
        }
        return options
    }

    private var regionChoices: [(code: String, name: String)] {
        let current = settings.contentRegion
        var options = Self.regionOptions
        if !options.contains(where: { $0.code.caseInsensitiveCompare(current) == .orderedSame }) {
            options.insert((current, current), at: 0)
        }
        return options
    }

    // MARK: Keyword action

    private func addKeyword() {
        let trimmed = newKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let exists = settingsStore.settings.blockedKeywords.contains { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        if !exists {
            settingsStore.update { $0.blockedKeywords.append(trimmed) }
        }
        newKeyword = ""
    }
}
