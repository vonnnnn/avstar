import SwiftUI
import AVKit

// CatTV iOS — 照安卓手机端 UI 复刻（cx342662/CatTV 截图）
// 首页沉浸 Hero / 全部分类 / 推荐，详情海报·视频，浅色设置分组，历史/收藏，悬浮胶囊底栏+搜索圆钮

let catOrange = Color(red: 0.996, green: 0.490, blue: 0.216) // #FE7D37
let lightBG = Color(red: 0.925, green: 0.925, blue: 0.945)

// MARK: - 通用组件

struct PosterImage: View {
    let url: String?
    var body: some View {
        AsyncImage(url: URL(string: url ?? "")) { phase in
            if let img = phase.image {
                img.resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [.gray.opacity(0.5), .black.opacity(0.7)],
                                   startPoint: .top, endPoint: .bottom)
                    Image(systemName: "film").foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }
}

struct RatingBadges: View {
    let item: VodItem
    var body: some View {
        if let s = item.scoreText {
            HStack(spacing: 6) {
                Text("豆").font(.caption.bold())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.green).foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                Text(s).font(.headline.bold()).foregroundStyle(.white)
            }
        }
    }
}

struct PosterCard: View {
    let item: VodItem
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                PosterImage(url: item.vod_pic)
                    .frame(width: 118, height: 164)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                if let s = item.scoreText {
                    Text(s).font(.subheadline.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Color.black.opacity(0.55))
                        .clipShape(Capsule())
                        .padding(7)
                }
            }
            Text(item.vod_name).font(.subheadline).foregroundStyle(.white).lineLimit(1)
            Text(item.vod_remarks ?? item.vod_year ?? "")
                .font(.caption).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
        }
        .frame(width: 118, alignment: .leading)
    }
}

// MARK: - 首页

struct HomeView: View {
    @EnvironmentObject var store: SourceStore
    @Binding var tab: Int
    @State private var items: [VodItem] = []
    @State private var cats: [VodCategory] = []
    @State private var heroIndex = 0
    @State private var loading = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    hero
                    categoriesSection
                    recommendSection
                    Spacer(minLength: 110)
                }
            }
            .background(Color.black)
            .ignoresSafeArea(edges: .top)
            .navigationDestination(for: VodItem.self) { DetailView(item: $0) }
            .navigationDestination(for: VodCategory.self) { CategoryListView(category: $0) }
            .task(id: store.current?.id) { await load() }
            .refreshable { await load() }
        }
    }

    @ViewBuilder var hero: some View {
        if items.isEmpty {
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color(red: 0.16, green: 0.22, blue: 0.22), .black],
                               startPoint: .top, endPoint: .bottom)
                VStack(spacing: 12) {
                    Image(systemName: "cat.fill").font(.system(size: 54)).foregroundStyle(catOrange)
                    Text("CatTV").font(.system(size: 44, weight: .heavy)).foregroundStyle(.white)
                    Text(store.current == nil ? "先到「我的」导入点播源" : (loading ? "加载中…" : "暂无内容，下拉刷新"))
                        .foregroundStyle(.white.opacity(0.8))
                    if store.current == nil {
                        Button("去导入") { tab = 4 }
                            .font(.headline).padding(.horizontal, 28).padding(.vertical, 10)
                            .background(.white).foregroundStyle(.black).clipShape(Capsule())
                    }
                }
                .padding(.bottom, 60)
            }
            .frame(height: 560)
        } else {
            ZStack(alignment: .bottom) {
                TabView(selection: $heroIndex) {
                    ForEach(Array(items.prefix(6).enumerated()), id: \.offset) { idx, item in
                        NavigationLink(value: item) { HeroCard(item: item) }
                            .buttonStyle(.plain)
                            .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 600)
                HStack(spacing: 7) {
                    ForEach(0..<min(6, items.count), id: \.self) { i in
                        Capsule()
                            .fill(i == heroIndex ? Color.white : Color.white.opacity(0.35))
                            .frame(width: i == heroIndex ? 26 : 8, height: 8)
                    }
                }
                .padding(.bottom, 18)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: heroIndex)
            }
        }
    }

    var categoriesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("全部分类").font(.title2.bold()).foregroundStyle(.white)
                Spacer()
                Button { tab = 1 } label: {
                    Image(systemName: "chevron.right").font(.headline.bold()).foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 18)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    if cats.isEmpty {
                        ForEach(["热门电影", "热播剧集", "热播综艺"], id: \.self) { name in
                            CategoryCard(name: name, posters: [])
                        }
                    } else {
                        ForEach(cats.prefix(12)) { c in
                            NavigationLink(value: c) {
                                CategoryCard(name: c.type_name,
                                             posters: items.filter { $0.type_name == c.type_name }.prefix(3).map { $0.vod_pic })
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 18)
            }
        }
    }

    var recommendSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("推荐").font(.title2.bold()).foregroundStyle(.white).padding(.horizontal, 18)
            if failed {
                Text("加载失败，下拉重试").foregroundStyle(.white.opacity(0.6)).padding(.horizontal, 18)
            } else if items.isEmpty {
                Text("导入点播源后这里显示推荐").foregroundStyle(.white.opacity(0.6)).padding(.horizontal, 18)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(items) { item in
                            NavigationLink(value: item) { PosterCard(item: item) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                }
            }
        }
    }

    func load() async {
        guard let s = store.current else { items = []; cats = []; return }
        loading = true; failed = false
        let svc = VodService(source: s)
        do {
            async let list = svc.list()
            async let categories = svc.categories()
            items = try await list
            cats = (try? await categories) ?? []
        } catch {
            failed = true
        }
        loading = false
    }
}

