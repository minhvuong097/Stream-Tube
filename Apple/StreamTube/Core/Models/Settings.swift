import Foundation

// MARK: - Enums used by settings

enum ThemeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

enum ProxyType: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, http, socks
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return "Off"
        case .http: return "HTTP / HTTPS"
        case .socks: return "SOCKS"
        }
    }
}

enum SegmentAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case skip, ask, show, off
    var id: String { rawValue }
    var label: String {
        switch self {
        case .skip: return "Skip automatically"
        case .ask: return "Show a skip button"
        case .show: return "Show on seek bar only"
        case .off: return "Disabled"
        }
    }
}

struct SponsorCategory: Identifiable, Hashable, Sendable {
    let key: String
    let label: String
    let detail: String
    let colorHex: String
    let defaultAction: SegmentAction
    var id: String { key }

    static let all: [SponsorCategory] = [
        SponsorCategory(key: "sponsor", label: "Sponsor", detail: "Paid promotion, paid referrals and direct advertisements", colorHex: "#00D400", defaultAction: .skip),
        SponsorCategory(key: "selfpromo", label: "Unpaid / self promotion", detail: "Merchandise, donations or information about collaborators", colorHex: "#FFFF00", defaultAction: .skip),
        SponsorCategory(key: "interaction", label: "Interaction reminder", detail: "Reminders to like, subscribe or follow in the middle of content", colorHex: "#CC00FF", defaultAction: .skip),
        SponsorCategory(key: "intro", label: "Intermission / intro", detail: "A pause, static frame or repeating animation without content", colorHex: "#00FFFF", defaultAction: .ask),
        SponsorCategory(key: "outro", label: "Endcards / credits", detail: "Credits or when the YouTube endcards appear", colorHex: "#0202ED", defaultAction: .ask),
        SponsorCategory(key: "preview", label: "Preview / recap", detail: "A recap of previous episodes or a preview of what is coming", colorHex: "#008FD6", defaultAction: .show),
        SponsorCategory(key: "filler", label: "Filler tangent", detail: "Tangential scenes added only for filler or humour", colorHex: "#7300FF", defaultAction: .show),
        SponsorCategory(key: "music_offtopic", label: "Music: non-music section", detail: "Parts of a music video not covered by another category", colorHex: "#FF9900", defaultAction: .skip),
        SponsorCategory(key: "poi_highlight", label: "Highlight", detail: "The part of the video most people are looking for", colorHex: "#FF1684", defaultAction: .ask),
        SponsorCategory(key: "exclusive_access", label: "Exclusive access", detail: "Sponsor-only or members-only access sections", colorHex: "#008A5C", defaultAction: .ask),
    ]

    static var defaultActions: [String: SegmentAction] {
        Dictionary(uniqueKeysWithValues: all.map { ($0.key, $0.defaultAction) })
    }

    static func byKey(_ key: String) -> SponsorCategory? {
        all.first { $0.key == key }
    }
}

struct ProxySettings: Codable, Hashable, Sendable {
    var type: ProxyType
    var host: String
    var port: Int

    static let disabled = ProxySettings(type: .none, host: "", port: 0)
    var isEnabled: Bool { type != .none && !host.trimmingCharacters(in: .whitespaces).isEmpty && port > 0 }
}

// MARK: - Settings model

struct AppSettings: Codable, Equatable, Sendable {
    var schemaVersion: Int = 1

    // Appearance
    var theme: ThemeMode = .system
    var accentHex: String = "#FF0033"
    var roundedThumbnails: Bool = true
    var showShortsTab: Bool = true

    // Content filters
    var hideShorts: Bool = false
    var hideLive: Bool = false
    var hideUpcoming: Bool = false
    var hideWatched: Bool = false
    var hideChannelAvatars: Bool = false
    var hideViewCounts: Bool = false
    var hideComments: Bool = false
    var hideRelated: Bool = false
    var hideDescription: Bool = false
    var hideChapters: Bool = false
    var blockedKeywords: [String] = []
    var notInterested: [String] = []

    // Playback
    var preferredQuality: Int = 0
    var audioOnly: Bool = false
    var defaultSpeed: Double = 1.0
    var rememberSpeedPerChannel: Bool = false
    var speedByChannel: [String: Double] = [:]
    var autoplayNext: Bool = true
    var loop: Bool = false
    var resumePlayback: Bool = true
    var backgroundPlay: Bool = true
    var forceOriginalAudio: Bool = true
    var captionsByDefault: Bool = false
    var doubleTapSeekSec: Int = 10
    var seekbarChapters: Bool = true
    var shortsAutoAdvance: Bool = true

    // SponsorBlock
    var sbEnabled: Bool = true
    var sbActions: [String: SegmentAction] = SponsorCategory.defaultActions
    var sbMinDuration: Double = 0
    var sbServer: String = "https://sponsor.ajay.app"
    var sbUserID: String = ""

    // DeArrow
    var daTitles: Bool = false
    var daThumbnails: Bool = false
    var daServer: String = "https://sponsor.ajay.app"
    var daThumbServer: String = "https://dearrow-thumb.ajay.app"

