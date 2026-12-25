import XCTest
@testable import StreamTube

final class HLSPlaylistTests: XCTestCase {
    private let base = URL(string: "https://example.com/hls/master.m3u8")!

    func testMasterPlaylistParsing() {
        let text = """
        #EXTM3U
        #EXT-X-VERSION:7
        #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="English original",LANGUAGE="en",DEFAULT=YES,AUTOSELECT=YES,URI="audio/en.m3u8"
        #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="Vietnamese",LANGUAGE="vi",DEFAULT=NO,AUTOSELECT=YES,URI="audio/vi.m3u8"
        #EXT-X-STREAM-INF:BANDWIDTH=4000000,RESOLUTION=1280x720,FRAME-RATE=30.000,CODECS="avc1.4d401f,mp4a.40.2",AUDIO="aud"
        v720.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=8000000,RESOLUTION=1920x1080,FRAME-RATE=60.000,CODECS="avc1.64002a",AUDIO="aud"
        v1080.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=2000000,RESOLUTION=1280x720,FRAME-RATE=30.000,CODECS="avc1.4d401e",AUDIO="aud"
        v720-low.m3u8
        """

        let master = HLSPlaylistParser.parseMaster(text, baseURL: base)
        XCTAssertEqual(master.audio.count, 2)
        XCTAssertEqual(master.audio.first?.language, "en")
        XCTAssertEqual(master.audio.first?.isOriginal, true)
        XCTAssertEqual(master.audio.first?.uri, "https://example.com/hls/audio/en.m3u8")
        XCTAssertEqual(master.audio.last?.isOriginal, false)
        XCTAssertEqual(master.originalAudioLanguage, "en")

        // One variant per resolution/frame-rate bucket, highest bitrate wins.
        XCTAssertEqual(master.variants.count, 2)
        XCTAssertEqual(master.variants.first?.height, 1080)
        XCTAssertEqual(master.variants.first?.fps, 60)
        XCTAssertEqual(master.variants.first?.url, "https://example.com/hls/v1080.m3u8")
        XCTAssertEqual(master.variants.first?.qualityLabel, "1080p60")
        XCTAssertEqual(master.variants.last?.height, 720)
        XCTAssertEqual(master.variants.last?.bandwidth, 4_000_000)
        XCTAssertEqual(master.variants.last?.url, "https://example.com/hls/v720.m3u8")
    }

    func testMasterPrefersSDRVariantOverHDRAtTheSameBucket() {
        let text = """
        #EXTM3U
        #EXT-X-STREAM-INF:BANDWIDTH=9000000,RESOLUTION=3840x2160,FRAME-RATE=60.000,CODECS="dvh1.08.06"
        hdr.m3u8
        #EXT-X-STREAM-INF:BANDWIDTH=7000000,RESOLUTION=3840x2160,FRAME-RATE=60.000,CODECS="avc1.640033"
        sdr.m3u8
        """
        let master = HLSPlaylistParser.parseMaster(text, baseURL: base)
        XCTAssertEqual(master.variants.count, 1)
        XCTAssertEqual(master.variants.first?.url, "https://example.com/hls/sdr.m3u8")
        XCTAssertEqual(master.variants.first?.isHDR, false)
    }

    func testMediaPlaylistParsing() {
        let mediaBase = URL(string: "https://example.com/hls/v720.m3u8")!
        let text = """
        #EXTM3U
        #EXT-X-VERSION:7
        #EXT-X-TARGETDURATION:6
        #EXT-X-MEDIA-SEQUENCE:10
        #EXT-X-PLAYLIST-TYPE:VOD
        #EXT-X-MAP:URI="init.mp4"
        #EXT-X-KEY:METHOD=AES-128,URI="key.bin",IV=0x00000000000000000000000000000001
        #EXTINF:5.0,
        seg10.m4s
        #EXTINF:4.5,
        seg11.m4s
        #EXT-X-ENDLIST
        """
        let playlist = HLSPlaylistParser.parseMedia(text, baseURL: mediaBase)
        XCTAssertEqual(playlist.targetDuration, 6)
        XCTAssertFalse(playlist.isLive)
        XCTAssertEqual(playlist.totalDuration, 9.5, accuracy: 0.0001)
        XCTAssertEqual(playlist.initializationMap?.absoluteString, "https://example.com/hls/init.mp4")
        XCTAssertEqual(playlist.encryption?.method, "AES-128")
        XCTAssertEqual(playlist.encryption?.keyURL?.absoluteString, "https://example.com/hls/key.bin")
        XCTAssertEqual(playlist.encryption?.iv, "0x00000000000000000000000000000001")
        XCTAssertEqual(playlist.segments.count, 2)
        XCTAssertEqual(playlist.segments.first?.sequence, 10)
        XCTAssertEqual(playlist.segments.first?.duration ?? 0, 5.0, accuracy: 0.0001)
        XCTAssertEqual(playlist.segments.first?.url.absoluteString, "https://example.com/hls/seg10.m4s")
        XCTAssertEqual(playlist.segments.last?.sequence, 11)
        XCTAssertEqual(playlist.segments.last?.duration ?? 0, 4.5, accuracy: 0.0001)
    }