struct HeroCard: View {
    let item: VodItem
    var body: some View {
        ZStack(alignment: .bottom) {
            PosterImage(url: item.vod_pic)
                .frame(maxWidth: .infinity)
                .frame(height: 600)
                .clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.55), .black],
                           startPoint: .center, endPoint: .bottom)
            VStack(spacing: 10) {
                Text(item.vod_name)
                    .font(.system(size: 42, weight: .heavy))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                RatingBadges(item: item)
                if let c = item.vod_content, !c.isEmpty {
                    Text(c.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression))
                        .font(.subheadline).foregroundStyle(.white.opacity(0.92))
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 44)
        }
        .frame(height: 600)
    }
}

struct CategoryCard: View {
    let name: String
    let posters: [String?]
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(LinearGradient(colors: [catOrange.opacity(0.75), .black],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { i in
                        PosterImage(url: i < posters.count ? posters[i] : nil)
                            .frame(width: 54, height: 92)
                            .clipped()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                LinearGradient(colors: [.clear, .black.opacity(0.45)],
                               startPoint: .center, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .frame(width: 162, height: 92)
            Text(name).font(.headline).foregroundStyle(.white).lineLimit(1)
        }
        .frame(width: 162)
    }
}

// MARK: - 分类 / 列表 / 搜索

struct CategoryView: View {
    @EnvironmentObject var store: SourceStore
    @State private var cats: [VodCategory] = []
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("分类").font(.largeTitle.bold()).foregroundStyle(.white)
                    if cats.isEmpty {
                        Text(store.current == nil ? "先到「我的」导入点播源" : "暂无分类")
                            .foregroundStyle(.white.opacity(0.6))
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                            ForEach(cats) { c in
                                NavigationLink(value: c) {
                                    ZStack(alignment: .bottomLeading) {
                                        RoundedRectangle(cornerRadius: 20)
                                            .fill(LinearGradient(colors: [catOrange.opacity(0.8), .black],
                                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                                            .frame(height: 96)
                                        Text(c.type_name).font(.title3.bold()).foregroundStyle(.white)
                                            .padding(16)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    Spacer(minLength: 110)
                }
                .padding(18)
            }
            .background(Color.black)
            .navigationDestination(for: VodCategory.self) { CategoryListView(category: $0) }
            .navigationDestination(for: VodItem.self) { DetailView(item: $0) }
            .task(id: store.current?.id) {
                guard let s = store.current else { cats = []; return }
                cats = (try? await VodService(source: s).categories()) ?? []
            }
        }
    }
}

struct CategoryListView: View {
    @EnvironmentObject var store: SourceStore
    let category: VodCategory
    @State private var items: [VodItem] = []
    @State private var page = 1
    @State private var loading = false
    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                ForEach(items) { item in
                    NavigationLink(value: item) { PosterCard(item: item) }.buttonStyle(.plain)
                }
            }
            .padding(18)
            if loading { ProgressView().tint(.white).padding() }
            Spacer(minLength: 40)
        }
        .background(Color.black)
        .navigationTitle(category.type_name)
        .navigationDestination(for: VodItem.self) { DetailView(item: $0) }
        .task { await load(reset: true) }
    }
    func load(reset: Bool) async {
        guard let s = store.current, !loading else { return }
        loading = true
        if reset { page = 1 }
        let got = (try? await VodService(source: s).list(typeId: category.type_id, page: page)) ?? []
        items = reset ? got : items + got
        loading = false
    }
}

struct SearchView: View {
    @EnvironmentObject var store: SourceStore
    @Environment(\.dismiss) var dismiss
    @State private var keyword = ""
    @State private var results: [VodItem] = []
    @State private var searching = false
    @State private var searched = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("搜索影片", text: $keyword)
                            .submitLabel(.search)
                            .onSubmit { Task { await search() } }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(Color.white.opacity(0.12)).clipShape(Capsule())
                    Button("取消") { dismiss() }.foregroundStyle(.white)
                }
                .padding(16)
                if searching {
                    Spacer(); ProgressView().tint(.white); Spacer()
                } else if searched && results.isEmpty {
                    Spacer()
                    Text(store.current == nil ? "先导入点播源" : "没有搜到").foregroundStyle(.white.opacity(0.6))
                    Spacer()
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                            ForEach(results) { item in
                                NavigationLink(value: item) { PosterCard(item: item) }.buttonStyle(.plain)
                            }
                        }
                        .padding(18)
                    }
                }
            }
            .background(Color.black)
            .navigationDestination(for: VodItem.self) { DetailView(item: $0) }
        }
    }
    func search() async {
        guard let s = store.current, !keyword.isEmpty else { searched = true; return }
        searching = true; searched = true
        results = (try? await VodService(source: s).search(keyword)) ?? []
        searching = false
    }
}

