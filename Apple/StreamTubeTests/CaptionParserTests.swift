import XCTest
@testable import StreamTube

final class CaptionParserTests: XCTestCase {
    func testParsesWebVTT() {
        let vtt = """
        WEBVTT

        00:00:01.000 --> 00:00:03.500
        Hello <c>world</c> &amp; friends

        00:01:02.250 --> 00:01:04.000 align:start position:0%
        <c.colorE5E5E5>Second</c> line
        continues here

        NOTE this is a comment and must be ignored

        00:00:00.500 --> 00:00:00.400
        Bad timing
        """
        let cues = CaptionParser.parse(vtt)
        XCTAssertEqual(cues.count, 2)

        XCTAssertEqual(cues[0].start, 1.0, accuracy: 0.0001)
        XCTAssertEqual(cues[0].end, 3.5, accuracy: 0.0001)
        XCTAssertEqual(cues[0].text, "Hello world & friends")

        XCTAssertEqual(cues[1].start, 62.25, accuracy: 0.0001)
        XCTAssertEqual(cues[1].end, 64.0, accuracy: 0.0001)
        XCTAssertEqual(cues[1].text, "Second line continues here")
    }

    func testHandlesWindowsLineEndingsAndCueIdentifiers() {
        let vtt = "WEBVTT\r\n\r\ncue-1\r\n00:00:05.000 --> 00:00:06.000\r\nOne\r\n\r\n00:00:07.000 --> 00:00:08.500\r\nTwo\r\n"
        let cues = CaptionParser.parse(vtt)
        XCTAssertEqual(cues.map(\.text), ["One", "Two"])
        XCTAssertEqual(cues.map(\.start), [5.0, 7.0])
    }

    func testSortsCuesByStartTime() {
        let vtt = """
        WEBVTT

        00:00:10.000 --> 00:00:11.000
        Later

        00:00:02.000 --> 00:00:03.000
        Earlier
        """
        XCTAssertEqual(CaptionParser.parse(vtt).map(\.text), ["Earlier", "Later"])
    }

    func testCleanRemovesTagsAndDecodesEntities() {
        XCTAssertEqual(
            CaptionParser.clean("Hello <00:00:01.000><c>world</c> &amp; <v Bob>hi &lt;3 &gt; 2</v>"),
            "Hello world & hi <3 > 2"
        )
        XCTAssertEqual(CaptionParser.clean("a\n   b\n\nc"), "a b c")
        XCTAssertEqual(CaptionParser.clean("Tom &amp; Jerry&#39;s &quot;show&quot;&nbsp;!"), "Tom & Jerry's \"show\" !")
    }

    func testEmptyAndInvalidInput() {
        XCTAssertTrue(CaptionParser.parse("").isEmpty)
        XCTAssertTrue(CaptionParser.parse("WEBVTT\n\n").isEmpty)
        XCTAssertTrue(CaptionParser.parse("no timing here").isEmpty)
    }
}
