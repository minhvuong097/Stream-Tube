import XCTest
@testable import StreamTube

final class SearchFiltersTests: XCTestCase {
    func testDefaultFiltersEncodeToNil() {
        let filters = SearchFilters()
        XCTAssertTrue(filters.isDefault)
        XCTAssertEqual(filters.activeCount, 0)
        XCTAssertNil(filters.encode())
    }

    func testSortOnly() {
        var filters = SearchFilters()
        filters.sort = 2
        XCTAssertEqual(filters.activeCount, 1)
        XCTAssertFalse(filters.isDefault)
        // Field 1 (sort), varint 2 -> 08 02 -> "CAI=".
        XCTAssertEqual(filters.encode(), "CAI=")
    }

    func testFeatureFilterIsWrappedInFieldTwo() {
        var filters = SearchFilters()
        filters.date = 1
        XCTAssertEqual(filters.activeCount, 1)
        // field 1 (date) = 1 inside field 2 (filters): 12 02 08 01 -> "EgIIAQ==".
        XCTAssertEqual(filters.encode(), "EgIIAQ==")
        XCTAssertEqual(Data(base64Encoded: filters.encode()!), Data([0x12, 0x02, 0x08, 0x01]))
    }

    func testEncodingIncludesEverySelectedOption() {
        var filters = SearchFilters()
        filters.sort = 3
        filters.date = 1
        filters.type = 1
        filters.duration = 2
        filters.hd = true
        filters.subtitles = true
        filters.creativeCommons = true
        filters.live = true
        filters.fourK = true
        filters.hdr = true

        XCTAssertEqual(filters.activeCount, 10)
        guard let encoded = filters.encode(), let data = Data(base64Encoded: encoded) else {
            return XCTFail("Expected a base64 encoded protobuf payload")
        }
        XCTAssertEqual(Array(data.prefix(2)), [0x08, 0x03])
        // Field 2 (filters) wraps 19 bytes: date, type, duration, hd, subtitles,
        // creative commons, live, 4K and HDR (field 25 needs a two-byte tag).
        XCTAssertEqual(Array(data.dropFirst(2).prefix(6)), [0x12, 19, 0x08, 0x01, 0x10, 0x01])
        XCTAssertTrue(data.containsSubsequence([0x40, 0x01]))
        XCTAssertTrue(data.containsSubsequence([0x70, 0x01]))
        XCTAssertTrue(data.containsSubsequence([0xC8, 0x01, 0x01]))
        XCTAssertFalse(data.containsSubsequence([0xCA, 0x01, 0x01]))
    }

    func testCodableRoundTrip() throws {
        var filters = SearchFilters()
        filters.sort = 2
        filters.date = 3
        filters.fourK = true
        let data = try JSONEncoder().encode(filters)
        let decoded = try JSONDecoder().decode(SearchFilters.self, from: data)
        XCTAssertEqual(decoded, filters)
    }
}

private extension Data {
    func containsSubsequence(_ needle: [UInt8]) -> Bool {
        guard !needle.isEmpty, count >= needle.count else { return false }
        let haystack = Array(self)
        for start in 0...(haystack.count - needle.count) where Array(haystack[start..<(start + needle.count)]) == needle {
            return true
        }
        return false
    }
}