// MARK: - 直播（占位，照安卓入口）

struct LiveView: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "tv.fill").font(.system(size: 52)).foregroundStyle(catOrange)
                Text("直播").font(.title.bold()).foregroundStyle(.white)
                Text("直播源导入下一版做").foregroundStyle(.white.opacity(0.6))
            }
        }
    }
}

// MARK: - 历史 / 收藏（照安卓记录页）

struct LibraryView: View {
    @EnvironmentObject var library: LibraryStore
    @State private var segment = 0 // 0 历史 1 收藏
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    HStack(spacing: 12) {
                        segmentButton(title: "历史", icon: "clock.arrow.circlepath", index: 0)
                        segmentButton(title: "收藏", icon: "star", index: 1)
                    }
                    if segment == 0 {
                        if library.history.isEmpty { emptyText("暂无观看历史") }
                        ForEach(library.history) { entry in
                            NavigationLink(value: entry.item) { HistoryCard(entry: entry) }
                                .buttonStyle(.plain)
                        }
                    } else {
                        if library.favorites.isEmpty { emptyText("暂无收藏") }
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                            ForEach(library.favorites) { item in
                                NavigationLink(value: item) { FavoriteCard(item: item) }.buttonStyle(.plain)
                            }
                        }
                    }
                    Spacer(minLength: 110)
                }
                .padding(16)
            }
            .background(lightBG)
            .navigationDestination(for: VodItem.self) { DetailView(item: $0) }
        }
    }
    func segmentButton(title: String, icon: String, index: Int) -> some View {
        Button { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { segment = index } } label: {
            Label(title, systemImage: icon)
                .font(.headline)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(segment == index ? Color(red: 0.28, green: 0.34, blue: 0.52) : Color.white)
                .foregroundStyle(segment == index ? Color.white : Color.black.opacity(0.75))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
    func emptyText(_ t: String) -> some View {
        Text(t).foregroundStyle(.secondary).padding(.top, 60)
    }
}

struct HistoryCard: View {
    let entry: HistoryEntry
    var body: some View {
        HStack(spacing: 14) {
            PosterImage(url: entry.item.vod_pic)
                .frame(width: 76, height: 108)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 8) {
                Text(entry.item.vod_name).font(.headline).foregroundStyle(.black).lineLimit(1)
                Text(entry.episodeName).foregroundStyle(.black.opacity(0.65)).lineLimit(1)
                HStack(spacing: 8) {
                    Capsule().fill(Color(red: 0.28, green: 0.34, blue: 0.52))
                        .frame(width: 8, height: 8)
                    Capsule().fill(Color.black.opacity(0.12)).frame(height: 5)
                    Text("共\(entry.episodeCount)集").font(.caption).foregroundStyle(.secondary)
                }
                Text("\(relative(entry.date)) · \(entry.sourceName)")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "play.fill")
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(Color(red: 0.28, green: 0.34, blue: 0.52))
                .clipShape(Circle())
        }
        .padding(14)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }
    func relative(_ d: Date) -> String {
        let s = Int(Date().timeIntervalSince(d))
        if s < 3600 { return "\(max(s / 60, 1)) 分钟前" }
        if s < 86400 { return "\(s / 3600) 小时前" }
        return "\(s / 86400) 天前"
    }
}

