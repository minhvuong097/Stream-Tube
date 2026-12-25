import XCTest
@testable import StreamTube

final class ParsingTests: XCTestCase {
    func testDuration() {
        XCTAssertEqual(Parsing.duration("1:02:03"), 3723)
        XCTAssertEqual(Parsing.duration("4:05"), 245)
        XCTAssertEqual(Parsing.duration("0:07"), 7)
        XCTAssertEqual(Parsing.duration(" 12:34 "), 754)
        XCTAssertNil(Parsing.duration(""))
        XCTAssertNil(Parsing.duration("abc"))
        XCTAssertNil(Parsing.duration(nil))
    }

    func testCount() {
        XCTAssertEqual(Parsing.count("1.2M views"), 1_200_000)
        XCTAssertEqual(Parsing.count("1.5K"), 1500)
        XCTAssertEqual(Parsing.count("1.2B views"), 1_200_000_000)
        XCTAssertEqual(Parsing.count("12,345 views"), 12345)
        XCTAssertEqual(Parsing.count("1,2 млн просмотров"), 1_200_000)
        XCTAssertEqual(Parsing.count("No views"), 0)
        XCTAssertEqual(Parsing.count("123"), 123)
        XCTAssertEqual(Parsing.count(""), -1)
        XCTAssertEqual(Parsing.count(nil), -1)
    }

    func testRelativeAge() {
        let days = Parsing.relativeAge("3 days ago")
        XCTAssertEqual(days?.count, 3)
        XCTAssertEqual(days?.unit, Calendar.Component.day)

        let hours = Parsing.relativeAge("2 hours ago")
        XCTAssertEqual(hours?.count, 2)
        XCTAssertEqual(hours?.unit, Calendar.Component.hour)

        let years = Parsing.relativeAge("1 year ago")
        XCTAssertEqual(years?.count, 1)
        XCTAssertEqual(years?.unit, Calendar.Component.year)

        let months = Parsing.relativeAge("5 месяцев назад")
        XCTAssertEqual(months?.count, 5)
        XCTAssertEqual(months?.unit, Calendar.Component.month)

        XCTAssertNil(Parsing.relativeAge("1.6B views"))
        XCTAssertNil(Parsing.relativeAge(""))
        XCTAssertNil(Parsing.relativeAge(nil))
    }

    func testFormatting() {
        XCTAssertEqual(Parsing.durationText(3723), "1:02:03")
        XCTAssertEqual(Parsing.durationText(245), "4:05")
        XCTAssertEqual(Parsing.durationText(7), "0:07")
        XCTAssertEqual(Parsing.durationText(-1), "0:00")
        XCTAssertEqual(Parsing.compactCount(1500), "1.5K")
        XCTAssertEqual(Parsing.compactCount(1_000_000), "1M")
        XCTAssertEqual(Parsing.compactCount(2_500_000_000), "2.5B")
        XCTAssertEqual(Parsing.compactCount(-1), "")
    }

    func testJSONHelpers() {
        let json = J.parse(#"{"a": {"b": [{"text": "hello"}, {"text": " world"}]}, "title": {"runs": [{"text": "hello"}, {"text": " world"}]}}"#)
        XCTAssertEqual(J.s(json, "/a/b/0/text"), "hello")
        XCTAssertEqual(J.text(J.at(json, "/title")), "hello world")
        XCTAssertEqual(J.find(json, "text") as? String, "hello")
        XCTAssertEqual(J.findAll(json, "text").count, 4)
        XCTAssertNotNil(J.parseJSONP(#"window.google.ac.h(["ok"])"#) as? [Any])
        XCTAssertTrue(J.isVideoID("dQw4w9WgXcQ"))
        XCTAssertFalse(J.isVideoID("too-short"))
        XCTAssertTrue(J.isChannelID("UCuAXFkgsw1L7xaCfnd5JJOw"))
        XCTAssertFalse(J.isChannelID("UC123"))
        XCTAssertEqual(J.fixURL("//i.ytimg.com/a.jpg"), "https://i.ytimg.com/a.jpg")
        XCTAssertEqual(J.oneLine("line one\nline two"), "line one line two")
    }

    func testThumbnailSelection() {
        let thumbnails: [String: Any] = [
            "thumbnails": [
                ["url": "https://small.jpg", "width": 320, "height": 180],
                ["url": "https://medium.jpg", "width": 640, "height": 360],
                ["url": "https://large.jpg", "width": 1280, "height": 720],
            ],
        ]
        XCTAssertEqual(J.bestThumb(thumbnails), "https://medium.jpg")
        XCTAssertNil(J.bestThumb(["thumbnails": [Any]()]))
        XCTAssertEqual(J.limitAvatar("https://yt3.ggpht.com/abc=s900-c-k-c0x00ffffff-no-rj"), "https://yt3.ggpht.com/abc=s240-c-k-c0x00ffffff-no-rj")
        XCTAssertEqual(J.limitAvatar("https://yt3.ggpht.com/abc=s100"), "https://yt3.ggpht.com/abc=s100")
    }
}
