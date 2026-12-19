import SwiftUI

extension Store {
    func start() {
        audio.stop()
        if let saved = d.quiz {
            q = saved
            editing = false
            event("继续答题")
            go(.questions)
        } else {
            event("开始定制")
            event("查看邀请")
            panel = "start"
        }
    }
    func begin(_ portrait: Bool) {
        q = Quiz(art: scene, portrait: portrait, extended: portrait, started: now)
        editing = false
        d.quiz = q
        event("开始答题")
        flush()
        go(.questions)
    }
    func editQuiz() {
        guard let o = firstLetter else { return }
        audio.stop()
        editing = true
        q = Quiz(
            art: o.art, portrait: o.answers["_mode"] == "portrait", extended: o.answers["_mode"] != "short",
            answers: o.answers)
        go(.questions, replace: true)
    }
    func holdQuiz(_ checkpoint: Bool = true) {
        if !editing {
            d.quiz = q
            if checkpoint { flush() }
        }
    }
    func previous() {
        if q.index > 0 {
            q.index -= 1
            holdQuiz()
        } else if editing {
            editing = false
            go(.preview, replace: true)
        } else {
            holdQuiz()
            tab(.welcome)
        }
    }
    func next(_ skip: Bool = false, _ finish: Bool = false) {
        let k = q.current.key
        if skip { q.value = "" }
        q.value = q.value.clean
        if k == "wish" && q.value.isEmpty {
            tip("请先写下愿望")
            return
        }
        if k == "age" && !q.value.isEmpty && (q.value.count > 3 || !q.value.allSatisfy(\.isNumber)) {
            tip("请填写数字，或跳过这题")
            return
        }
        if k == "family" && q.value != "有" { q.answers["child"] = nil }
        if k == "specific" && q.value == "有" {
            panel = "people"
            return
        }
        if !finish && q.index + 1 < q.questions.count {
            q.index += 1
            holdQuiz()
            return
        }
        let wish = q.answers["wish"]?.clean ?? ""
        guard !wish.isEmpty else {
            q.index = q.portrait ? 6 : 0
            tip("请先写下愿望")
            return
        }
        let old = editing ? firstLetter?.wish : nil
        if d.wishes.count >= 8 && !d.wishes.contains(wish) && !d.wishes.contains(old ?? "") {
            tip("请先管理已保存的 8 个愿望")
            return
        }
        let before = d
        if let old, old != wish, !d.wishes.contains(wish) { renameWish(old, wish) }
        if !d.wishes.contains(wish) { d.wishes.insert(wish, at: 0) }
        if !q.extended {
            q.answers = q.answers.filter { key, _ in book.questions.prefix(6).contains { $0.key == key } }
        }
        q.answers["_mode"] = q.portrait ? "portrait" : q.extended ? "long" : "short"
        if let n = q.answers["name"]?.nonempty { d.name = n }
        if let s = q.answers["time"]?.split(separator: " ").last, s.contains(":") { d.remind = String(s) }
        d.art = q.art
        d.answers = q.answers
        d.artByWish[wish] = q.art
        var o = compose(q.answers, q.art)
        if editing, let i = d.letters.firstIndex(where: { $0.id == previewID }) {
            o.id = previewID
            d.letters[i] = o
            d.progress[o.id] = nil
        } else {
            d.letters.insert(o, at: 0)
        }
        let beforeListen = !editing && !plusOn && d.team
        if !editing { d.quiz = nil }
        event(editing ? "修改试听内容" : "完成问卷")
        d.first = o.id
        guard flush() else {
            d = before
            return
        }
        editing = false
        previewID = o.id
        busyPage(replace: true) {
            self.go(.preview, replace: true)
            if beforeListen { self.pay(.first) }
        }
    }
    func busyPage(replace: Bool = false, _ complete: @escaping () -> Void) {
        go(.making, replace: replace)
        loadTask?.cancel()
        loadTask = Task {
            do { try await Task.sleep(for: .milliseconds(850)) } catch { return }
            if page == .making { complete() }
        }
    }
    func compose(_ a: [String: String], _ art: Int) -> Letter {
        let f = book.stories[art]
        let w = a["wish"]?.nonempty ?? f.wish
        func val(_ k: String, _ fallback: String = "") -> String { a[k]?.nonempty ?? fallback }
        let who = val("who")
        let why = val("why")
        let city = val("city")
        let share = who.isEmpty || who == "自己" ? "你在日历上，给今天画了一颗小星星。" : "你想把这一天讲给\(who)听。"
        let salutation = val("name", d.name).nonempty.map { $0 + "，" } ?? ""
        let wish = w.trimmingCharacters(in: CharacterSet(charactersIn: "。！？!?，,、."))
        var lines = ["\(salutation)还记得你写下的愿望吗？\(wish)。你看，这一天真的来了。"]
        lines.append(
            val("detail", f.detail).trimmingCharacters(in: CharacterSet(charactersIn: "。！.!")) + "。"
                + (city.isEmpty ? f.lines[0] : "这是你喜欢的地方，\(city)。"))
        if ["city", "hour", "room", "sounds"].contains(where: { !val($0).isEmpty }) {
            lines.append("\(val("hour","此时"))，你在\(val("room","安静的窗边"))，听见\(val("sounds","远处的风"))。")
        }
        lines.append((why.isEmpty ? f.lines[1] : "当时你说，最珍贵的是“\(why)”。现在，你可以慢慢享受它了。") + share)
        lines.append(
            val("block").isEmpty ? "你曾担心要走很远的路，没想到这一刻就在不经意间到来。" : "你也曾为“\(val("block"))”停下脚步。好在，你还是决定往前走。")
        lines.append(f.lines.last ?? "")
        if !val("job").isEmpty {
            lines.append(
                "那时候，你用“\(val("job"))”来介绍自己。" + (val("feeling").isEmpty ? "" : "你曾说，这份工作让你感到“\(val("feeling"))”。"))
        }
        if !val("child").isEmpty { lines.append("你也给\(val("child"))留下了一张小小的明信片。") }
        if !["", "没有", "暂时不说", "有"].contains(val("specific")) { lines.append("你想和\(val("specific"))把这一天再过一次。") }
        if !val("small", val("work")).isEmpty { lines.append("今天也有时间去\(val("small",val("work")))。") }
        if let p = d.people.first(where: { $0.name == who }), !p.note.isEmpty {
            lines.append("你想到\(who)，也想到你写下的这句话：“\(p.note)”。")
        }
        if !val("comp").isEmpty { lines.append("你想要的陪伴，是有人愿意\(val("comp"))。") }
        if !val("past").isEmpty || !val("strength").isEmpty {
            lines.append(
                (val("past").isEmpty ? "" : "还记得“\(val("past"))”吗？") + "这一路，你一直带着\(val("strength","自己的勇气"))。")
        }
        if !val("next").isEmpty { lines.append("明天，就从“\(val("next"))”开始。") }
        lines.append(
            val(
                "word",
                ["安静陪伴": "不用说话，在这里坐一会儿就好。", "轻快坚定": "出发吧，下一个清晨在等你。"][val("kind")] ?? "写给未来的这封信，已经被今天的你，轻轻接住了。"))
        return Letter(title: w.short(18), wish: w, lines: lines, art: art, answers: a)
    }
    func free() {
        audio.stop()
        d.signed = true
        d.payDraft = ""
        event(plusOn ? "会员保存来信" : "保存免费片段")
        flush()
        tab(.home)
    }
    func pay(_ target: Destination) {
        if audio.full { audio.pause() } else { audio.stop() }
        payTarget = target
        selectingPlan = !plusOn && (d.plan == nil || target != .membership)
        if selectingPlan {
            event("展示方案")
            if d.invited { event("邀请进入方案") }
        }
        if !d.signed && target == .first { d.payDraft = choice }
        flush()
        go(.pay)
    }
    func closePay() {
        if !plusOn && selectingPlan {
            event("暂不订阅")
            if d.offerNotice { d.declined = now }
        }
        payTarget = .membership
        d.payDraft = ""
        flush()
        back()
    }
    func activate(_ web: Bool) {
        if plusOn {
            tip("已有有效会员，无需重复开通")
            return
        }
        let plan = Plan(option: web ? "年付" : choice, source: web ? "网页订单" : "App Store", end: plus(now, 7))
        let via = page == .pay ? payTarget : nil
        let ok = commit { data in
            data.plan = plan
            data.payDraft = ""
            data.offerNotice = false
            data.declined = nil
            data.events[web ? "关联网页订单" : "确认模拟试用", default: 0] += 1
        }
        guard ok else { return }
        close()
        payTarget = .membership
        for w in d.wishes { batch(w, 3) }
        if !d.signed || via == .first {
            d.signed = true
            tab(.home)
            if via == .first { open(previewID, autostart: false) }
            return
        }
        if let via {
            back()
            switch via {
            case .story(let id): open(id, autostart: false)
            case .challenge: go(.reminder)
            case .edit(let id):
                selected = id
                panel = "rewrite"
            case .queue(let id, let next): enqueue(id, next)
            case .playlist(let random): runList(random)
            case .wish(let w): wish(w)
            case .create: go(.create)
            default: break
            }
        }
        tip(web ? "已关联网页示例订单" : "已开启模拟试用，不会扣费")
    }
    func preview(_ o: Letter) {
        audio.stop()
        previewID = o.id
        go(.preview)
    }
}
struct Welcome: View {
    @EnvironmentObject var m: Store
    @State var offset: CGFloat = 0
    var body: some View {
        GeometryReader { g in
            let wide = min(g.size.width * 0.73, 315)
            let high = min(g.size.height * 0.44, 380)
            ScrollView {
                VStack(spacing: 12) {
                    HStack(spacing: 4) {
                        Logo()
                        Spacer(minLength: 0)
                        VoiceButton()
                        icon(m.d.ambient ? "speaker.wave.2" : "speaker.slash", "环境音") { m.soundToggle() }
                        Button(m.d.signed ? "回到首页" : "进入示例") {
                            if m.d.signed {
                                m.audio.stop()
                                m.tab(.home)
                            } else {
                                m.enterDemo()
                            }
                        }.font(.subheadline)
                    }.padding(.horizontal, 20)
                    Spacer(minLength: 6)
                    Text("你想听见怎样的未来？").font(serif(31)).minimumScaleFactor(0.78).lineLimit(1)
                    Text("选一张明信片，听一段未来的自己寄来的故事。").dim().minimumScaleFactor(0.82).lineLimit(1)
                    ZStack {
                        ForEach([-1, 1, 0], id: \.self) { delta in
                            let n = (m.scene + delta + 4) % 4
                            let story = book.stories[n]
                            Button {
                                if delta == 0 { m.sample(story) } else { move(delta) }
                            } label: {
                                VStack(spacing: 0) {
                                    Picture(n).overlay(alignment: .topTrailing) { Stamp().scaleEffect(0.8) }
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(story.title).font(serif(20))
                                            Text(story.english).font(serif(13)).foregroundStyle(muted)
                                        }
                                        Spacer()
                                        Image(systemName: "waveform").foregroundStyle(gold)
                                        PlayDisk(sound: m.audio, id: story.id)
                                    }.padding(10).frame(height: 64)
                                }.padding(7).frame(width: wide, height: max(244, high)).background(
                                    paper, in: RoundedRectangle(cornerRadius: 7)
                                ).shadow(color: ink.opacity(0.17), radius: 13, y: 8)
                            }.accessibilityLabel((delta == 0 ? "试听" : "选择") + story.title).rotationEffect(
                                .degrees(Double(delta) * 9)
                            ).offset(x: CGFloat(delta) * wide * 0.70 + offset, y: delta == 0 ? 0 : 24).opacity(
                                delta == 0 ? 1 : 0.65)
                        }
                    }.frame(width: g.size.width).padding(.vertical, 14).simultaneousGesture(
                        DragGesture(minimumDistance: 18).onChanged { offset = $0.translation.width * 0.32 }.onEnded
                        { v in
                            if abs(v.translation.width) > 60 { move(v.translation.width < 0 ? 1 : -1) }
                            offset = 0
                        })
                    HStack(spacing: 13) {
                        icon("chevron.left", "上一张明信片") { move(-1) }
                        ForEach(0..<4, id: \.self) { n in
                            Button {
                                move(n - m.scene)
                            } label: {
                                Capsule().fill(m.scene == n ? ink : muted.opacity(0.35)).frame(
                                    width: m.scene == n ? 23 : 6, height: 6
                                ).frame(height: 35)
                            }.accessibilityLabel("第\(n+1)张")
                        }
                        icon("chevron.right", "下一张明信片") { move(1) }
                    }
                    Spacer(minLength: 4)
                    primary(m.d.quiz == nil ? "写下我的愿望" : "继续上次填写", "arrow.right") { m.start() }.padding(
                        .horizontal, 22)
                    HStack(spacing: 15) {
                        if m.d.quiz != nil {
                            Button("重新填写") {
                                m.ask("重新开始问卷？", "已保存的人物和来信会保留。", "重新填写") {
                                    m.d.quiz = nil
                                    m.d.team = false
                                    m.start()
                                }
                            }
                        } else if !m.d.signed, let o = m.firstLetter {
                            Button("回看来信") { m.preview(o) }
                        } else {
                            Button(m.d.invited ? "邀请码已应用" : "我有邀请码") { m.start() }
                        }
                        Button("找回账号与购买") { m.panel = "recover" }
                        Button("隐私说明") { m.panel = "terms" }
                    }.font(.footnote).padding(.vertical, 9)
                }.frame(width: g.size.width).frame(minHeight: g.size.height - 12)
            }
        }
    }
    func move(_ delta: Int) {
        m.audio.stop()
        withAnimation(.easeOut(duration: 0.25)) { m.scene = (m.scene + delta + 4) % 4 }
    }
}
struct Questions: View {
    @EnvironmentObject var m: Store
    var echo: String {
        let q = m.q
        let lite = [
            1: ("wish", "你想实现"), 2: ("why", "你珍惜的是"), 3: ("block", "先暂时放下"), 4: ("detail", "信里会有"),
            5: ("who", "这段时光留给"),
        ]
        let deep = [
            7: ("wish", "这封信会从这里开始"), 8: ("why", "这份期待，会成为故事里的转折"), 9: ("block", "先把这道坎写在纸上"),
            15: ("past", "带着这份经历，想象一个更远的明天"), 18: ("comp", "这是你期待的陪伴"),
        ]
        guard let pair = (q.portrait ? deep : lite)[q.index], let answer = q.answers[pair.0]?.nonempty else {
            return q.portrait && q.index == 15 ? "带上你的愿望，想象未来的清晨。" : ""
        }
        return pair.1 + " · “" + answer.short(36) + "”"
    }
    var body: some View {
        let q = m.q
        let k = q.current.key
        let last = q.index == q.questions.count - 1
        Screen {
            HStack {
                icon("chevron.left", "上一步") { m.previous() }
                VStack {
                    Text("\(q.extended ? "深度来信":"定制来信")　\(q.index+1) / \(q.questions.count)").font(.footnote)
                    ProgressView(value: Double(q.index + 1) / Double(q.questions.count))
                }
                Button {
                    m.next(true)
                } label: {
                    Text("跳过").frame(width: 54, height: 46).contentShape(Rectangle())
                }.disabled(k == "wish").opacity(k == "wish" ? 0 : 1)
            }.zIndex(2)
            Banner(q.art).allowsHitTesting(false)
            if !echo.isEmpty { Text(echo).dim().tile() }
            heading(
                (q.portrait && q.index > 5 ? (q.answers["name"]?.nonempty.map { $0 + "，" } ?? "") : "")
                    + q.current.title, q.current.description)
            field(
                q.current.prompt,
                Binding(
                    get: { m.q.value },
                    set: {
                        m.q.value = $0
                        m.holdQuiz(false)
                    }), k == "name" ? 14 : 80,
                ["name", "time", "city", "age", "from", "job", "specific"].contains(k) ? 1 : 2
            ).id(k)
            if ["wish", "detail", "past", "why", "block"].contains(k) {
                Button("语音作答") { m.record("answer") }.foregroundStyle(gold)
            }
            Flow {
                ForEach(options, id: \.self) { v in pill(v, q.value == v) { pick(v) } }
                if k == "who" || k == "specific" || k == "comp" { pill("重要人物") { m.panel = "people" } }
                if k == "family" && q.value == "有" { pill("添加孩子的称呼") { m.panel = "child" } }
            }
            if q.index == 0 && !q.portrait {
                Toggle("深度定制 · 19 问", isOn: $m.q.extended).onChange(of: m.q.extended) { m.holdQuiz() }
            }
            primary(last ? "生成我的来信" : "继续", "arrow.right") { m.next() }.disabled(q.value.clean.isEmpty).opacity(
                q.value.clean.isEmpty ? 0.48 : 1)
            if m.editing && !last { Button("保存修改，重新试听") { m.next(false, true) } }
            if m.d.wishes.count >= 8 && !m.editing {
                Button("管理已保存的愿望") {
                    m.holdQuiz()
                    m.d.signed = true
                    m.tab(.home)
                    m.go(.wishes)
                }
            }
        }.id(q.index)
    }
    var options: [String] {
        let f = book.stories[m.q.art]
        let o = m.q.current
        if o.key == "wish" { return [f.wish] + Array(o.options.prefix(2)) }
        if o.key == "detail" { return [String(f.detail.prefix { $0 != "，" })] + o.options.dropFirst() }
        return o.options
    }
    func pick(_ v: String) {
        let k = m.q.current.key
        m.q.value = v
        m.holdQuiz()
        if k == "family" && v == "有" {
            m.panel = "child"
        } else if m.q.extended && ["kind", "time", "gender", "relation", "family", "specific"].contains(k) {
            m.next()
        }
    }
}
struct PreviewLetter: View {
    @EnvironmentObject var m: Store
    var body: some View {
        Screen {
            if let o = m.firstLetter {
                Bar(m.d.signed ? "我的来信" : "你的第一封来信") {
                    if m.d.signed {
                        m.audio.stop()
                        m.back()
                    } else {
                        m.editQuiz()
                    }
                }
                heading((o.answers["name"]?.nonempty ?? "你好") + "，请查收", "把你的愿望，寄回今天。")
                VStack(alignment: .leading, spacing: 15) {
                    Banner(o.art)
                    HStack {
                        Text(o.title).font(serif(22))
                        Spacer()
                        Button {
                            m.sample(o)
                        } label: {
                            PlayDisk(sound: m.audio, id: o.id)
                        }.accessibilityLabel("试听片段")
                    }
                    Excerpt(s: m.audio, letter: o)
                    VoiceButton()
                    HStack {
                        Button("换个细节") { m.editQuiz() }
                        Spacer()
                        Button("分享明信片") { m.share(o.id) }
                    }
                }.tile()
                primary(m.plusOn ? "收听完整来信" : "解锁完整故事") {
                    if m.plusOn {
                        m.free()
                        m.open(o.id)
                    } else {
                        m.pay(.first)
                    }
                }
                Button(m.plusOn ? "保存并回到首页" : "保存片段，先免费使用") { m.free() }.frame(maxWidth: .infinity)
                if !m.d.signed {
                    Button("返回欢迎页") {
                        m.audio.stop()
                        m.tab(.welcome)
                    }.frame(maxWidth: .infinity)
                }
            }
        }
    }
}
struct ProgressScreen: View {
    @EnvironmentObject var m: Store
    var body: some View {
        VStack(spacing: 23) {
            Logo()
            if m.page == .preparing && m.preparingFailed {
                Text("故事暂时没有准备好")
                primary("重新加载") { m.preparePlayer(m.selected, true) }
                Button("返回") { m.back() }
            } else {
                ProgressView()
                Text(m.page == .making ? "正在写给你的信" : "正在准备声音与字幕").font(serif(22))
            }
        }.padding(25)
    }
}

struct Excerpt: View {
    @ObservedObject var s: Sound
    @EnvironmentObject var m: Store
    let letter: Letter
    var body: some View {
        let active = s.item?.id == letter.id && s.playing
        let line = (s.item?.id == letter.id ? s.item ?? letter : letter).index(s.position)
        VStack(alignment: .leading, spacing: 12) {
            Text(
                letter.lines.prefix(3).enumerated().reduce(into: AttributedString()) { text, pair in
                    var part = AttributedString(pair.element)
                    part.foregroundColor = active && line == pair.offset ? gold : ink
                    text.append(part)
                }
            ).lineSpacing(6)
            Button {
                m.sample(letter)
            } label: {
                Label(active ? (s.preparing ? "正在配音 · 暂停" : "暂停试听") : "免费试听", systemImage: "waveform")
            }.foregroundStyle(gold)
        }
    }
}