struct FavoriteCard: View {
    let item: VodItem
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PosterImage(url: item.vod_pic)
                .frame(width: 108, height: 152)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            Text(item.vod_name).font(.subheadline).foregroundStyle(.black).lineLimit(1)
        }
        .frame(width: 108, alignment: .leading)
    }
}

// MARK: - 详情（照安卓播放页：海报/视频、海报大图、评分、播放胶囊、选集卡）

struct DetailView: View {
    @EnvironmentObject var store: SourceStore
    @EnvironmentObject var library: LibraryStore
    @State var item: VodItem
    @State private var playing: Episode?
    @State private var mode = 0 // 0 海报 1 视频
    @State private var lineIndex = 0

    var currentLine: PlayLine? {
        item.lines.indices.contains(lineIndex) ? item.lines[lineIndex] : item.lines.first
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                ZStack(alignment: .topTrailing) {
                    PosterImage(url: item.vod_pic)
                        .frame(maxWidth: .infinity).frame(height: 520).clipped()
                    LinearGradient(colors: [.clear, .black],
                                   startPoint: .center, endPoint: .bottom)
                        .frame(height: 520)
                    posterVideoToggle.padding(.top, 54).padding(.trailing, 16)
                }
                VStack(spacing: 12) {
                    Text(item.vod_name)
                        .font(.system(size: 36, weight: .heavy)).foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    if !item.metaLine.isEmpty {
                        Text(item.metaLine).font(.headline).foregroundStyle(.white.opacity(0.9))
                    }
                    RatingBadges(item: item)
                    if let c = item.vod_content, !c.isEmpty {
                        Text(c.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression))
                            .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                            .lineLimit(3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let actor = item.vod_actor, !actor.isEmpty {
                        Text("演员：\(actor)").font(.caption).foregroundStyle(.white.opacity(0.55))
                            .frame(maxWidth: .infinity, alignment: .leading).lineLimit(2)
                    }
                }
                .padding(.horizontal, 20)
                .offset(y: -70)
                .padding(.bottom, -54)

                HStack(spacing: 22) {
                    Button { playFirst() } label: {
                        Label("播放", systemImage: "play.fill")
                            .font(.title3.bold())
                            .frame(maxWidth: .infinity).padding(.vertical, 17)
                            .background(.white).foregroundStyle(.black)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    Image(systemName: "music.note").font(.title2).foregroundStyle(.white)
                    Button { library.toggleFavorite(item) } label: {
                        Image(systemName: library.isFavorite(item) ? "star.fill" : "star")
                            .font(.title2)
                            .foregroundStyle(library.isFavorite(item) ? catOrange : .white)
                    }
                    .buttonStyle(.plain)
                    Image(systemName: "calendar.badge.clock").font(.title2).foregroundStyle(.white)
                }
                .padding(.horizontal, 20)

                if item.lines.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(item.lines.enumerated()), id: \.offset) { idx, line in
                                Button(line.name) { lineIndex = idx }
                                    .font(.subheadline.bold())
                                    .padding(.horizontal, 16).padding(.vertical, 8)
                                    .background(idx == lineIndex ? Color.white : Color.white.opacity(0.14))
                                    .foregroundStyle(idx == lineIndex ? Color.black : Color.white)
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }

                Text("选集").font(.title2.bold()).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)

                if let line = currentLine {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 18) {
                        ForEach(Array(line.episodes.enumerated()), id: \.offset) { idx, ep in
                            Button { play(ep) } label: { EpisodeCard(item: item, episode: ep, first: idx == 0) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                } else {
                    Text("暂无播放地址").foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 50)
            }
        }
        .background(Color.black)
        .ignoresSafeArea(edges: .top)
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(item: $playing) { ep in
            PlayerView(episode: ep)
        }
        .task {
            if item.episodes.isEmpty, let s = store.current,
               let d = try? await VodService(source: s).detail(id: item.vod_id) {
                item = d
            }
        }
    }

