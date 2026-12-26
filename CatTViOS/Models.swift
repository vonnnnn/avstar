import Foundation

struct VodSource: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var api: String          // e.g. https://example.com/api.php/provide/vod/
    var latencyMs: Int?
}

struct Episode: Identifiable, Hashable {
    var name: String
    var url: URL
    var id: String { url.absoluteString + name }
}

struct PlayLine: Identifiable, Hashable {
    var name: String
    var episodes: [Episode]
    var id: String { name }
}

struct VodItem: Codable, Identifiable, Hashable {
    var vod_id: Int
    var vod_name: String
    var vod_pic: String?
    var vod_remarks: String?
    var vod_year: String?
    var vod_area: String?
    var vod_lang: String?
    var vod_class: String?
    var vod_actor: String?
    var vod_director: String?
    var vod_content: String?
    var vod_score: String?
    var vod_time: String?
    var vod_play_from: String?
    var vod_play_url: String?
    var type_name: String?
    var id: Int { vod_id }

    var scoreText: String? {
        guard let s = vod_score, let v = Double(s), v > 0 else { return nil }
        return String(format: "%.1f", v)
    }
    var metaLine: String {
        [vod_year, vod_area, type_name ?? vod_class]
            .compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
    /// vod_play_from: 线路1$$$线路2 ; vod_play_url: 集名$url#集名$url$$$集名$url...
    var lines: [PlayLine] {
        guard let raw = vod_play_url, !raw.isEmpty else { return [] }
        let names = (vod_play_from ?? "").components(separatedBy: "$$$")
        return raw.components(separatedBy: "$$$").enumerated().compactMap { idx, chunk in
            let eps: [Episode] = chunk.components(separatedBy: "#").compactMap { part in
                let kv = part.components(separatedBy: "$")
                guard kv.count >= 2, let u = URL(string: kv[1].trimmingCharacters(in: .whitespaces)) else { return nil }
                return Episode(name: kv[0], url: u)
            }
            if eps.isEmpty { return nil }
            let name = idx < names.count && !names[idx].isEmpty ? names[idx] : "线路\(idx + 1)"
            return PlayLine(name: name, episodes: eps)
        }
    }
    var episodes: [Episode] { lines.first?.episodes ?? [] }
}

struct VodCategory: Codable, Identifiable, Hashable {
    var type_id: Int
    var type_name: String
    var id: Int { type_id }
}

struct VodListResponse: Codable {
    var code: Int?
    var list: [VodItem]?
    var `class`: [VodCategory]?
}

struct HistoryEntry: Codable, Identifiable, Hashable {
    var item: VodItem
    var episodeName: String
    var episodeCount: Int
    var date: Date
    var sourceName: String
    var id: Int { item.vod_id }
}
