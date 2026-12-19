import AVFoundation
import SwiftUI

extension Store {
    func freeMode() {
        pauseAll()
        d.plan = nil
        tab(.profile)
        tip("已切换到免费版")
    }
    func checkReturn() {
        if d.noteDay != today {
            let date = today
            d.noteIndex = 0
            d.noteDay = date
        }
        if let q = d.quiz, d.quizNotices && page != .questions {
            let elapsed = now.timeIntervalSince(q.started) / 60
            let n = [15.0, 90, 360, 1440].filter { $0 <= elapsed }.count
            if n > q.reminded {
                d.quiz?.reminded = n
                event("问卷回访提醒")
                tip(["", "你的答案已保留，可以继续填写", "从上次离开的地方继续吧", "回来听一封自己的信", "新的篇章还在等你"][n])
            }
        }
        if !plusOn {
            if let o = audio.item, audio.full && !allowed(o) {
                pauseAll()
                if page == .player { tab(.home) }
            }
            queue = queue.filter { find($0).map(allowed) ?? false }
        }
    }
    func onHome() {
        homeTask?.cancel()
        let date = now
        if d.nextReview == nil { d.nextReview = plus(date, 6) }
        if d.nextLink == nil { d.nextLink = plus(date, 7) }
        homeTask = Task {
            do { try await Task.sleep(for: .milliseconds(1350)) } catch { return }
            guard page == .home, panel.isEmpty, !audio.playing, prompt == nil else { return }
            let n = max(d.done.count, d.journal.count)
            let t = now
            if !d.rated && d.opens >= 2 {
                let k =
                    n >= 5
                    ? "rating"
                    : n >= 2 ? "feedback" : d.opens >= 3 && n > 0 && d.history.count >= 3 ? "opinion" : ""
                if !k.isEmpty {
                    d.rated = true
                    panel = k
                    return
                }
            }
            if !d.linked, t >= (d.nextLink ?? .distantFuture) {
                d.nextLink = plus(t, 7)
                panel = "account"
                return
            }
            if t >= (d.nextReview ?? .distantFuture) {
                d.nextReview = plus(t, 6)
                panel = "review"
                return
            }
            if d.offerNotice && !plusOn, let start = d.declined, t.timeIntervalSince(start) >= 86400 {
                d.declined = nil
                d.offerNotice = false
                event("方案回访提醒")
                panel = "offer"
                return
            }
            if let h = d.habit, !h.time.isEmpty, !expired, !h.days.contains(today), d.notified != today,
                timeString(t) >= h.time
            {
                let date = today
                d.notified = date
                tip("练习时间到了，今天的来信在等你。")
            }
        }
    }
    func later(_ n: Int) {
        guard demo else { return }
        d.offset += n
        d.opens += 1
        checkReturn()
        tip("示例时间已更新")
    }
    func updatePerson(_ old: String, _ name: String) {
        guard !old.isEmpty else { return }
        for k in ["who", "specific"] {
            if d.answers[k] == old { d.answers[k] = name }
            if d.quiz?.answers[k] == old { d.quiz?.answers[k] = name }
            if q.answers[k] == old { q.answers[k] = name }
        }
    }
    func record(_ type: String) {
        audio.pause()
        micTarget = type
        panel = "record"
    }
    func addPerson(_ id: String = "") {
        personID = id
        panel = "person"
    }
    func choosePerson(_ name: String) {
        if page == .questions && ["who", "specific"].contains(q.current.key) {
            q.value = name
            holdQuiz()
            close()
            if q.current.key == "specific" { next() }
        } else {
            panel = "people"
        }
    }
}
struct Profile: View {
    @EnvironmentObject var m: Store
    var body: some View {
        Screen {
            switch m.page {
            case .profile: main
            case .records: records
            case .voiceRoom: VoiceRoom()
            case .archive: archive
            default: report
            }
        }
    }
    @ViewBuilder var main: some View {
        HStack {
            Button {
                m.panel = "avatar"
            } label: {
                Group {
                    if m.d.avatar.isEmpty {
                        Text(String((m.d.name.nonempty ?? "屿").prefix(1))).font(serif(26))
                    } else {
                        Picture(m.d.avatar)
                    }
                }.frame(width: 68, height: 68).background(sky, in: Circle()).clipShape(Circle())
            }.accessibilityLabel("个人头像")
            Text(m.d.name.nonempty ?? "旅人").largeTitle()
            Spacer()
            icon("pencil", "修改称呼") { m.panel = "rename" }
        }
        HStack {
            stat("连续天数", m.streak)
            stat("定制来信", m.d.letters.count)
            stat("日记", m.d.journal.count)
        }.tile()
        VStack {
            row(
                "会员管理", "sparkles",
                m.plusOn
                    ? (m.d.plan?.cancelled == true
                        ? "已关闭续订" : "Plus · " + (m.demo && m.d.plan?.source == "示例" ? "示例会员" : "模拟试用中"))
                    : (m.d.plan == nil ? "免费版 · 体验 Luma Plus" : "方案已到期")
            ) { m.pay(.membership) }
            row("21 天练习", "flag", "累计完成 \(m.d.habit?.days.count ?? 0) 天") { m.go(.challenge) }
        }.tile()
        VStack {
            row("感恩与愿望实现", "photo") {
                m.achieved = false
                m.go(.archive)
            }
            row("收听足迹", "calendar") { m.go(.streaks) }
            row("我的日记", "book") { m.go(.journal) }
            row("我的愿望", "sun.max") { m.go(.wishes) }
            row("收藏的故事", "heart") { m.showLibrary("收藏") }
            row("播放列表", "music.note.list") { m.showLibrary("列表") }
            row("最近收听", "clock") { m.showLibrary("最近") }
        }.tile()
        VStack {
            row("个人资料与人物", "person") { m.go(.records) }
            row("声音与姓名读音", "waveform", Narrator(m.d.voice).name) {
                m.audio.pause()
                m.go(.voiceRoom)
            }
            row("本机体验记录", "chart.bar", m.demo ? "切换日期、模拟失败、查看操作次数" : "体验路径与回访提醒") { m.go(.report) }
        }.tile()
        VStack {
            row(m.demo ? "退出示例" : "进入示例", "headphones", m.demo ? "返回你的原始资料" : "临时体验完整会员功能") {
                if m.demo { m.exitDemo() } else { m.enterDemo() }
            }
            row("邀请朋友", "gift") { m.share(String(m.d.art)) }
            row("每周回顾", "envelope") { m.panel = "review" }
            row("偏好与数据", "gearshape") { m.panel = "settings" }
            row("重新体验欢迎页", "arrow.clockwise") {
                m.pauseAll()
                m.tab(.welcome)
                m.event("打开欢迎页")
            }
        }.tile()
    }
    func stat(_ name: String, _ count: Int) -> some View {
        VStack(spacing: 5) {
            Text(String(count)).font(serif(25))
            Text(name).dim()
        }.frame(maxWidth: .infinity)
    }
    @ViewBuilder var records: some View {
        Bar("个人资料")
        VStack {
            row("个人头像", "photo") { m.panel = "avatar" }
            row("称呼", "person", m.d.name) { m.panel = "rename" }
            row("重要人物", "person.2", "\(m.d.people.count) 人") { m.panel = "people" }
            row("纠正故事偏好", "envelope", m.d.recall) { m.panel = "review" }
            row("Apple 示例身份", "lock", m.d.linked ? "已关联" : "未关联") { m.panel = "account" }
            row("恢复购买与关联网页订单", "gift") { m.panel = "recover" }
        }.tile()
        VStack {
            row("界面语言", "globe", m.d.language) { m.panel = "language" }
            row("愿望与故事", "sun.max") { m.go(.wishes) }
            row("评价体验", "star") { m.panel = "feedback" }
        }.tile()
        Text("轻屿提供简体中文。听写语言由设备单独控制。").dim()
    }
    @ViewBuilder var archive: some View {
        Bar("感恩与愿望实现").overlay(alignment: .trailing) { icon("plus", "新增记录") { m.newMemory() } }
        Picker("记录类别", selection: $m.achieved) {
            Text("感恩小事").tag(false)
            Text("愿望实现").tag(true)
        }.pickerStyle(.segmented)
        let set = m.d.memories.filter { $0.achieved == m.achieved }
        if set.isEmpty {
            Text("把这一刻记在这里").largeTitle()
            primary("添加记录") { m.newMemory() }
        }
        ForEach(set) { a in
            Button {
                m.memory = a
                m.panel = "memoryDetail"
            } label: {
                VStack(alignment: .leading) {
                    Picture(a.photo).frame(height: 174).clipShape(RoundedRectangle(cornerRadius: 16))
                    Text(a.title).font(serif(22))
                    Text(day(a.date)).dim()
                }
            }.accessibilityLabel(a.title)
        }
    }
    @ViewBuilder var report: some View {
        Bar("本机体验记录")
        Banner(m.d.art, "这一次，走到了哪里？", "A journey in numbers")
        Text("仅记录本机操作次数，包含重复操作。数据不会上传，无法代表用户转化率。").dim()
        if m.demo {
            Text("示例时间 · " + m.today)
            Flow {
                ForEach([1, 7, 21], id: \.self) { n in pill("过 \(n) 天") { m.later(n) } }
                pill(m.d.failNext ? "取消模拟失败" : "下次创作失败") { m.d.failNext.toggle() }
                pill("查看免费版") { m.freeMode() }
            }
        }
        VStack(spacing: 13) {
            ForEach(
                [
                    "打开欢迎页", "开始定制", "查看邀请", "兑换邀请", "跳过邀请", "开始答题", "继续答题", "问卷回访提醒", "完成问卷", "修改试听内容", "试听片段",
                    "保存免费片段", "会员保存来信", "展示方案", "邀请进入方案", "暂不订阅", "方案回访提醒", "回看方案", "确认模拟试用", "关联网页订单", "取消续订",
                    "生成分享卡", "首次播放", "今日打卡",
                ], id: \.self
            ) { k in LabeledContent(k, value: String(m.d.events[k] ?? 0)) }
        }.tile()
        Text("满 15 分钟、90 分钟、6 小时、24 小时再次打开可看到问卷提醒，完成后停止。暂不订阅一天后可显示一次方案提醒。").dim()
        Toggle("问卷提醒", isOn: $m.d.quizNotices)
        Toggle("方案提醒", isOn: $m.d.offerNotice).onChange(of: m.d.offerNotice) {
            if !m.d.offerNotice { m.d.declined = nil }
        }
    }
}
struct Preferences: View {
    @EnvironmentObject var m: Store
    @State var name = ""
    @State var note = ""
    @State var who = ""
    @State var wish = ""
    @State var time = Date()
    @ViewBuilder var body: some View {
        Group {
            switch m.panel {
            case "settings": settings
            case "people", "person", "child": people
            case "review": review
            case "rename":
                field("你的昵称", $name, 14)
                primary("保存") {
                    m.d.name = name.clean.nonempty ?? "旅人"
                    let s = m.d.name
                    m.d.answers["name"] = s
                    m.close()
                }
            case "language":
                ForEach(["跟随系统", "简体中文"], id: \.self) { v in
                    row(v, m.d.language == v ? "checkmark" : "globe", "不支持的语言使用简体中文") {
                        if m.commit({ $0.language = v }) {
                            m.close()
                            m.tip("已选择" + v)
                        }
                    }
                }
            case "offer":
                Text("可以继续免费收听，也可以回看方案。")
                primary("回看方案") {
                    m.event("回看方案")
                    m.pay(.membership)
                }
                Button("继续免费使用") { m.close() }
            default: feedback
            }
        }.onAppear {
            switch m.panel {
            case "person":
                if let p = m.d.people.first(where: { $0.id == m.personID }) {
                    name = p.name
                    note = p.note
                }
            case "rename", "review":
                name = m.d.name
                note = m.d.recall
                who = m.d.answers["who"] ?? ""
            case "child": name = m.q.answers["child"] ?? ""
            case "settings": time = readTime(m.d.habit?.time.nonempty ?? m.d.remind)
            default: note = m.d.opinion
            }
        }
    }
    @ViewBuilder var people: some View {
        if m.panel == "people" {
            ForEach(m.d.people) { p in
                HStack {
                    row(p.name, "person", p.note) {
                        if m.page == .questions { m.choosePerson(p.name) } else { m.addPerson(p.id) }
                    }
                    icon("pencil", "编辑人物") { m.addPerson(p.id) }
                }
            }
            row("添加人物", "plus") { m.addPerson() }
            if m.page == .questions && m.q.current.key == "specific" {
                Button("先不填写") {
                    m.close()
                    m.next(true)
                }
            }
        } else if m.panel == "child" {
            field("孩子的称呼", $name, 16)
            primary("继续") {
                m.q.answers["child"] = name.clean
                m.close()
                m.next()
            }
            Button("稍后再说") { m.close() }
        } else {
            field("人物称呼", $name, 16)
            field("一段回忆 · 选填", $note, 80, 3)
            Text("不读取通讯录，选中的人物可能出现在来信中。").dim()
            primary("保存") {
                let n = name.clean
                guard !n.isEmpty, !m.d.people.contains(where: { $0.name == n && $0.id != m.personID }) else {
                    m.tip("请填写未使用的称呼")
                    return
                }
                if let i = m.d.people.firstIndex(where: { $0.id == m.personID }) {
                    m.updatePerson(m.d.people[i].name, n)
                    m.d.people[i].name = n
                    m.d.people[i].note = note.clean
                    m.panel = "people"
                } else {
                    m.d.people.append(Person(name: n, note: note.clean))
                    m.choosePerson(n)
                }
            }
            if !m.personID.isEmpty {
                Button("移除人物", role: .destructive) {
                    m.ask("移除人物？", "已写好的故事保留原文。", "移除") {
                        if let i = m.d.people.firstIndex(where: { $0.id == m.personID }) {
                            let p = m.d.people.remove(at: i)
                            m.updatePerson(p.name, "")
                        }
                        m.panel = "people"
                    }
                }
            }
        }
    }
    @ViewBuilder var settings: some View {
        row("会员与账单", "sparkles", m.plusOn ? "Plus" : "免费版") { m.pay(.membership) }
        row("界面语言", "globe", m.d.language) { m.panel = "language" }
        VoiceButton()
        DatePicker("练习提醒时间", selection: $time, displayedComponents: .hourAndMinute).onChange(of: time) { _, v in
            let t = timeString(v)
            if t != (m.d.habit?.time.nonempty ?? m.d.remind) {
                m.d.remind = t
                m.d.habit?.time = t
            }
        }
        if m.d.habit != nil {
            Button(m.d.habit?.time.isEmpty == true ? "开启练习提醒" : "关闭练习提醒") {
                let v = m.d.habit?.time.isEmpty == true ? timeString(time) : ""
                m.d.habit?.time = v
            }
        }
        Toggle("播放环境音", isOn: Binding(get: { m.d.ambient }, set: { _ in m.soundToggle() }))
        row("说明与隐私", "lock") { m.panel = "terms" }
        if m.demo {
            Button("退出示例") { m.exitDemo() }
        } else {
            Button("清除原型数据", role: .destructive) {
                m.ask("清除本地数据？", "将清空愿望、日记、照片、录音和模拟会员。", "清除并重新开始") { m.reset() }
            }
        }
        primary("完成") { m.close() }
    }
    @ViewBuilder var review: some View {
        Text("这些选择会用于新来信，已经写好的故事不变。").dim()
        field("希望记住的画面", $note, 48, 3)
        field("怎么称呼你", $name, 14)
        let choices = Set(["自己", m.d.answers["who"] ?? ""] + m.d.people.map(\.name)).filter { !$0.isEmpty }
            .sorted()
        Picker("想和谁分享", selection: $who) {
            Text("暂不指定").tag("")
            ForEach(choices, id: \.self) { Text($0).tag($0) }
        }
        if !m.d.wishes.isEmpty {
            Picker("已实现的愿望", selection: $wish) {
                Text("保留全部愿望").tag("")
                ForEach(m.d.wishes, id: \.self) { Text($0).tag($0) }
            }
            Text("选中的愿望将移至「愿望实现」，来信和练习记录会保留。").dim()
        }
        primary("保存回顾") {
            let old = m.d
            let n = name.clean.nonempty ?? m.d.name
            let date = m.now
            m.d.name = n
            m.d.answers["name"] = n
            m.d.answers["who"] = who
            m.d.recall = note.clean
            m.d.nextReview = plus(date, 6)
            if !wish.isEmpty {
                let a = Memory(date: date, achieved: true, title: wish, photo: "v\(m.art(wish))", wish: wish)
                m.d.memories.insert(a, at: 0)
                m.retire(wish)
            }
            if m.flush() {
                m.close()
                m.tip("已更新定制偏好")
            } else {
                m.d = old
            }
        }
        Button("下次再说") { m.close() }
    }
    @ViewBuilder var feedback: some View {
        Text("反馈只保存在这份本机资料中，不会发布到商店。").dim()
        field("写下你的感受", $note, 240, 3)
        if m.panel == "opinion" {
            primary("保存反馈") { if note.clean.isEmpty { m.tip("请先写下感受") } else { rate("文字反馈") } }
        } else {
            let choices = m.panel == "rating" ? ["1 ★", "2 ★", "3 ★", "4 ★", "5 ★"] : ["不太贴近", "有些贴近", "非常贴近"]
            Flow { ForEach(choices, id: \.self) { v in pill(v) { rate(v) } } }
        }
        Button("以后再说") { m.close() }
    }
    func rate(_ v: String) {
        if m.commit({
            $0.rating = v
            $0.opinion = note.clean
            $0.rated = true
        }) {
            m.close()
            m.tip("已保存在本机")
        }
    }
}
