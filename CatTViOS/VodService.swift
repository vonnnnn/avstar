import Foundation

enum VodError: Error { case badURL, badResponse }

/// 苹果 CMS JSON 点播源：分类 / 列表 / 搜索 / 详情
struct VodService {
    let source: VodSource

    private func get(_ query: [String: String]) async throws -> VodListResponse {
        guard var c = URLComponents(string: source.api) else { throw VodError.badURL }
        var items = c.queryItems ?? []
        items += query.map { URLQueryItem(name: $0.key, value: $0.value) }
        c.queryItems = items
        guard let url = c.url else { throw VodError.badURL }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw VodError.badResponse }
        return try JSONDecoder().decode(VodListResponse.self, from: data)
    }

    func categories() async throws -> [VodCategory] {
        try await get(["ac": "list"]).class ?? []
    }
    func list(typeId: Int? = nil, page: Int = 1) async throws -> [VodItem] {
        var q = ["ac": "detail", "pg": "\(page)"]
        if let typeId { q["t"] = "\(typeId)" }
        return try await get(q).list ?? []
    }
    func search(_ keyword: String) async throws -> [VodItem] {
        try await get(["ac": "detail", "wd": keyword]).list ?? []
    }
    func detail(id: Int) async throws -> VodItem? {
        try await get(["ac": "detail", "ids": "\(id)"]).list?.first
    }

    /// 导入验活+测速
    static func probe(api: String) async throws -> Int {
        let svc = VodService(source: VodSource(name: "probe", api: api))
        let t0 = Date()
        let cats = try await svc.categories()
        if cats.isEmpty { _ = try await svc.list() }
        return Int(Date().timeIntervalSince(t0) * 1000)
    }
}

@MainActor
final class SourceStore: ObservableObject {
    @Published var sources: [VodSource] = [] { didSet { save() } }
    @Published var current: VodSource? { didSet { saveCurrent() } }
    private let key = "cattv.sources"
    private let curKey = "cattv.currentSource"
    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let s = try? JSONDecoder().decode([VodSource].self, from: d) {
            sources = s
            if let cid = UserDefaults.standard.string(forKey: curKey),
               let m = s.first(where: { $0.id.uuidString == cid }) {
                current = m
            } else {
                current = s.first
            }
        }
    }
    private func save() {
        if let d = try? JSONEncoder().encode(sources) {
            UserDefaults.standard.set(d, forKey: key)
        }
    }
    private func saveCurrent() {
        UserDefaults.standard.set(current?.id.uuidString, forKey: curKey)
    }
    func add(api: String) async throws {
        let trimmed = api.trimmingCharacters(in: .whitespacesAndNewlines)
        let ms = try await VodService.probe(api: trimmed)
        let host = URL(string: trimmed)?.host ?? trimmed
        let s = VodSource(name: host, api: trimmed, latencyMs: ms)
        sources.append(s); current = s
    }
    func remove(_ s: VodSource) {
        sources.removeAll { $0.id == s.id }
        if current?.id == s.id { current = sources.first }
    }
}

@MainActor
final class LibraryStore: ObservableObject {
    @Published var history: [HistoryEntry] = [] { didSet { saveHistory() } }
    @Published var favorites: [VodItem] = [] { didSet { saveFavorites() } }
    init() {
        if let d = UserDefaults.standard.data(forKey: "cattv.history"),
           let v = try? JSONDecoder().decode([HistoryEntry].self, from: d) { history = v }
        if let d = UserDefaults.standard.data(forKey: "cattv.favorites"),
           let v = try? JSONDecoder().decode([VodItem].self, from: d) { favorites = v }
    }
    private func saveHistory() {
        if let d = try? JSONEncoder().encode(history) { UserDefaults.standard.set(d, forKey: "cattv.history") }
    }
    private func saveFavorites() {
        if let d = try? JSONEncoder().encode(favorites) { UserDefaults.standard.set(d, forKey: "cattv.favorites") }
    }
    func record(item: VodItem, episode: Episode, sourceName: String) {
        history.removeAll { $0.item.vod_id == item.vod_id }
        history.insert(HistoryEntry(item: item, episodeName: episode.name,
                                    episodeCount: max(item.episodes.count, 1),
                                    date: Date(), sourceName: sourceName), at: 0)
        if history.count > 100 { history = Array(history.prefix(100)) }
    }
    func isFavorite(_ item: VodItem) -> Bool { favorites.contains { $0.vod_id == item.vod_id } }
    func toggleFavorite(_ item: VodItem) {
        if isFavorite(item) { favorites.removeAll { $0.vod_id == item.vod_id } }
        else { favorites.insert(item, at: 0) }
    }
}
