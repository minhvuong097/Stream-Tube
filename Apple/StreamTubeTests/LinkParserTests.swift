import XCTest
@testable import StreamTube

final class LinkParserTests: XCTestCase {
    func testWatchLinkWithTimestamp() {
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1m30s"),
            .video(id: "dQw4w9WgXcQ", startSeconds: 90)
        )
        XCTAssertEqual(
            LinkParser.parse("https://m.youtube.com/watch?v=dQw4w9WgXcQ&feature=share"),
            .video(id: "dQw4w9WgXcQ", startSeconds: 0)
        )
        XCTAssertEqual(
            LinkParser.parse("https://music.youtube.com/watch?v=dQw4w9WgXcQ&t=42"),
            .video(id: "dQw4w9WgXcQ", startSeconds: 42)
        )
    }

    func testShortAndOtherVideoLinks() {
        XCTAssertEqual(
            LinkParser.parse("https://youtu.be/dQw4w9WgXcQ?si=abc&t=42s"),
            .video(id: "dQw4w9WgXcQ", startSeconds: 42)
        )
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube.com/shorts/dQw4w9WgXcQ?feature=share"),
            .video(id: "dQw4w9WgXcQ", startSeconds: 0)
        )
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube.com/live/dQw4w9WgXcQ?t=2h"),
            .video(id: "dQw4w9WgXcQ", startSeconds: 7200)
        )
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ"),
            .video(id: "dQw4w9WgXcQ", startSeconds: 0)
        )
    }

    func testPlaylistChannelAndHandleLinks() {
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube.com/playlist?list=PL1234567890abcdef"),
            .playlist(id: "PL1234567890abcdef")
        )
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL1234567890abcdef"),
            .video(id: "dQw4w9WgXcQ", startSeconds: 0)
        )
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube.com/channel/UCuAXFkgsw1L7xaCfnd5JJOw/videos"),
            .channel(id: "UCuAXFkgsw1L7xaCfnd5JJOw")
        )
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube.com/@RickAstleyYT/videos"),
            .channelURL("https://www.youtube.com/@RickAstleyYT")
        )
        XCTAssertEqual(
            LinkParser.parse("@RickAstleyYT"),
            .channelURL("https://www.youtube.com/@RickAstleyYT")
        )
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube.com/c/RickAstley"),
            .channelURL("https://www.youtube.com/c/RickAstley")
        )
        XCTAssertEqual(
            LinkParser.parse("https://www.youtube.com/user/RickAstleyVEVO"),
            .channelURL("https://www.youtube.com/user/RickAstleyVEVO")
        )
    }

    func testBareIdentifiers() {
        XCTAssertEqual(LinkParser.parse("dQw4w9WgXcQ"), .video(id: "dQw4w9WgXcQ", startSeconds: 0))
        XCTAssertEqual(LinkParser.parse("UCuAXFkgsw1L7xaCfnd5JJOw"), .channel(id: "UCuAXFkgsw1L7xaCfnd5JJOw"))
        XCTAssertEqual(LinkParser.parse("PL1234567890abcdef"), .playlist(id: "PL1234567890abcdef"))
        XCTAssertEqual(LinkParser.parse("RDdQw4w9WgXcQ"), .playlist(id: "RDdQw4w9WgXcQ"))
    }

    func testDeepLinks() {
        XCTAssertEqual(LinkParser.parse("streamtube://watch?v=dQw4w9WgXcQ"), .video(id: "dQw4w9WgXcQ", startSeconds: 0))
        XCTAssertEqual(
            LinkParser.parse("streamtube://open?url=https%3A%2F%2Fyoutu.be%2FdQw4w9WgXcQ%3Ft%3D7"),
            .video(id: "dQw4w9WgXcQ", startSeconds: 7)
        )
        XCTAssertNil(LinkParser.parse("streamtube://watch?v=bad"))
    }

    func testRejectsNonYouTubeText() {
        XCTAssertNil(LinkParser.parse(""))
        XCTAssertNil(LinkParser.parse("   "))
        XCTAssertNil(LinkParser.parse("hello world"))
        XCTAssertNil(LinkParser.parse("https://example.com/watch?v=dQw4w9WgXcQ"))
        XCTAssertNil(LinkParser.parse("https://www.youtube.com/feed/subscriptions"))
    }

    func testStartSeconds() {
        XCTAssertEqual(LinkParser.startSeconds("1h2m3s"), 3723)
        XCTAssertEqual(LinkParser.startSeconds("2m30s"), 150)
        XCTAssertEqual(LinkParser.startSeconds("90s"), 90)
        XCTAssertEqual(LinkParser.startSeconds("90"), 90)
        XCTAssertEqual(LinkParser.startSeconds("1h"), 3600)
        XCTAssertEqual(LinkParser.startSeconds("-5"), 0)
        XCTAssertEqual(LinkParser.startSeconds("abc"), 0)
        XCTAssertEqual(LinkParser.startSeconds(nil), 0)
    }
}
