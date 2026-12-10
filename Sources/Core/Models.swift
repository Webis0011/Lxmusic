import Foundation

struct Song: Codable, Hashable, Identifiable {
    var source: String
    var songmid: String
    var name: String
    var singer: String
    var albumName: String
    var interval: String
    var img: String

    var id: String { source + "_" + songmid }

    static func from(json: [String: Any], fallbackSource: String) -> Song? {
        guard let mid = json["songmid"] as? String, !mid.isEmpty else { return nil }
        return Song(
            source: (json["source"] as? String) ?? fallbackSource,
            songmid: mid,
            name: (json["name"] as? String) ?? "未知歌曲",
            singer: (json["singer"] as? String) ?? "未知歌手",
            albumName: (json["albumName"] as? String) ?? "",
            interval: (json["interval"] as? String) ?? "",
            img: (json["img"] as? String) ?? ""
        )
    }

    var jsonObject: [String: Any] {
        [
            "source": source,
            "songmid": songmid,
            "name": name,
            "singer": singer,
            "albumName": albumName,
            "interval": interval,
            "img": img
        ]
    }
}

struct LyricLine: Identifiable, Hashable {
    let id = UUID()
    var time: Double
    var text: String
}

enum LrcParser {
    static func parse(_ raw: String) -> [LyricLine] {
        guard !raw.isEmpty else { return [] }
        var lines: [LyricLine] = []
        let pattern = try? NSRegularExpression(pattern: "\\[(\\d{1,2}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]", options: [])
        for rawLine in raw.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            let matches = pattern?.matches(in: rawLine, options: [], range: NSRange(location: 0, length: ns.length)) ?? []
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.location + last.range.length).trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }
            let m = ns.substring(with: last.range)
            let digits = m.dropFirst().dropLast()
            let parts = digits.split(whereSeparator: { $0 == ":" || $0 == "." })
            guard parts.count >= 2, let minute = Double(parts[0]), let second = Double(parts[1]) else { continue }
            var ms = 0.0
            if parts.count >= 3, let frac = Double(parts[2]) {
                ms = frac / pow(10, Double(parts[2].count))
            }
            lines.append(LyricLine(time: minute * 60 + second + ms, text: text))
        }
        return lines.sorted { $0.time < $1.time }
    }
}

struct PlatformOption: Identifiable, Hashable {
    var key: String
    var name: String
    var id: String { key }
}

struct SourceProfile: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var script: String
    var addedAt: Date
}

enum LxError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}