    // Return YouTube Dislike
    var rydEnabled: Bool = true
    var rydPercentage: Bool = false

    // Downloads
    var dlQuality: Int = 720
    var dlAudioOnly: Bool = false
    var dlWifiOnly: Bool = false

    // History & privacy
    var saveWatchHistory: Bool = true
    var saveSearchHistory: Bool = true

    // Network & locale
    var proxyType: ProxyType = .none
    var proxyHost: String = ""
    var proxyPort: Int = 0
    var contentLanguage: String = "en"
    var contentRegion: String = "US"

    var proxy: ProxySettings {
        ProxySettings(type: proxyType, host: proxyHost.trimmingCharacters(in: .whitespaces), port: proxyPort)
    }

    func sbAction(for key: String) -> SegmentAction {
        if let action = sbActions[key] { return action }
        return SponsorCategory.byKey(key)?.defaultAction ?? .off
    }

    func speed(for channelId: String) -> Double {
        guard rememberSpeedPerChannel, !channelId.isEmpty, let speed = speedByChannel[channelId] else {
            return defaultSpeed
        }
        return speed
    }

    /// YouTube API wants `hl` and `gl`.
    var apiLanguage: String { contentLanguage.isEmpty ? "en" : contentLanguage }
    var apiRegion: String { contentRegion.isEmpty ? "US" : contentRegion }
}

enum QualityOption: Int, CaseIterable, Identifiable, Sendable {
    case auto = 0, p360 = 360, p480 = 480, p720 = 720, p1080 = 1080, p1440 = 1440, p2160 = 2160
    var id: Int { rawValue }
    var label: String { self == .auto ? "Auto" : "\(rawValue)p" }
}

extension Notification.Name {
    static let streamTubeSettingsChanged = Notification.Name("StreamTube.settingsChanged")
    static let streamTubeProxyChanged = Notification.Name("StreamTube.proxyChanged")
}

// MARK: - Storage helpers shared by settings and library

enum AppPaths {
    static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("StreamTube", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var settingsFile: URL { supportDirectory.appendingPathComponent("settings.json") }
    static var libraryFile: URL { supportDirectory.appendingPathComponent("library.json") }

    static func downloadsDirectory(for id: UUID) -> URL {
        let dir = supportDirectory
            .appendingPathComponent("Downloads", isDirectory: true)
            .appendingPathComponent(id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var downloadsRoot: URL {
        let dir = supportDirectory.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var cachesDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("StreamTube", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

enum JSONPersistence {
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        try encoder.encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try decoder.decode(type, from: data)
    }

    /// Writes atomically so a crash mid-write cannot truncate the file.
    static func write<T: Encodable>(_ value: T, to url: URL) throws {
        let data = try encode(value)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic])
    }

    /// Decodes a stored object on top of the defaults, so newly added fields keep their
    /// default value and fields removed in a later version are ignored.
    static func decodeMergingDefaults<T: Codable>(_ type: T.Type, from data: Data, defaults: T) throws -> T {
        let defaultObject = try JSONSerialization.jsonObject(with: encoder.encode(defaults))
        let storedObject = try JSONSerialization.jsonObject(with: data)
        guard let merged = merge(defaultObject, storedObject) else {
            throw CocoaError(.coderInvalidValue)
        }
        return try decoder.decode(type, from: JSONSerialization.data(withJSONObject: merged))
    }

    private static func merge(_ base: Any, _ overlay: Any) -> Any? {
        guard let baseDict = base as? [String: Any], let overlayDict = overlay as? [String: Any] else {
            return overlay
        }
        var result = baseDict
        for (key, value) in overlayDict {
            if let baseValue = baseDict[key], let merged = merge(baseValue, value) {
                result[key] = merged
            } else {
                result[key] = value
            }
        }
        return result
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    @Published var settings: AppSettings {
        didSet {
            guard !isLoading else { return }
            save()
            NotificationCenter.default.post(name: .streamTubeSettingsChanged, object: nil)
            if oldValue.proxy != settings.proxy {
                NotificationCenter.default.post(name: .streamTubeProxyChanged, object: settings.proxy)
            }
        }
    }

    private var isLoading = false

    init() {
        isLoading = true
        defer { isLoading = false }
        if let data = try? Data(contentsOf: AppPaths.settingsFile),
           let decoded = try? JSONPersistence.decodeMergingDefaults(AppSettings.self, from: data, defaults: AppSettings()) {
            settings = decoded
        } else {
            settings = AppSettings()
        }
    }

    func update(_ change: (inout AppSettings) -> Void) {
        var copy = settings
        change(&copy)
        settings = copy
    }

    func reset() {
        settings = AppSettings()
    }

    private func save() {
        do {
            try JSONPersistence.write(settings, to: AppPaths.settingsFile)
        } catch {
            // A failed settings write must not crash playback; the next change retries.
            #if DEBUG
            print("[StreamTube] Could not save settings: \(error)")
            #endif
        }
    }
}