    var posterVideoToggle: some View {
        HStack(spacing: 0) {
            toggleButton("海报", index: 0)
            toggleButton("视频", index: 1)
        }
        .padding(4)
        .background(Color.black.opacity(0.45))
        .clipShape(Capsule())
    }
    func toggleButton(_ title: String, index: Int) -> some View {
        Button {
            mode = index
            if index == 1 { playFirst() }
        } label: {
            Text(title).font(.headline)
                .padding(.horizontal, 20).padding(.vertical, 9)
                .background(mode == index ? Color.white : Color.clear)
                .foregroundStyle(mode == index ? Color.black : Color.white)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
    func playFirst() {
        if let ep = currentLine?.episodes.first { play(ep) }
    }
    func play(_ ep: Episode) {
        library.record(item: item, episode: ep, sourceName: store.current?.name ?? "")
        playing = ep
    }
}

struct EpisodeCard: View {
    let item: VodItem
    let episode: Episode
    let first: Bool
    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                PosterImage(url: item.vod_pic)
                    .frame(height: 104).frame(maxWidth: .infinity).clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.65)],
                               startPoint: .center, endPoint: .bottom)
                Text(episode.name).font(.headline).foregroundStyle(.white)
                    .padding(10).lineLimit(1)
                if first {
                    VStack {
                        HStack {
                            Spacer()
                            Image(systemName: "play.fill")
                                .font(.caption).foregroundStyle(.black)
                                .frame(width: 34, height: 34)
                                .background(.white).clipShape(Circle())
                        }
                        Spacer()
                    }
                    .padding(8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(first ? Color.white : Color.clear, lineWidth: 2)
            )
            Text(episode.name).font(.subheadline).foregroundStyle(.white).lineLimit(1)
        }
    }
}

struct PlayerView: View {
    let episode: Episode
    @Environment(\.dismiss) var dismiss
    @State private var player: AVPlayer?
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            if let player {
                VideoPlayer(player: player).ignoresSafeArea()
            }
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.headline.bold()).foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Color.black.opacity(0.45)).clipShape(Circle())
            }
            .padding(.top, 54).padding(.leading, 16)
        }
        .onAppear {
            let p = AVPlayer(url: episode.url)
            player = p
            p.play()
        }
        .onDisappear { player?.pause() }
    }
}

// MARK: - 我的（照安卓设置页：浅色底、白卡分组、彩色圆角图标）

