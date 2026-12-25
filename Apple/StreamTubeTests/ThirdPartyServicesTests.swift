import XCTest
@testable import StreamTube

final class ThirdPartyServicesTests: XCTestCase {
    func testSponsorBlockHashPrefix() {
        // SHA-256("dQw4w9WgXcQ") starts with 5f6b...
        XCTAssertEqual(SponsorBlockService.hashPrefix("dQw4w9WgXcQ"), "5f6b")
        // SHA-256("jNQXAC9IVRw") starts with 6745...
        XCTAssertEqual(SponsorBlockService.hashPrefix("jNQXAC9IVRw"), "6745")
        XCTAssertEqual(DeArrowService.hashPrefix("dQw4w9WgXcQ"), "5f6b")
        XCTAssertEqual(SponsorBlockService.hashPrefix("").count, 4)
    }

    func testDeArrowThumbnailURL() {
        XCTAssertEqual(
            DeArrowService.thumbnailURL(videoID: "dQw4w9WgXcQ", time: 12.5, server: "https://sponsor.ajay.app/"),
            "https://sponsor.ajay.app/api/v1/getThumbnail?videoID=dQw4w9WgXcQ&time=12.5"
        )
        XCTAssertEqual(
            DeArrowService.thumbnailURL(videoID: "abc", time: 0, server: "  https://dearrow.ajay.app  "),
            "https://dearrow.ajay.app/api/v1/getThumbnail?videoID=abc&time=0.0"
        )
    }

    func testSponsorCategoryDefaults() {
        XCTAssertEqual(SponsorCategory.byKey("sponsor")?.defaultAction, SegmentAction.skip)
        XCTAssertEqual(SponsorCategory.byKey("intro")?.defaultAction, SegmentAction.ask)
        XCTAssertEqual(SponsorCategory.byKey("preview")?.defaultAction, SegmentAction.show)
        XCTAssertNil(SponsorCategory.byKey("does-not-exist"))
        XCTAssertEqual(SponsorCategory.defaultActions.keys.count, SponsorCategory.all.count)
        let segment = SponsorSegment(uuid: "u", category: "sponsor", action: "skip", startTime: 1, endTime: 2)
        XCTAssertEqual(segment.duration, 1)
        XCTAssertTrue(segment.isSkip)
        XCTAssertEqual(segment.id, "u")
    }
}