    func testLiveMediaPlaylistHasNoEndList() {
        let text = """
        #EXTM3U
        #EXT-X-TARGETDURATION:4
        #EXTINF:4.0,
        https://cdn.example.com/live/1.ts
        #EXTINF:4.0,
        /live/2.ts
        """
        let playlist = HLSPlaylistParser.parseMedia(text, baseURL: URL(string: "https://cdn.example.com/live/index.m3u8")!)
        XCTAssertTrue(playlist.isLive)
        XCTAssertEqual(playlist.totalDuration, 8.0, accuracy: 0.0001)
        XCTAssertEqual(playlist.segments.count, 2)
        XCTAssertEqual(playlist.segments.first?.url.absoluteString, "https://cdn.example.com/live/1.ts")
        XCTAssertEqual(playlist.segments.last?.url.absoluteString, "https://cdn.example.com/live/2.ts")
    }

    func testAttributeParser() {
        let line = #"#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",NAME="English, original",LANGUAGE="en",DEFAULT=YES"#
        XCTAssertEqual(HLSPlaylistParser.attr(line, "GROUP-ID"), "aud")
        XCTAssertEqual(HLSPlaylistParser.attr(line, "NAME"), "English, original")
        XCTAssertEqual(HLSPlaylistParser.attr(line, "LANGUAGE"), "en")
        XCTAssertEqual(HLSPlaylistParser.attr(line, "DEFAULT"), "YES")
        // "ID=" only appears inside "GROUP-ID=", so it must not match.
        XCTAssertNil(HLSPlaylistParser.attr(line, "ID"))
        XCTAssertNil(HLSPlaylistParser.attr(line, "MISSING"))
    }

    func testAbsoluteURLAndLanguageHelpers() {
        let baseURL = URL(string: "https://example.com/a/b/master.m3u8")!
        XCTAssertEqual(HLSPlaylistParser.absoluteURL("c/seg.m4s", base: baseURL)?.absoluteString, "https://example.com/a/b/c/seg.m4s")
        XCTAssertEqual(HLSPlaylistParser.absoluteURL("/root/seg.m4s", base: baseURL)?.absoluteString, "https://example.com/root/seg.m4s")
        XCTAssertEqual(HLSPlaylistParser.absoluteURL("https://other.example/seg.m4s", base: baseURL)?.absoluteString, "https://other.example/seg.m4s")
        XCTAssertNil(HLSPlaylistParser.absoluteURL("   ", base: baseURL))

        XCTAssertEqual(HLSPlaylistParser.cleanLanguage("en-US-orig"), "en-US")
        XCTAssertEqual(HLSPlaylistParser.cleanLanguage("und"), "")
        XCTAssertEqual(HLSPlaylistParser.cleanLanguage("vi"), "vi")
        XCTAssertTrue(HLSPlaylistParser.isOriginalLabel("English (original)"))
        XCTAssertTrue(HLSPlaylistParser.isOriginalLabel("Âm thanh gốc (Original)"))
        XCTAssertFalse(HLSPlaylistParser.isOriginalLabel("Tiếng Việt"))

        let rendition = AudioRendition(
            groupID: "aud",
            name: "English",
            language: "en",
            uri: nil,
            isDefault: true,
            isAutoSelect: true,
            isOriginal: true,
            channels: "2"
        )
        XCTAssertEqual(rendition.displayName, "English (original)")
    }
}