struct MineView: View {
    @EnvironmentObject var store: SourceStore
    @State private var api = ""
    @State private var msg = ""
    @State private var importing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                section(title: "资源与服务") {
                    row(icon: "play.rectangle.fill", color: .blue, title: "点播",
                        detail: store.current?.name ?? "未导入")
                    divider
                    row(icon: "tv.fill", color: .red, title: "直播", detail: "下一版")
                    divider
                    row(icon: "film.fill", color: .teal, title: "TMDB", detail: "未配置")
                }
                importCard
                section(title: "播放与观看") {
                    row(icon: "play.circle.fill", color: .green, title: "播放器", detail: "AVPlayer")
                    divider
                    row(icon: "slider.horizontal.3", color: .orange, title: "播放偏好", detail: "")
                    divider
                    row(icon: "captions.bubble.fill", color: .pink, title: "字幕与音轨", detail: "")
                    divider
                    row(icon: "chart.line.uptrend.xyaxis", color: .blue, title: "频道与换台", detail: "")
                }
                section(title: "个性化") {
                    row(icon: "drop.fill", color: .purple, title: "外观与主题", detail: "")
                    divider
                    row(icon: "square.grid.2x2.fill", color: .pink, title: "首页与展示", detail: "")
                    divider
                    row(icon: "star.fill", color: .orange, title: "分级与徽章", detail: "")
                }
                section(title: "系统与数据") {
                    row(icon: "info.circle.fill", color: .gray, title: "关于 CatTV iOS", detail: "0.1.0")
                }
                Spacer(minLength: 110)
            }
            .padding(18)
        }
        .background(lightBG)
    }

    var importCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("导入点播源").font(.subheadline).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 12) {
                TextField("https://…/api.php/provide/vod/", text: $api)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .padding(14)
                    .background(lightBG)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                Button {
                    Task { await importSource() }
                } label: {
                    Text(importing ? "测速中…" : "导入并测速")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(catOrange).foregroundStyle(.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(importing || api.isEmpty)
                if !msg.isEmpty { Text(msg).font(.caption).foregroundStyle(.secondary) }
                ForEach(store.sources) { s in
                    HStack {
                        Button {
                            store.current = s
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: store.current?.id == s.id ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(store.current?.id == s.id ? catOrange : .secondary)
                                VStack(alignment: .leading) {
                                    Text(s.name).foregroundStyle(.black)
                                    Text(s.api).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Text(s.latencyMs.map { "\($0)ms" } ?? "").font(.caption).foregroundStyle(.secondary)
                        Button(role: .destructive) { store.remove(s) } label: {
                            Image(systemName: "trash").foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(18)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 28))
        }
    }

    func importSource() async {
        importing = true; msg = ""
        do {
            try await store.add(api: api)
            msg = "导入成功，已切换到该源"
            api = ""
        } catch {
            msg = "导入失败：地址不对或源不通"
        }
        importing = false
    }

    func section<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            VStack(spacing: 0) { content() }
                .padding(.vertical, 6)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 28))
        }
    }
    var divider: some View {
        Divider().padding(.leading, 82)
    }
    func row(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title3).foregroundStyle(.white)
                .frame(width: 50, height: 50)
                .background(color)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            Text(title).font(.body).foregroundStyle(.black)
            Spacer()
            if !detail.isEmpty {
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary.opacity(0.6))
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }
}

// MARK: - 根视图：悬浮胶囊底栏 + 搜索圆钮（照安卓）

struct RootView: View {
    @State private var tab = 0
    @State private var showSearch = false
    private let tabs: [(icon: String, title: String)] = [
        ("house", "首页"),
        ("clapperboard", "分类"),
        ("play.rectangle", "直播"),
        ("bookmark", "收藏"),
        ("person.crop.circle", "我的")
    ]
    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case 0: HomeView(tab: $tab)
                case 1: CategoryView()
                case 2: LiveView()
                case 3: LibraryView()
                default: MineView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 12) {
                HStack(spacing: 2) {
                    ForEach(Array(tabs.enumerated()), id: \.offset) { idx, t in
                        Button {
                            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { tab = idx }
                        } label: {
                            VStack(spacing: 2) {
                                Image(systemName: t.icon).font(.title3)
                                if tab == idx {
                                    Text(t.title).font(.caption2.bold())
                                }
                            }
                            .foregroundStyle(tab == idx ? Color(red: 0.25, green: 0.28, blue: 0.45) : Color.black.opacity(0.65))
                            .frame(width: tab == idx ? 72 : 52, height: 56)
                            .background(tab == idx ? Color.black.opacity(0.10) : Color.clear)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(5)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1))
                .shadow(color: .black.opacity(0.18), radius: 16, y: 6)

                Button { showSearch = true } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.title3.bold()).foregroundStyle(.white)
                        .frame(width: 66, height: 66)
                        .background(Color(red: 0.42, green: 0.42, blue: 0.45))
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.2), radius: 14, y: 6)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
        .sheet(isPresented: $showSearch) { SearchView() }
    }
}
