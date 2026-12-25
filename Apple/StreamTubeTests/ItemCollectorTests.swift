import XCTest
@testable import StreamTube

final class ItemCollectorTests: XCTestCase {
    private func sampleResponse() -> [String: Any] {
        let video: [String: Any] = [
            "videoRenderer": [
                "videoId": "dQw4w9WgXcQ",
                "title": ["runs": [["text": "Never Gonna Give You Up"]]],
                "ownerText": [
                    "runs": [[
                        "text": "Rick Astley",
                        "navigationEndpoint": ["browseEndpoint": ["browseId": "UCuAXFkgsw1L7xaCfnd5JJOw"]],
                    ]],
                ],
                "lengthText": ["simpleText": "3:33"],
                "shortViewCountText": ["simpleText": "1.6B views"],
                "publishedTimeText": ["simpleText": "16 years ago"],
                "thumbnail": [
                    "thumbnails": [
                        ["url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg", "width": 480, "height": 360],
                        ["url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg", "width": 1280, "height": 720],
                    ],
                ],
                "badges": [
                    ["metadataBadgeRenderer": ["style": "BADGE_STYLE_TYPE_VERIFIED", "label": "Verified"]],
                ],
            ],
        ]
        let channel: [String: Any] = [
            "channelRenderer": [
                "channelId": "UCuAXFkgsw1L7xaCfnd5JJOw",
                "title": ["simpleText": "Rick Astley"],
                "subscriberCountText": ["simpleText": "4.2M subscribers"],
                "videoCountText": ["simpleText": "250 videos"],
                "thumbnail": [
                    "thumbnails": [["url": "https://yt3.ggpht.com/avatar.jpg", "width": 176, "height": 176]],
                ],
            ],
        ]
        let ad: [String: Any] = [
            "promotedVideoRenderer": ["videoId": "AAAAAAAAAAA", "title": ["simpleText": "An advertisement"]],
        ]
        let continuation: [String: Any] = [
            "continuationItemRenderer": [
                "continuationEndpoint": [
                    "continuationCommand": ["token": "NEXT_TOKEN"],
                ],
            ],
        ]
        let contents: [Any] = [
            ["richItemRenderer": ["content": video]],
            ["richItemRenderer": ["content": ad]],
            ["richItemRenderer": ["content": channel]],
            ["continuationItemRenderer": continuation["continuationItemRenderer"] as Any],
        ]
        return [
            "contents": [
                "twoColumnBrowseResultsRenderer": [
                    "tabs": [[
                        "tabRenderer": [
                            "content": [
                                "richGridRenderer": ["contents": contents],
                            ],
                        ],
                    ]],
                ],
            ],
        ]
    }

    func testCollectsVideosChannelsAndContinuation() throws {
        let page = ItemCollector.collect(sampleResponse())
        XCTAssertEqual(page.continuation, "NEXT_TOKEN")
        XCTAssertEqual(page.items.count, 2)

        let video = try XCTUnwrap(page.items.first?.video)
        XCTAssertEqual(video.id, "dQw4w9WgXcQ")
        XCTAssertEqual(video.title, "Never Gonna Give You Up")
        XCTAssertEqual(video.channelName, "Rick Astley")
        XCTAssertEqual(video.channelId, "UCuAXFkgsw1L7xaCfnd5JJOw")
        XCTAssertEqual(video.channelAvatar, nil)
        XCTAssertEqual(video.thumbnail, "https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg")
        XCTAssertEqual(video.durationSec, 213)
        XCTAssertEqual(video.viewCount, 1_600_000_000)
        XCTAssertEqual(video.uploadedText, "16 years ago")
        XCTAssertNotNil(video.uploadedAt)
        XCTAssertFalse(video.isLive)
        XCTAssertFalse(video.isUpcoming)
        XCTAssertFalse(video.isShort)
        XCTAssertTrue(video.verified)

        guard case .channel(let channel) = page.items.last else {
            return XCTFail("Expected a channel item")
        }
        XCTAssertEqual(channel.id, "UCuAXFkgsw1L7xaCfnd5JJOw")
        XCTAssertEqual(channel.name, "Rick Astley")
        XCTAssertEqual(channel.subscribers, 4_200_000)
        XCTAssertEqual(channel.videoCount, 250)
        XCTAssertEqual(channel.avatar, "https://yt3.ggpht.com/avatar.jpg")
        XCTAssertNil(channel.handle)
        XCTAssertFalse(channel.verified)
    }

