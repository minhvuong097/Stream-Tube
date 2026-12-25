import Foundation
import CryptoKit

// MARK: - SponsorBlock

struct SponsorSegment: Codable, Hashable, Identifiable, Sendable {
    var uuid: String
    var category: String
    var action: String
    var startTime: Double
    var endTime: Double

    var id: String { uuid.isEmpty ? "\(category)-\(startTime)-\(endTime)" : uuid }
    var isSkip: Bool { action == "skip" || action == "full" }
    var duration: Double { max(0, endTime - startTime) }
}

actor SponsorBlockService {
    static let shared = SponsorBlockService()

    private struct CacheEntry {
        var segments: [SponsorSegment]
        var fetchedAt: Date
    }

    private let http: HTTPClient
    private var cache: [String: CacheEntry] = [:]

    init(http: HTTPClient = .shared) {
        self.http = http
    }

    /// First four hex characters of SHA-256(videoID), which SponsorBlock uses to
    /// let clients ask for all segments of a prefix and filter locally.
    static func hashPrefix(_ videoID: String) -> String {
        let digest = SHA256.hash(data: Data(videoID.utf8))
        return digest.prefix(2).map { String(format: "%02x", $0) }.joined()
    }

    func segments(videoID: String, server: String, categories: [String]) async throws -> [SponsorSegment] {
        guard !videoID.isEmpty, !categories.isEmpty else { return [] }
        let base = server.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !base.isEmpty else { return [] }
        let sortedCategories = categories.sorted()
        let cacheKey = videoID + "|" + sortedCategories.joined(separator: ",") + "|" + base
        if let entry = cache[cacheKey], Date().timeIntervalSince(entry.fetchedAt) < 1800 {
            return entry.segments
        }

        let categoryJSON = "[" + sortedCategories.map { "\"\($0)\"" }.joined(separator: ",") + "]"
        var components = URLComponents(string: "\(base)/api/skipSegments/\(Self.hashPrefix(videoID))")
        components?.queryItems = [
            URLQueryItem(name: "categories", value: categoryJSON),
            URLQueryItem(name: "actionTypes", value: "[\"skip\",\"mute\",\"poi\",\"full\"]"),
        ]
        guard let url = components?.url?.absoluteString else { return [] }
        let (data, status, _) = try await http.request(url, headers: ["Accept": "application/json"])
        if status == 404 {
            cache[cacheKey] = CacheEntry(segments: [], fetchedAt: Date())
            return []
        }
        guard (200..<300).contains(status) else {
            throw NetworkError.http(status: status, message: "SponsorBlock answered HTTP \(status)")
        }
        let root = J.parse(data) ?? []
        var segments: [SponsorSegment] = []
        for entry in J.arr(root) {
            guard J.str((entry as? [String: Any])?["videoID"]) == videoID else { continue }
            for raw in J.arr(J.at(entry, "/segments")) {
                guard let rawSegments = J.at(raw, "/segment") as? [Any], rawSegments.count >= 2,
                      let start = J.double(rawSegments[0]), let end = J.double(rawSegments[1]) else { continue }
                let category = J.str(J.at(raw, "/category")) ?? ""
                let action = J.str(J.at(raw, "/actionType")) ?? "skip"
                let uuid = J.str(J.at(raw, "/UUID")) ?? ""
                segments.append(SponsorSegment(
                    uuid: uuid,
                    category: category,
                    action: action,
                    startTime: start,
                    endTime: end
                ))
            }
        }
        segments.sort { $0.startTime < $1.startTime }
        cache[cacheKey] = CacheEntry(segments: segments, fetchedAt: Date())
        return segments
    }

    /// Tells SponsorBlock a skip was used. Failures are deliberately ignored.
    func markViewed(server: String, uuid: String, userID: String = "") async {
        guard !uuid.isEmpty else { return }
        let base = server.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let encoded = uuid.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return }
        var urlString = "\(base)/api/viewedVideoSponsorTime?UUID=\(encoded)"
        let trimmedUser = userID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedUser.isEmpty, let encodedUser = trimmedUser.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            urlString += "&userID=\(encodedUser)"
        }
        guard let url = URL(string: urlString) else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        _ = try? await http.send(request)
    }
}

// MARK: - DeArrow

struct DeArrowBranding: Hashable, Sendable {
    var title: String?
    var thumbnailTime: Double?
}

