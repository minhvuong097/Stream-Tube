import Foundation

/// YouTube's search filters, encoded as the protobuf `params` field youtube.com sends.
struct SearchFilters: Codable, Hashable, Sendable {
    /// 0 relevance, 1 rating, 2 upload date, 3 view count
    var sort: Int = 0
    /// 0 any, 1 last hour, 2 today, 3 this week, 4 this month, 5 this year
    var date: Int = 0
    /// 0 any, 1 video, 2 channel, 3 playlist, 4 movie
    var type: Int = 0
    /// 0 any, 1 under 4 minutes, 2 over 20 minutes, 3 4–20 minutes
    var duration: Int = 0
    var live: Bool = false
    var fourK: Bool = false
    var hd: Bool = false
    var subtitles: Bool = false
    var creativeCommons: Bool = false
    var hdr: Bool = false

    var isDefault: Bool { self == SearchFilters() }

    var activeCount: Int {
        [sort != 0, date != 0, type != 0, duration != 0, live, fourK, hd, subtitles, creativeCommons, hdr]
            .filter { $0 }.count
    }

    func encode() -> String? {
        guard !isDefault else { return nil }
        var filters = Data()
        if date > 0 { Self.field(1, date, into: &filters) }
        if type > 0 { Self.field(2, type, into: &filters) }
        if duration > 0 { Self.field(3, duration, into: &filters) }
        if hd { Self.field(4, 1, into: &filters) }
        if subtitles { Self.field(5, 1, into: &filters) }
        if creativeCommons { Self.field(6, 1, into: &filters) }
        if live { Self.field(8, 1, into: &filters) }
        if fourK { Self.field(14, 1, into: &filters) }
        if hdr { Self.field(25, 1, into: &filters) }

        var output = Data()
        if sort > 0 { Self.field(1, sort, into: &output) }
        if !filters.isEmpty {
            Self.varint((2 << 3) | 2, into: &output)
            Self.varint(filters.count, into: &output)
            output.append(filters)
        }
        return output.base64EncodedString()
    }

    private static func varint(_ value: Int, into data: inout Data) {
        var v = value
        while true {
            let byte = UInt8(v & 0x7F)
            v >>= 7
            if v == 0 {
                data.append(byte)
                return
            }
            data.append(byte | 0x80)
        }
    }

    private static func field(_ number: Int, _ value: Int, into data: inout Data) {
        varint((number << 3) | 0, into: &data)
        varint(value, into: &data)
    }
}
