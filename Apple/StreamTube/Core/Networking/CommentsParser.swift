import Foundation

/// Parses comments from the `next` endpoint's continuation responses. Comments
/// now travel as entity mutations (`commentEntityPayload`) plus toolbar and
/// surface entities referenced by keys, so we index those first and join them.
enum CommentsParser {
    static func parse(_ response: [String: Any]) -> CommentsPage {
        var payloads: [String: [String: Any]] = [:]
        var toolbarStates: [String: [String: Any]] = [:]
        var toolbarSurfaces: [String: [String: Any]] = [:]

        let mutations = J.arr(J.at(response, "/frameworkUpdates/entityBatchUpdate/mutations"))
        for mutation in mutations {
            guard let item = mutation as? [String: Any], let key = J.str(item["entityKey"]),
                  let payload = item["payload"] as? [String: Any] else { continue }
            if let value = payload["commentEntityPayload"] as? [String: Any] { payloads[key] = value }
            if let value = payload["engagementToolbarStateEntityPayload"] as? [String: Any] { toolbarStates[key] = value }
            if let value = payload["engagementToolbarSurfaceEntityPayload"] as? [String: Any] { toolbarSurfaces[key] = value }
        }

        var items: [Any] = []
        for key in ["onResponseReceivedEndpoints", "onResponseReceivedActions"] {
            for endpoint in J.arr(response[key]) {
                for kind in ["reloadContinuationItemsCommand", "appendContinuationItemsAction"] {
                    items.append(contentsOf: J.arr(J.at(endpoint, "/\(kind)/continuationItems")))
                }
            }
        }

        var comments: [Comment] = []
        var continuation: String?
        var countText: String?

        for item in items {
            guard let itemDict = item as? [String: Any] else { continue }

            if let header = itemDict["commentsHeaderRenderer"] as? [String: Any] {
                countText = J.optText(header["countText"])
            }

            if let thread = itemDict["commentThreadRenderer"] as? [String: Any] {
                var viewModel = thread["commentViewModel"] as? [String: Any]
                if let nested = viewModel?["commentViewModel"] as? [String: Any] {
                    viewModel = nested
                }
                if viewModel == nil {
                    viewModel = itemDict["commentViewModel"] as? [String: Any]
                }
                guard let model = viewModel else { continue }
                let commentKey = J.str(model["commentKey"]) ?? ""
                guard let payload = payloads[commentKey] else { continue }
                let properties = payload["properties"] as? [String: Any] ?? [:]
                let author = payload["author"] as? [String: Any] ?? [:]
                let toolbar = payload["toolbar"] as? [String: Any] ?? [:]
                let state = toolbarStates[J.str(model["toolbarStateKey"]) ?? ""] ?? [:]
                let surface = toolbarSurfaces[J.str(model["toolbarSurfaceKey"]) ?? ""] ?? [:]

                let heartState = J.str(state["heartState"]) ?? ""
                let liked = J.str(state["likeState"]) == "TOOLBAR_LIKE_STATE_LIKED"
                let likedCount = (J.str(toolbar["likeCountLiked"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let notLikedCount = (J.str(toolbar["likeCountNotliked"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let replyCountText = J.str(toolbar["replyCount"]) ?? ""
                let replyCount = Int(replyCountText) ?? max(0, Parsing.count(replyCountText))

                var repliesToken: String?
                let replyContents = J.arr(J.at(thread, "/replies/commentRepliesRenderer/contents"))
                for content in replyContents {
                    if let token = ItemCollector.continuationToken(J.at(content, "/continuationItemRenderer")) {
                        repliesToken = token
                        break
                    }
                }
                // Reply continuations can also arrive as a bare button on newer layouts.
                if repliesToken == nil {
                    repliesToken = ItemCollector.continuationToken(J.find(J.at(thread, "/replies/commentRepliesRenderer"), "continuationItemRenderer"))
                }

                let pinned = model["pinnedText"] != nil && !(model["pinnedText"] is NSNull)
                let comment = Comment(
                    id: J.str(properties["commentId"]) ?? commentKey,
                    author: J.str(author["displayName"]) ?? "",
                    authorChannelId: J.str(author["channelId"]),
                    authorAvatar: J.str(author["avatarThumbnailUrl"]),
                    text: J.s(properties, "/content/content") ?? "",
                    publishedText: J.str(properties["publishedTime"]) ?? "",
                    likeText: liked ? likedCount : notLikedCount,
                    replyCount: replyCount,
                    isPinned: pinned,
                    isHearted: heartState.contains("HEARTED") && !heartState.contains("UNHEARTED"),
                    isCreator: J.bool(author["isCreator"]) ?? false,
                    isVerified: J.bool(author["isVerified"]) ?? false,
                    repliesContinuation: repliesToken
                )
                comments.append(comment)
                _ = surface // Kept indexed for future like/reply actions.
            }

            if let continuationItem = itemDict["continuationItemRenderer"] {
                if let token = ItemCollector.continuationToken(continuationItem) {
                    continuation = token
                }
            }
        }

        return CommentsPage(comments: comments, continuation: continuation, countText: countText)
    }
}