actor DeArrowService {
    static let shared = DeArrowService()

    private struct CacheEntry {
        var branding: DeArrowBranding?
        var fetchedAt: Date
    }

    private let http: HTTPClient
    private var cache: [String: CacheEntry] = [:]

    init(http: HTTPClient = .shared) {
        self.http = http
    }

    static func hashPrefix(_ videoID: String) -> String {
        let digest = SHA256.hash(data: Data(videoID.utf8))
        return digest.prefix(2).map { String(format: "%02x", $0) }.joined()
    }

    static func thumbnailURL(videoID: String, time: Double, server: String) -> String {
        let base = server.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "\(base)/api/v1/getThumbnail?videoID=\(videoID)&time=\(time)"
    }

    /// Returns nil when DeArrow has no community title or thumbnail for this video.
    func branding(videoID: String, server: String) async -> DeArrowBranding? {
        let base = server.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !videoID.isEmpty, !base.isEmpty else { return nil }
        let key = base + "|" + videoID
        if let entry = cache[key], Date().timeIntervalSince(entry.fetchedAt) < 1800 {
            return entry.branding
        }
        var branding: DeArrowBranding?
        if let url = URL(string: "\(base)/api/branding/\(Self.hashPrefix(videoID))"),
           let data = try? await http.getData(url.absoluteString),
           let object = J.parse(data) as? [String: Any] {
            let entry = J.dict(object[videoID])
                ?? object.values.compactMap { J.dict($0) }.first(where: { $0["titles"] != nil })
            if let entry = entry {
                branding = Self.parseBranding(entry)
            }
        }
        cache[key] = CacheEntry(branding: branding, fetchedAt: Date())
        return branding
    }

    static func parseBranding(_ entry: [String: Any]) -> DeArrowBranding {
        let titles = J.arr(entry["titles"]).compactMap { J.dict($0) }
        let acceptedTitle = titles.first { item in
            let original = J.bool(item["original"]) ?? false
            let locked = J.bool(item["locked"]) ?? false
            let votes = J.int(item["votes"]) ?? 0
            return !original && (locked || votes >= 0)
        }
        let title = (J.str(acceptedTitle?["title"]) ?? "")
            .replacingOccurrences(of: ">", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var ranked = J.arr(entry["thumbnails"]).compactMap { J.dict($0) }.filter { item in
            (J.int(item["votes"]) ?? 0) >= 0 || (J.bool(item["locked"]) ?? false)
        }
        ranked.sort { lhs, rhs in
            let lLocked = J.bool(lhs["locked"]) ?? false
            let rLocked = J.bool(rhs["locked"]) ?? false
            if lLocked != rLocked { return lLocked }
            return (J.int(lhs["votes"]) ?? 0) > (J.int(rhs["votes"]) ?? 0)
        }
        var thumbnailTime: Double?
        let bestIsOriginal = ranked.first.flatMap { J.bool($0["original"]) } ?? false
        if !bestIsOriginal {
            thumbnailTime = ranked
                .filter { !(J.bool($0["original"]) ?? false) }
                .compactMap { J.double($0["timestamp"]) }
                .first { $0.isFinite && $0 >= 1.0 }
            if thumbnailTime == nil,
               let random = J.double(entry["randomTime"]),
               let duration = J.double(entry["videoDuration"]) {
                let time = random * duration
                if time.isFinite && time >= 1.0 { thumbnailTime = time }
            }
        }
        return DeArrowBranding(title: title.isEmpty ? nil : title, thumbnailTime: thumbnailTime)
    }
}

// MARK: - Return YouTube Dislike

struct RYDVotes: Codable, Hashable, Sendable {
    var likes: Int
    var dislikes: Int
    var viewCount: Int
    var rating: Double

    var total: Int { likes + dislikes }
    var likeRatio: Double {
        if total > 0 { return Double(likes) / Double(total) }
        return rating > 0 ? rating / 5.0 : 0
    }
}

actor RYDService {
    static let shared = RYDService()

    private struct CacheEntry {
        var votes: RYDVotes
        var fetchedAt: Date
    }

    private let http: HTTPClient
    private var cache: [String: CacheEntry] = [:]

    init(http: HTTPClient = .shared) {
        self.http = http
    }

    func votes(videoID: String) async -> RYDVotes? {
        guard !videoID.isEmpty else { return nil }
        if let entry = cache[videoID], Date().timeIntervalSince(entry.fetchedAt) < 900 {
            return entry.votes
        }
        let url = "\(APIEnvironment.rydBase)/votes?videoId=\(videoID)"
        guard let response = try? await http.getJSON(url), let object = response as? [String: Any] else {
            return nil
        }
        let likes = J.int(object["likes"]) ?? 0
        let dislikes = J.int(object["dislikes"]) ?? 0
        let views = J.int(object["viewCount"]) ?? 0
        let rating = J.double(object["rating"]) ?? 0
        // A video RYD has never seen returns all zeroes: no data, not zero likes.
        guard likes > 0 || dislikes > 0 || views > 0 else { return nil }
        let votes = RYDVotes(likes: likes, dislikes: dislikes, viewCount: views, rating: rating)
        cache[videoID] = CacheEntry(votes: votes, fetchedAt: Date())
        return votes
    }
}
