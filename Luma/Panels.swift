import Photos
import PhotosUI
import SwiftUI

struct Panel: View {
    @EnvironmentObject var m: Store
    let labels = [
        "start": "寄一封信给未来", "terms": "说明与隐私", "recover": "找回账号与购买", "web": "关联网页订单", "missing": "未找到有效购买",
        "trial": "确认模拟试用", "manage": "管理模拟订阅", "account": "Apple 账号 · 本地演示", "wish": "我的愿望", "more": "故事操作",
        "detail": "再添一个细节", "ideas": "今天的灵感", "rewrite": "改写来信", "newList": "新建播放列表", "addList": "加入播放列表",
        "picker": "挑选故事", "queue": "播放队列", "pickQueue": "挑选下一篇", "transcript": "故事全文", "quote": "分享摘录",
        "share": "分享明信片", "end": "今天的来信已读完", "people": "我的人物", "person": "编辑人物", "child": "想给谁也留一封信？",
        "avatar": "个人头像", "settings": "偏好与数据", "language": "界面语言", "rename": "修改称呼", "review": "最近，有什么变化？",
        "feedback": "这段来信贴近你的愿望吗？", "rating": "你会给轻屿几颗星？", "opinion": "有什么想告诉轻屿？", "offer": "来信还在这里",
        "voices": "选择音色", "record": "录音与校对", "practice": "跟读", "liked": "喜欢的寄语", "leaveJournal": "保存本次编辑？",
        "draft": "已有未完成的草稿", "append": "已有未完成的草稿", "memory": "保存记录", "memoryDetail": "记录详情", "folder": "愿景集合",
        "drafts": "我的草稿", "art": "搜索插画", "leaveBoard": "保留这份愿景？", "shareMemory": "确认分享内容",
    ]
    var content: some View {
        Group {
            switch m.panel {
            case "start", "terms", "recover", "web", "missing", "trial", "manage", "account": EntryPanel()
            case "wish", "more", "detail", "ideas", "rewrite", "newList", "addList", "picker", "queue",
                "pickQueue", "transcript", "quote", "end":
                StoryPanel()
            case "share", "shareMemory": ShareCard()
            case "practice", "liked", "leaveJournal", "draft", "append": NotePanel()
            case "folder", "drafts", "art", "leaveBoard", "memory", "memoryDetail", "avatar": ImagePanel()
            case "record": RecorderView()
            case "voices": VoicePicker()
            default: Preferences()
            }
        }
    }
    var body: some View {
        VStack(spacing: 2) {
            HStack {
                Text(labels[m.panel] ?? "轻屿").font(serif(23))
                Spacer()
                icon("xmark", "关闭") {
                    if m.panel == "record" {
                        m.ask("放弃这次录音？", "未使用的内容不会保存。", "放弃") { m.close() }
                    } else {
                        m.close()
                    }
                }
            }.padding(.horizontal, 20).padding(.top, 15)
            Screen { content.id(m.panel) }
        }.foregroundStyle(ink).tint(ink).buttonStyle(.plain).background(paper.ignoresSafeArea()).toast(m)
            .presentationDragIndicator(.visible).presentationDetents([.large]).interactiveDismissDisabled(
                m.panel == "record")
    }
}
struct StoryPanel: View {
    @EnvironmentObject var m: Store
    @State var text = ""
    @State var bodyText = ""
    @State var query = ""
    @State var art = 0
    @State var remember = false
    @State var chosen: [String] = []
    @ViewBuilder var body: some View {
        Group {
            switch m.panel {
            case "wish": wishForm
            case "more": if let o = m.find(m.selected) { more(o) }
            case "detail":
                if let p = m.idea {
                    Banner(p.art, p.title)
                    field("最想看见的画面 · 选填", $text, 80, 3)
                    primary("写成来信") {
                        if m.failure() {
                            m.tip("创作中断。细节已保留，请重试。")
                            return
                        }
                        let o = m.produce(p, text)
                        if m.commit({ $0.letters.insert(o, at: 0) }) {
                            m.busyPage { m.open(o.id, autostart: false) }
                        }
                    }
                    Button("返回选择") { m.close() }
                }
            case "ideas": ForEach(m.ideas) { p in row(p.title, "sparkles") { m.selectIdea(p) } }
            case "rewrite":
                field("故事标题", $text, 28)
                field("每行一段", $bodyText, 1100, 8)
                Toggle("将第一段也作为下次定制的提示", isOn: $remember)
                primary("保存修改") { rewrite() }
            case "newList", "picker", "addList": lists
            case "pickQueue", "queue": queue
            case "transcript": Transcript(sound: m.audio)
            case "quote":
                Text("这段文字可能包含个人信息，分享前请先检查。").dim()
                field("摘录", $m.quote, 500, 4)
                primary("复制摘录") {
                    UIPasteboard.general.string = m.quote
                    m.close()
                    m.tip("摘录已复制")
                }
            case "end":
                Text("连续收听 \(m.streak) 天。哪一个瞬间，你还想记得？")
                primary("写进日记") { m.write() }
                Button("查看 21 天练习") { m.go(.challenge) }
                Button("回到今日") { m.tab(.home) }
            default: EmptyView()
            }
        }.onAppear {
            switch m.panel {
            case "wish":
                text = m.selected
                art = m.art(text)
            case "rewrite":
                if let o = m.find(m.selected) {
                    text = o.title
                    bodyText = o.lines.joined(separator: "\n")
                }
            case "picker": chosen = m.list?.items ?? []
            default: break
            }
        }
    }
    var wishForm: some View {
        Group {
            field("我想…", $text, 64, 2)
            Flow { ForEach(0..<4, id: \.self) { i in pill(book.stories[i].title, i == art) { art = i } } }
            Text("免费保存愿望。Plus 每次补充 2 篇，今日还可创作 \(m.remaining) / 12。").dim()
            primary(m.plusOn ? "补充两篇来信" : "体验 Plus 定制", "sparkles") { saveWish(true) }
            Button("只保存愿望") { saveWish(false) }
            if !m.selected.isEmpty {
                row("查看关联故事", "book") { m.history(m.selected) }
                row("记录愿望实现", "sun.max") { m.newMemory(m.selected) }
                Button("移除此愿望", role: .destructive) {
                    m.ask("移除愿望？", "已生成的来信仍会保留。", "移除") {
                        m.retire(m.selected)
                        m.close()
                        if m.page == .wishHistory { m.back() }
                    }
                }
            }
        }
    }
    func saveWish(_ make: Bool) {
        let w = text.clean
        if w.isEmpty {
            m.tip("先写下一个愿望。")
            return
        }
        if m.selected != w && m.d.wishes.contains(w) {
            m.tip("已保存相同愿望")
            return
        }
        if make && m.plusOn && !m.quota(2) { return }
        let old = m.d
        let focus = m.focusWish
        if m.selected.isEmpty { m.d.wishes.insert(w, at: 0) } else { m.renameWish(m.selected, w) }
        m.d.artByWish[w] = art
        guard m.flush() else {
            m.d = old
            m.focusWish = focus
            return
        }
        m.close()
        if make { m.two(w) } else { m.tip("愿望已保存") }
    }
    func more(_ o: Letter) -> some View {
        Group {
            Text(o.title).font(.headline)
            row(m.d.likes.contains(o.id) ? "取消收藏" : "收藏故事", "heart") {
                m.d.likes.flip(o.id)
                m.close()
            }.accessibilityIdentifier("menuLike")
            row("加入播放列表", "music.note.list") {
                m.listItem = o.id
                m.panel = "addList"
            }
            if m.audio.item?.id == o.id {
                row("查看播放队列", "list.bullet") { m.panel = "queue" }
            } else {
                row("下一首播放", "forward.end") { m.enqueue(o.id, true) }
                row("添加至队尾", "plus") { m.enqueue(o.id, false) }
            }
            row("分享明信片", "square.and.arrow.up") { m.share(o.id) }
            if o.custom {
                row("改写故事", "pencil") { m.editStory(o.id) }
                Button("删除来信", role: .destructive) {
                    m.ask("删除这封来信？", "同时从收藏、最近和播放列表移除。", "删除") { m.removeStory(o.id) }
                }
            }
        }
    }
    func rewrite() {
        guard let i = m.d.letters.firstIndex(where: { $0.id == m.selected }), !text.clean.isEmpty,
            !bodyText.clean.isEmpty
        else {
            m.tip("请填写标题和内容")
            return
        }
        var o = m.d.letters[i]
        o.title = text.clean
        o.lines = bodyText.components(separatedBy: "\n").filter { !$0.clean.isEmpty }
        o.audio = nil
        o.seconds = 0
        o.spans = nil
        guard
            m.commit({ data in
                data.letters[i] = o
                data.progress[o.id] = nil
                if remember { data.recall = o.lines[0].short(44) }
            })
        else { return }
        if m.audio.item?.id == o.id { m.audio.load(o, full: true, start: 0) }
        m.close()
        m.tip("已保存修改")
    }
    @ViewBuilder var lists: some View {
        if m.panel == "newList" {
            field("给列表起个名字", $text, 20)
            primary("保存列表") {
                if text.clean.isEmpty || m.d.lists.contains(where: { $0.name == text.clean }) {
                    m.tip("请填写尚未使用的名称")
                    return
                }
                let l = Playlist(name: text.clean, items: m.listItem.isEmpty ? [] : [m.listItem])
                m.d.lists.append(l)
                m.close()
                m.tip("列表已创建")
            }
        } else if m.panel == "addList" {
            row("新建播放列表", "plus") { m.panel = "newList" }
            ForEach(m.d.lists.indices, id: \.self) { i in
                let l = m.d.lists[i]
                let has = l.items.contains(m.listItem)
                row(l.name, "music.note.list", has ? "已在列表中" : "\(l.items.count) 篇故事") {
                    if !has { m.d.lists[i].items.append(m.listItem) }
                    m.close()
                }
            }
        } else {
            field("搜索标题或愿望", $query)
            primary("保存选择 · \(chosen.count)") {
                if let i = m.d.lists.firstIndex(where: { $0.id == m.listID }) { m.d.lists[i].items = chosen }
                m.close()
            }
            let set = m.all.filter { query.isEmpty || ($0.title + $0.wish).contains(query) }
            if set.isEmpty { Text("没有找到匹配项。") }
            ForEach(set) { o in
                row(o.title, chosen.contains(o.id) ? "checkmark.circle.fill" : "plus.circle", o.category) {
                    if chosen.contains(o.id) { chosen.removeAll { $0 == o.id } } else { chosen.append(o.id) }
                }
            }
        }
    }
    @ViewBuilder var queue: some View {
        if m.panel == "queue" {
            row("挑选下一篇", "plus") { m.panel = "pickQueue" }
            if m.queue.isEmpty { Text("队列还是空的").dim() }
            ForEach(m.queue.compactMap(m.find)) { o in
                HStack {
                    row(o.title, "play") {
                        m.queue.removeAll { $0 == o.id }
                        m.open(o.id, queued: true)
                    }
                    icon("minus.circle", "移出队列") { m.queue.removeAll { $0 == o.id } }
                }
            }
        } else {
            ForEach(m.all.filter { $0.id != m.audio.item?.id }) { o in
                row(o.title, "plus", m.queue.contains(o.id) ? "已在队列中" : o.category) { m.enqueue(o.id, false) }
            }
        }
    }
}
struct Transcript: View {
    @EnvironmentObject var m: Store
    @ObservedObject var sound: Sound
    var body: some View {
        if let o = sound.item {
            Text("点一句从这里收听。可选择一句摘录，分享前请检查隐私。").dim()
            ForEach(o.lines.indices, id: \.self) { i in
                HStack {
                    Button(o.lines[i]) {
                        sound.seek(o.start(i))
                        if !sound.playing { sound.play() }
                        m.close()
                    }.multilineTextAlignment(.leading).lineSpacing(6).foregroundStyle(
                        o.index(sound.position) == i ? gold : ink)
                    Spacer()
                    icon("square.and.arrow.up", "分享第 \(i+1) 句") {
                        m.quote = o.lines[i]
                        m.panel = "quote"
                    }
                }
            }
        }
    }
}
struct ShareCard: View {
    @EnvironmentObject var m: Store
    var memory: Bool { m.panel == "shareMemory" }
    var n: Int { m.find(m.sharing)?.art ?? m.d.art }
    var title: String { memory ? m.memory.title : book.stories[n].title }
    var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picture(memory ? m.memory.photo : "v\(n)").frame(height: 214)
            Text(title.short(24)).font(serif(21))
            Text(memory ? "Luma   /   " + day(m.memory.date) : book.stories[n].english + "    /    Luma").font(
                serif(15)
            ).foregroundStyle(muted)
        }.padding(13).frame(width: 312).foregroundStyle(ink).background(paper)
    }
    var body: some View {
        card.shadow(radius: 6).frame(maxWidth: .infinity)
        Text(memory ? "只分享照片和标题，不含笔记正文。" : "仅包含插画和通用标题，不会分享原始回答。").dim()
        if !memory {
            Button("复制邀请文字") {
                UIPasteboard.general.string = "我在轻屿收到了来自未来的信。用邀请码 LUMA21，也给自己留一段时间。"
                m.tip("邀请文字已复制")
            }
        }
        if let ui = render() {
            ShareLink(item: Image(uiImage: ui), preview: SharePreview(title, image: Image(uiImage: ui))) {
                Label("分享明信片", systemImage: "square.and.arrow.up")
            }.simultaneousGesture(TapGesture().onEnded { m.event("生成分享卡") })
            primary("保存到相册") {
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                    guard status == .authorized || status == .limited else {
                        Task { @MainActor in m.tip("未获相册权限，可使用系统分享") }
                        return
                    }
                    PHPhotoLibrary.shared().performChanges(
                        { PHAssetChangeRequest.creationRequestForAsset(from: ui) },
                        completionHandler: { ok, _ in
                            Task { @MainActor in
                                if ok { m.event("生成分享卡") }
                                m.tip(ok ? "已保存到相册" : "保存失败")
                            }
                        })
                }
            }
        }
    }
    func render() -> UIImage? {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage
    }
}
