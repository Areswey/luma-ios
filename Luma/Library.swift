import SwiftUI

extension Store {
    func failure() -> Bool {
        if demo && d.failNext {
            d.failNext = false
            return true
        }
        return false
    }
    func related(_ w: String) -> [Letter] { d.letters.filter { $0.wish == w } }
    func art(_ w: String) -> Int { d.artByWish[w] ?? related(w).first?.art ?? d.art }
    func candidate(_ w: String, _ i: Int) -> Idea {
        Idea(wish: w, title: book.moments[i % 12] + " · " + w.short(10), art: (d.art + i) % 4, tone: i % 4)
    }
    var ideas: [Idea] {
        let n = min(3, d.wishes.count)
        if n == 0 { return [] }
        let base = Int(now.timeIntervalSince1970 / 86400)
        return (0..<((8 + n - 1) / n * n)).map { i in
            candidate(d.wishes[(base + i % n) % d.wishes.count], base + i / n + i % n)
        }
    }
    func produce(_ p: Idea, _ extra: String = "") -> Letter {
        let recent = d.journal.first { $0.personal && now.timeIntervalSince($0.date) < 604800 }
        let detail = extra.nonempty ?? d.recall.nonempty ?? recent?.body.short(44) ?? book.stories[p.art].detail
        let a = [
            "name": d.name, "wish": p.wish, "detail": detail, "who": d.answers["who"] ?? "",
            "why": d.answers["why"] ?? "", "next": d.answers["next"] ?? "",
        ]
        var o = compose(a, p.art)
        o.id = p.id
        o.title = p.title
        o.lines.insert(
            [
                "清晨的光从窗帘缝里跑了进来，今天有一件事让你很期待。", "你把地图折好放进口袋。终于，这条路有了你自己的脚印。", "有人轻轻敲门，递来一封等了很久的信。",
                "桌上的茶还温着，你想起这一路遇见的人。",
            ][p.tone], at: 1)
        return o
    }
    func batch(_ w: String, _ count: Int) {
        let offset = related(w).count
        for i in 0..<count {
            var p = candidate(w, offset + i)
            p.art = art(w)
            let o = produce(p)
            d.letters.append(o)
        }
    }
    func quota(_ n: Int) -> Bool {
        guard remaining >= n else {
            tip("今天剩余 \(remaining) 个额度，本次需要 \(n) 个。明天可继续。")
            return false
        }
        return true
    }
    func titles() {
        let w = topic.clean
        guard !w.isEmpty else {
            tip("写下一件想听的事")
            return
        }
        guard plusOn else {
            pay(.create)
            return
        }
        guard quota(4) else { return }
        if failure() {
            tip("暂未收到标题，可重新尝试。未扣额度。")
            return
        }
        let set = (0..<4).map { candidate(w, $0 + 12 - remaining) }
        let date = today
        if commit({
            $0.titleSets.insert(set, at: 0)
            $0.quota[date, default: 0] += 4
        }) {
            topic = ""
            busyPage { self.back() }
        }
    }
    func selectIdea(_ p: Idea) {
        guard plusOn else {
            topic = p.wish
            pay(.create)
            return
        }
        if find(p.id) != nil {
            open(p.id)
            return
        }
        idea = p
        panel = "detail"
    }
    func wish(_ w: String = "") {
        if w.isEmpty && d.wishes.count >= 8 {
            tip("最多保留 8 个愿望，请先移除或归档一个")
            return
        }
        selected = w
        panel = "wish"
    }
    func renameWish(_ old: String, _ w: String) {
        if old == w { return }
        guard let i = d.wishes.firstIndex(of: old) else { return }
        d.wishes[i] = w
        d.artByWish[old] = nil
        for j in d.letters.indices where d.letters[j].wish == old {
            d.letters[j].wish = w
            d.letters[j].answers["wish"] = w
        }
        for j in d.memories.indices where d.memories[j].wish == old { d.memories[j].wish = w }
        if d.habit?.target == old { d.habit?.target = w }
        if focusWish == old { focusWish = w }
    }
    func retire(_ w: String) {
        d.wishes.removeAll { $0 == w }
        d.artByWish[w] = nil
        if d.habit?.target == w { d.habit?.target = "" }
    }
    func history(_ w: String) {
        focusWish = w
        go(.wishHistory)
    }
    func two(_ w: String) {
        if !plusOn {
            pay(.wish(w))
            return
        }
        guard quota(2) else { return }
        busyPage {
            self.back()
            if self.failure() {
                self.tip("创作中断，愿望已保存，未消耗额度")
                return
            }
            let old = self.d
            let date = self.today
            self.batch(w, 2)
            self.d.quota[date, default: 0] += 2
            if !self.flush() {
                self.d = old
                return
            }
            self.history(w)
            self.tip("已补充两篇来信")
        }
    }
    func create(_ w: String = "") {
        topic = w
        go(.create)
    }
    func more(_ id: String) {
        selected = id
        panel = "more"
    }
    func editStory(_ id: String) {
        guard plusOn else {
            pay(.edit(id))
            return
        }
        audio.pause()
        selected = id
        panel = "rewrite"
    }
    func removeStory(_ id: String) {
        if audio.item?.id == id { pauseAll() }
        d.letters.removeAll { $0.id == id }
        d.likes.removeAll { $0 == id }
        d.history.removeAll { $0 == id }
        queue.removeAll { $0 == id }
        d.progress[id] = nil
        for i in d.lists.indices { d.lists[i].items.removeAll { $0 == id } }
        if d.first == id { d.first = "" }
        close()
        if page == .player { back() }
    }
    func runList(_ random: Bool) {
        guard let l = list, !l.items.isEmpty else { return }
        let arr = l.items.compactMap(find).filter(allowed).map(\.id)
        guard !arr.isEmpty else {
            pay(.playlist(random))
            return
        }
        if arr.count < l.items.count { tip("将播放 \(arr.count) 篇已解锁的故事") }
        activeList = l.id
        queue = random ? arr.shuffled() : arr
        open(queue.removeFirst(), queued: true)
    }
    func showLibrary(_ section: String) {
        tab(.library)
        filter = section
    }
}
struct Heart: View {
    @EnvironmentObject var m: Store
    let id: String
    var body: some View {
        let liked = m.d.likes.contains(id)
        icon(liked ? "heart.fill" : "heart", liked ? "取消收藏" : "收藏故事") { m.d.likes.flip(id) }.foregroundStyle(
            liked ? .red : ink)
    }
}
struct Track: View {
    @EnvironmentObject var m: Store
    let o: Letter
    init(_ o: Letter) { self.o = o }
    var body: some View {
        HStack {
            Button {
                m.open(o.id)
            } label: {
                HStack {
                    Picture(o.art).frame(width: 69, height: 59).clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(o.title).font(serif(17)).lineLimit(2)
                        Text(
                            o.category + " · " + clock(Narrator(m.d.voice).timed(o).length)
                                + (m.allowed(o) ? "" : " · Plus")
                        ).font(.caption).foregroundStyle(muted)
                    }
                    Spacer(minLength: 0)
                }.contentShape(Rectangle())
            }.accessibilityLabel(o.title)
            icon("ellipsis", "更多操作") { m.more(o.id) }
        }
    }
}
struct Covers: View {
    @EnvironmentObject var m: Store
    let items: [Letter]
    var body: some View {
        LazyVGrid(columns: columns, spacing: 20) {
            ForEach(items) { o in
                VStack(alignment: .leading, spacing: 7) {
                    Button {
                        m.open(o.id)
                    } label: {
                        Picture(o.art).aspectRatio(1.37, contentMode: .fit).clipShape(
                            RoundedRectangle(cornerRadius: 15)
                        ).overlay(alignment: .bottomTrailing) {
                            Image(systemName: m.allowed(o) ? "play.fill" : "lock.fill").font(.caption).frame(
                                width: 32, height: 32
                            ).background(.white.opacity(0.9), in: Circle()).padding(9)
                        }
                    }.accessibilityLabel(o.title).accessibilityIdentifier("story-" + o.id).overlay(
                        alignment: .topTrailing
                    ) { Heart(id: o.id).background(.white.opacity(0.6), in: Circle()).scaleEffect(0.85) }
                    Text(o.title).font(serif(17)).lineLimit(2)
                    HStack {
                        Text(o.category + " · " + clock(Narrator(m.d.voice).timed(o).length)).font(.caption)
                        Spacer(minLength: 0)
                        icon("ellipsis", "更多操作") { m.more(o.id) }.frame(height: 23)
                    }.foregroundStyle(muted)
                }
            }
        }
    }
}
struct Today: View {
    @EnvironmentObject var m: Store
    var body: some View {
        Screen {
            HStack {
                heading(
                    greeting + "，" + (m.d.name.nonempty ?? "旅人"),
                    m.today.replacingOccurrences(of: "-", with: ".") + " · 留一点时间，听听自己的声音。")
                Spacer(minLength: 0)
                icon("camera", "编辑个人头像") { m.panel = "avatar" }
                icon("slider.horizontal.3", "偏好设置") { m.panel = "settings" }
            }
            if let q = m.d.quiz { row("继续上次填写", "envelope", "第 \(q.index+1) 问，已保留回答") { m.start() }.tile() }
            hero
            VoiceButton()
            HStack {
                Text("21 天声音练习").font(serif(22))
                Spacer()
                icon("arrow.up.right", "查看练习") { m.go(.challenge) }
            }.padding(.bottom, 2)
            VStack(spacing: 17) {
                HStack {
                    ForEach(-3...3, id: \.self) { i in
                        let done = m.d.done.contains(day(plus(m.now, i)))
                        Text(done ? "✓" : weekday(i)).font(.footnote).frame(maxWidth: .infinity, minHeight: 34)
                            .background(done ? ink : sky.opacity(0.58), in: Circle()).foregroundStyle(
                                done ? .white : ink
                            ).overlay(Circle().stroke(i == 0 ? gold : .clear))
                    }
                }
                HStack {
                    Button("连续收听 \(m.streak) 天  ›") { m.go(.streaks) }
                    Spacer()
                    Text(m.d.done.contains(m.today) ? "今日已完成" : "听完 75% 即可打卡")
                }.font(.footnote)
            }.tile()
            VStack(alignment: .leading, spacing: 12) {
                let latest = m.d.journal.first
                let has = latest.map { day($0.date) == m.today } ?? false
                HStack {
                    Text(m.d.draft != nil ? "继续写日记" : has ? "今日手记" : "此刻，心情如何？").font(serif(21))
                    Spacer()
                    icon("book", "打开日记") { m.go(.journal) }
                }
                Text(m.d.draft?.body.short(40) ?? "给今天留一句话，哪怕很短。").dim()
                Button(m.d.draft != nil ? "继续书写" : has ? "回看今天" : "写一篇日记") {
                    m.write(m.d.draft == nil && has ? latest : nil)
                }.foregroundStyle(gold)
            }.tile(Color(red: 0.96, green: 0.93, blue: 0.88))
            if !m.plusOn, let o = m.d.letters.first {
                row("继续试听你的来信", "envelope", o.title) { m.open(o.id) }.tile()
            }
            HStack {
                Text("此刻，想听什么？").font(serif(21))
                Spacer()
                Button("按需创作") { m.create() }.foregroundStyle(gold)
            }
            Flow { ForEach(["去远方住一段时间", "我完成了一个小目标", "和喜欢的人一起旅行"], id: \.self) { w in pill(w) { m.create(w) } } }
            Text("点选后可以修改 · 今日卡每天 \(m.d.created.formatted(date:.omitted,time:.shortened)) 轮换").dim()
            HStack {
                Text("我的愿望").font(serif(21))
                Spacer()
                Button("管理愿望") { m.go(.wishes) }
            }
            Flow {
                ForEach(m.d.wishes.prefix(3), id: \.self) { w in pill(w.short(15)) { m.wish(w) } }
                pill("＋ 写下新愿望", true) { m.wish() }
            }
            if m.plusOn && !m.ideas.isEmpty {
                HStack {
                    Text("为你挑选").font(serif(21))
                    Spacer()
                    Button("全部 \(m.ideas.count) 个灵感") { m.panel = "ideas" }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(m.ideas) { p in
                            Button {
                                m.selectIdea(p)
                            } label: {
                                Banner(p.art, p.title).frame(width: 230)
                            }
                        }
                    }
                }
            }
            HStack {
                Text("故事馆").font(serif(21))
                Spacer()
                Button("查看全部") { m.showLibrary("全部") }
            }
            Covers(items: Array(book.stories.prefix(4)))
        }
    }
    var greeting: String {
        switch Calendar.current.component(.hour, from: m.now) {
        case 0..<6: return "夜深了"
        case 6..<12: return "早安"
        case 12..<18: return "午安"
        default: return "晚上好"
        }
    }
    func weekday(_ n: Int) -> String {
        Array("日一二三四五六").map(String.init)[Calendar.current.component(.weekday, from: plus(m.now, n)) - 1]
    }
    var featured: Letter? {
        if let last = m.resume.first { return last }
        if m.d.wishes.isEmpty { return nil }
        let pool = m.d.letters.filter { m.allowed($0) && m.d.wishes.contains($0.wish) }
        if pool.isEmpty { return m.plusOn ? nil : book.stories[m.d.art] }
        return pool[max(0, Int(m.now.timeIntervalSince(m.d.created) / 86400)) % pool.count]
    }
    var hero: some View {
        let o = featured
        return Button {
            if let o {
                m.open(o.id)
            } else if m.d.wishes.isEmpty {
                m.wish()
            } else {
                if m.failure() {
                    m.tip("生成中断，可再次点按刷新")
                    return
                }
                m.busyPage {
                    for w in m.d.wishes where m.related(w).isEmpty { m.batch(w, 3) }
                    m.back()
                }
            }
        } label: {
            Picture(o?.art ?? m.d.art).frame(height: 240).overlay(
                LinearGradient(colors: [.clear, .black.opacity(0.68)], startPoint: .center, endPoint: .bottom)
            ).overlay {
                VStack {
                    HStack {
                        Text(m.resume.isEmpty ? "今日来信" : "继续收听").font(.caption).padding(9).background(
                            .white.opacity(0.9), in: Capsule())
                        Spacer()
                        Stamp()
                    }
                    Spacer()
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(o?.title ?? (m.d.wishes.isEmpty ? "写下第一个愿望" : "为愿望准备一封信")).font(serif(24))
                                .lineLimit(2)
                            if let o {
                                Label(
                                    clock(Narrator(m.d.voice).timed(o).length) + " · "
                                        + book.stories[o.art].ambience, systemImage: "headphones"
                                ).font(.footnote)
                            } else {
                                Text(m.d.wishes.isEmpty ? "你希望哪件事发生？" : "点按重新制作").font(.footnote)
                            }
                        }.foregroundStyle(.white)
                        Spacer()
                        Image(systemName: o != nil ? "play.fill" : m.d.wishes.isEmpty ? "plus" : "arrow.clockwise")
                            .frame(width: 54, height: 54).background(.white, in: Circle())
                    }
                }.padding(19)
            }.clipShape(RoundedRectangle(cornerRadius: 25))
        }.accessibilityIdentifier("daily")
    }
}
struct Library: View {
    @EnvironmentObject var m: Store
    var items: [Letter] {
        let a: [Letter]
        switch m.filter {
        case "收藏": a = m.d.likes.compactMap(m.find)
        case "最近": a = m.d.history.compactMap(m.find)
        case "全部": a = m.all
        default: a = m.all.filter { $0.category == m.filter }
        }
        return a.filter {
            m.query.clean.isEmpty
                || ($0.title + $0.wish + $0.category).localizedCaseInsensitiveContains(m.query.clean)
        }
    }
    var body: some View {
        Screen {
            HStack {
                heading("故事馆", "为此刻的心情，选一段声音。")
                Spacer()
                icon("plus", "定制故事") { m.wish() }
            }
            field("搜索故事与关键词", $m.query)
            HStack {
                ForEach(["我的来信", "收藏", "最近", "列表"], id: \.self) { k in
                    Button(k) { m.filter = k }.font(.subheadline).frame(maxWidth: .infinity, minHeight: 36)
                        .overlay(alignment: .bottom) {
                            Capsule().fill(m.filter == k ? ink : .clear).frame(height: 2)
                        }
                }
            }
            Flow {
                ForEach(["全部", "自由", "成长", "相遇", "安睡"], id: \.self) { k in pill(k, m.filter == k) { m.filter = k }
                }
            }
            Button("按需创作与标题记录  ↗") { m.create() }.foregroundStyle(gold)
            if m.filter == "列表" {
                row("新建播放列表", "plus") {
                    m.listItem = ""
                    m.panel = "newList"
                }
                ForEach(m.d.lists.filter { m.query.clean.isEmpty || $0.name.contains(m.query.clean) }) { l in
                    row(l.name, "music.note.list", "\(l.items.count) 篇故事") {
                        m.listID = l.id
                        m.go(.list)
                    }
                }
            } else {
                if ["全部", "最近"].contains(m.filter) && !m.resume.isEmpty && m.query.isEmpty {
                    Text("继续收听").font(serif(21))
                    ForEach(m.resume) { o in
                        let p = m.d.progress[o.id] ?? 0
                        VStack {
                            Track(o)
                            HStack {
                                ProgressView(value: p, total: o.length)
                                Text("剩余 " + clock(ceil(o.length - p))).font(.caption)
                            }
                        }.tile()
                    }
                }
                if items.isEmpty {
                    Text("这里还没有故事").dim()
                    Button("浏览全部") {
                        m.query = ""
                        m.filter = "全部"
                    }
                }
                Covers(items: items)
            }
        }
    }
}
struct LibraryDetail: View {
    @EnvironmentObject var m: Store
    var body: some View {
        Screen {
            switch m.page {
            case .wishes:
                Bar("我的愿望")
                Banner(m.d.art, "我想，未来的我…", "My wishes")
                row("写下新的愿望", "plus") { m.wish() }
                ForEach(m.d.wishes, id: \.self) { w in row(w, "star", "\(m.related(w).count) 篇来信") { m.history(w) }
                }
            case .wishHistory:
                let w = m.focusWish
                Bar("愿望故事").overlay(alignment: .trailing) { icon("pencil", "编辑愿望") { m.wish(w) } }
                Banner(m.art(w), w, "Letters to myself")
                HStack {
                    Text("已有 \(m.related(w).count) 篇")
                    Spacer()
                    pill("补充两篇") { m.two(w) }
                }
                Text("今日创作剩余 \(m.remaining) / 12").dim()
                if m.related(w).isEmpty { Text("等待第一封信").tile() }
                ForEach(m.related(w)) { Track($0) }
            case .create:
                Bar("按需创作")
                Banner(m.d.art, "想象一个片刻", "Your next chapter")
                field("希望故事里发生什么？", $m.topic, 100, 3)
                Text("先选标题，再补充细节。每组 4 个标题，今日剩余 \(m.remaining) / 12。").dim()
                primary("生成四个标题", "sparkles") { m.titles() }
                ForEach(m.d.titleSets.indices, id: \.self) { i in
                    let set = m.d.titleSets[i]
                    VStack(alignment: .leading) {
                        Text(set.first?.wish ?? "").font(.headline)
                        ForEach(set) { p in
                            row(p.title, m.find(p.id) == nil ? "envelope" : "play") { m.selectIdea(p) }
                        }
                    }.tile()
                }
            case .list: if let l = m.list { ListDetail(l: l) }
            default: EmptyView()
            }
        }
    }
}
struct ListDetail: View {
    @EnvironmentObject var m: Store
    let l: Playlist
    var body: some View {
        Bar(l.name).overlay(alignment: .trailing) {
            icon("trash", "删除列表") {
                m.ask("删除列表？", "列表中的故事会保留。", "删除") {
                    m.d.lists.removeAll { $0.id == l.id }
                    m.back()
                }
            }
        }
        Banner(m.find(l.items.first ?? "")?.art ?? 1, l.name, "\(l.items.count) 篇故事")
        if !l.items.isEmpty {
            primary("按顺序播放", "play") { m.runList(false) }
            Flow {
                pill("随机播放") { m.runList(true) }
                pill("加入队尾") {
                    guard m.audio.full else {
                        m.tip("请先播放一篇故事")
                        return
                    }
                    let items = l.items.compactMap(m.find).filter {
                        m.allowed($0) && $0.id != m.audio.item?.id && !m.queue.contains($0.id)
                    }
                    m.queue += items.map(\.id)
                    m.tip("已添加 \(items.count) 篇")
                }
                pill("列表循环", l.loop) {
                    if let i = m.d.lists.firstIndex(where: { $0.id == l.id }) { m.d.lists[i].loop.toggle() }
                }
            }
        }
        row("选择故事", "plus") { m.panel = "picker" }
        ForEach(l.items.compactMap(m.find)) { o in
            HStack {
                Track(o)
                icon("minus.circle", "移出列表") {
                    if let i = m.d.lists.firstIndex(where: { $0.id == l.id }) {
                        m.d.lists[i].items.removeAll { $0 == o.id }
                    }
                }
            }
        }
    }
}