    func testDeduplicatesItemsById() {
        let renderer: [String: Any] = [
            "videoRenderer": [
                "videoId": "dQw4w9WgXcQ",
                "title": ["simpleText": "Duplicate"],
            ],
        ]
        let json: [String: Any] = [
            "first": renderer,
            "nested": [["second": renderer]],
        ]
        let page = ItemCollector.collect(json)
        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.items.first?.id, "v:dQw4w9WgXcQ")
    }

    func testEmptyInputs() {
        XCTAssertTrue(ItemCollector.collect(nil).items.isEmpty)
        XCTAssertTrue(ItemCollector.collect([Any]()).items.isEmpty)
        XCTAssertNil(ItemCollector.collect([String: Any]()).continuation)
    }

    func testPlaylistRenderer() throws {
        let json: [String: Any] = [
            "playlistRenderer": [
                "playlistId": "PL1234567890abcdef",
                "title": ["simpleText": "My playlist"],
                "videoCountText": ["simpleText": "12 videos"],
                "longBylineText": ["simpleText": "Rick Astley"],
                "thumbnail": [
                    "thumbnails": [["url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg", "width": 360, "height": 202]],
                ],
            ],
        ]
        let page = ItemCollector.collect(json)
        guard case .playlist(let playlist) = try XCTUnwrap(page.items.first) else {
            return XCTFail("Expected a playlist item")
        }
        XCTAssertEqual(playlist.id, "PL1234567890abcdef")
        XCTAssertEqual(playlist.name, "My playlist")
        XCTAssertEqual(playlist.uploader, "Rick Astley")
        XCTAssertEqual(playlist.count, 12)
        XCTAssertFalse(playlist.isMix)
        XCTAssertEqual(playlist.thumbnail, "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg")
    }

    func testLockupViewModel() throws {
        let json: [String: Any] = [
            "lockupViewModel": [
                "contentId": "jNQXAC9IVRw",
                "contentType": "LOCKUP_CONTENT_TYPE_VIDEO",
                "contentImage": [
                    "thumbnailViewModel": [
                        "image": [
                            "sources": [["url": "https://i.ytimg.com/vi/jNQXAC9IVRw/hq720.jpg", "width": 720, "height": 404]],
                        ],
                        "overlays": [[
                            "thumbnailOverlayBadgeViewModel": [
                                "thumbnailBadges": [["thumbnailBadgeViewModel": ["text": "0:19"]]],
                            ],
                        ]],
                    ],
                ],
                "metadata": [
                    "lockupMetadataViewModel": [
                        "title": ["content": "Me at the zoo"],
                        "metadata": [
                            "contentMetadataViewModel": [
                                "metadataRows": [[
                                    "metadataParts": [
                                        ["text": ["content": "jawed"]],
                                        ["text": ["content": "247M views"]],
                                        ["text": ["content": "19 years ago"]],
                                    ],
                                ]],
                            ],
                        ],
                    ],
                ],
            ],
        ]
        let page = ItemCollector.collect(json)
        guard case .video(let video) = try XCTUnwrap(page.items.first) else {
            return XCTFail("Expected a video item")
        }
        XCTAssertEqual(video.id, "jNQXAC9IVRw")
        XCTAssertEqual(video.title, "Me at the zoo")
        XCTAssertEqual(video.channelName, "jawed")
        XCTAssertEqual(video.thumbnail, "https://i.ytimg.com/vi/jNQXAC9IVRw/hq720.jpg")
        XCTAssertEqual(video.durationSec, 19)
        XCTAssertEqual(video.viewCount, 247_000_000)
        XCTAssertEqual(video.uploadedText, "19 years ago")
    }
}
