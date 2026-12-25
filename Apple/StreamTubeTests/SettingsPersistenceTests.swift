import XCTest
@testable import StreamTube

final class SettingsPersistenceTests: XCTestCase {
    func testAppSettingsRoundTrip() throws {
        var settings = AppSettings()
        settings.theme = .dark
        settings.accentHex = "#00AAFF"
        settings.hideShorts = true
        settings.hideChannelAvatars = true
        settings.blockedKeywords = ["spoiler", "clickbait"]
        settings.notInterested = ["dQw4w9WgXcQ"]
        settings.defaultSpeed = 1.25
        settings.sbActions["sponsor"] = .off
        settings.sbActions["intro"] = .skip
        settings.proxyType = .http
        settings.proxyHost = "127.0.0.1"
        settings.proxyPort = 8080
        settings.contentLanguage = "vi"
        settings.contentRegion = "VN"

        let data = try JSONPersistence.encode(settings)
        let decoded = try JSONPersistence.decode(AppSettings.self, from: data)

        XCTAssertEqual(decoded, settings)
        XCTAssertEqual(decoded.proxy, ProxySettings(type: .http, host: "127.0.0.1", port: 8080))
        XCTAssertTrue(decoded.proxy.isEnabled)
        XCTAssertEqual(decoded.sbAction(for: "sponsor"), .off)
        XCTAssertEqual(decoded.sbAction(for: "intro"), .skip)
        XCTAssertEqual(decoded.sbAction(for: "outro"), .ask)
        XCTAssertEqual(decoded.apiLanguage, "vi")
        XCTAssertEqual(decoded.apiRegion, "VN")
    }

    func testDecodeMergingDefaultsKeepsDefaultsForMissingKeys() throws {
        let stored = #"{"theme":"dark","defaultSpeed":1.5,"sbActions":{"sponsor":"off"},"autoplayNext":false,"unknownFutureKey":"ignored"}"#
        let decoded = try JSONPersistence.decodeMergingDefaults(
            AppSettings.self,
            from: Data(stored.utf8),
            defaults: AppSettings()
        )
        XCTAssertEqual(decoded.theme, .dark)
        XCTAssertEqual(decoded.defaultSpeed, 1.5)
        XCTAssertFalse(decoded.autoplayNext)
        // Nested dictionaries merge key by key instead of replacing the whole map.
        XCTAssertEqual(decoded.sbAction(for: "sponsor"), .off)
        XCTAssertEqual(decoded.sbAction(for: "intro"), .ask)
        // Untouched keys keep their defaults.
        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertEqual(decoded.contentLanguage, "en")
        XCTAssertEqual(decoded.contentRegion, "US")
        XCTAssertEqual(decoded.sbServer, "https://sponsor.ajay.app")
        XCTAssertTrue(decoded.sbEnabled)
    }

    func testDecodeMergingDefaultsForLibraryData() throws {
        let stored = #"{"subscriptions":[{"channelId":"UCuAXFkgsw1L7xaCfnd5JJOw","name":"Rick Astley","subscribedAt":"2024-01-02T03:04:05Z"}],"history":[]}"#
        let decoded = try JSONPersistence.decodeMergingDefaults(
            LibraryData.self,
            from: Data(stored.utf8),
            defaults: LibraryData()
        )
        XCTAssertEqual(decoded.subscriptions.count, 1)
        XCTAssertEqual(decoded.subscriptions.first?.name, "Rick Astley")
        XCTAssertNil(decoded.subscriptions.first?.avatar)
        let expected = ISO8601DateFormatter().date(from: "2024-01-02T03:04:05Z")
        XCTAssertEqual(decoded.subscriptions.first?.subscribedAt, expected)
        XCTAssertTrue(decoded.history.isEmpty)
        XCTAssertTrue(decoded.playlists.isEmpty)
        XCTAssertTrue(decoded.searches.isEmpty)
        XCTAssertTrue(decoded.blockedChannels.isEmpty)
    }

    func testDecodeMergingDefaultsRejectsNonObjectPayload() {
        XCTAssertThrowsError(
            try JSONPersistence.decodeMergingDefaults(AppSettings.self, from: Data("[]".utf8), defaults: AppSettings())
        )
        XCTAssertThrowsError(
            try JSONPersistence.decodeMergingDefaults(AppSettings.self, from: Data("not json".utf8), defaults: AppSettings())
        )
    }

    func testProxyAndLocaleHelpers() {
        var settings = AppSettings()
        settings.proxyHost = "  127.0.0.1  "
        settings.proxyPort = 1080
        settings.proxyType = .socks
        XCTAssertEqual(settings.proxy.host, "127.0.0.1")
        XCTAssertTrue(settings.proxy.isEnabled)

        settings.proxyType = .none
        XCTAssertFalse(settings.proxy.isEnabled)
        XCTAssertFalse(ProxySettings.disabled.isEnabled)

        settings.contentLanguage = ""
        settings.contentRegion = ""
        XCTAssertEqual(settings.apiLanguage, "en")
        XCTAssertEqual(settings.apiRegion, "US")
    }

    func testQualityOptions() {
        XCTAssertEqual(QualityOption.auto.label, "Auto")
        XCTAssertEqual(QualityOption.p720.label, "720p")
        XCTAssertEqual(QualityOption.allCases.map(\.rawValue), [0, 360, 480, 720, 1080, 1440, 2160])
    }

    func testSystemPlaylistsAreStable() {
        let playlists = LocalPlaylist.systemPlaylists()
        XCTAssertEqual(playlists.map(\.id), [LocalPlaylist.watchLaterID, LocalPlaylist.likedID, LocalPlaylist.favoritesID])
        XCTAssertTrue(playlists.allSatisfy(\.isSystem))
        XCTAssertEqual(Set(LocalPlaylist.systemIDs).count, 3)
        XCTAssertTrue(LocalPlaylist.systemPlaylists().allSatisfy { $0.items.isEmpty })
    }

    func testWatchRecordProgressClamps() {
        var record = WatchRecord(
            videoId: "dQw4w9WgXcQ",
            title: "Title",
            channelName: "Channel",
            channelId: "UCuAXFkgsw1L7xaCfnd5JJOw",
            thumbnail: "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
            durationSec: 200,
            watchedAt: Date(timeIntervalSince1970: 1_700_000_000),
            positionSec: 50,
            completed: false,
            isShort: false,
            isLive: false
        )
        XCTAssertEqual(record.progress, 0.25, accuracy: 0.0001)
        XCTAssertEqual(record.videoItem.id, "dQw4w9WgXcQ")
        XCTAssertEqual(record.videoItem.durationSec, 200)
        XCTAssertEqual(record.videoItem.channelName, "Channel")

        record.positionSec = 500
        XCTAssertEqual(record.progress, 1.0, accuracy: 0.0001)
        record.positionSec = -10
        XCTAssertEqual(record.progress, 0, accuracy: 0.0001)
        record.durationSec = 0
        XCTAssertEqual(record.progress, 0)
    }
}
