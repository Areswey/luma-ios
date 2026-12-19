import SwiftUI

extension Store {
    var notes: [String] {
        let start = max(0, days(d.created, now)) % 4
        return (0..<4).map { book.notes[($0 + start) % 4] } + [d.answers["word"]?.nonempty ?? book.notes[4]]
    }
    var note: String { notes[min(d.noteIndex, 4)] }
    func moveNote(_ step: Int) {
        d.noteDay = today
        d.noteIndex = min(5, max(0, d.noteIndex + step))
    }
    func write(_ entry: Journal? = nil, append: String = "") {
        var j = entry ?? d.draft ?? Journal(date: now)
        if !append.isEmpty {
            guard j.body.count + append.count + 1 <= 24000 else {
                tip("草稿已达字数上限，原文已保留")
                return
            }
            j.body += (j.body.isEmpty ? "" : "\n") + append.replacingOccurrences(of: "\n", with: "")
            j.reply = ""
            d.draft = j
        }
        journal = j
        initialJournal = j
        pending = nil
        go(.writing)
    }
    var savedEntry: Bool { d.journal.contains { $0.id == journal.id } }
    func holdEntry() { if !savedEntry { d.draft = journal.body.clean.isEmpty ? nil : journal } }
    func saveEntry() {
        guard !journal.body.clean.isEmpty else {
            tip("先写一句今天的感受")
            return
        }
        let j = journal
        if commit({ data in
            if let i = data.journal.firstIndex(where: { $0.id == j.id }) {
                data.journal[i] = j
            } else {
                data.journal.insert(j, at: 0)
                data.draft = nil
            }
        }) {
            leave()
            tip("日记已保存")
        }
    }
    var expired: Bool {
        if let h = d.habit { return days(h.start, now) >= 21 }
        return false
    }
    var journey: Int { min(21, max(1, days(d.habit?.start ?? now, now) + 1)) }
}
struct Notes: View {
    @EnvironmentObject var m: Store
    @State var drag: CGFloat = 0
    var body: some View {
        let i = m.d.noteIndex
        let n = m.note
        Screen {
            HStack {
                Text("每日寄语").largeTitle()
                Spacer()
                pill("♡ 已喜欢 \(m.d.hearts.count)") { m.panel = "liked" }
            }
            if i >= 5 {
                Banner(1, "今天的寄语已读完", "明天再来，或把喜欢的话写进日记。")
                primary("再读一次") { m.moveNote(-5) }
            } else {
                VStack(spacing: 20) {
                    Picture(i).aspectRatio(1.34, contentMode: .fit).overlay(alignment: .topTrailing) {
                        Stamp().padding(9)
                    }
                    Text("A note to myself").font(serif(16)).foregroundStyle(gold)
                    Text(n).font(serif(24)).multilineTextAlignment(.center).lineSpacing(10).frame(minHeight: 85)
                    Text("0\(i+1)　 /　05").dim().padding(.bottom, 18)
                }.padding(9).background(paper).shadow(color: ink.opacity(0.15), radius: 16, y: 6)
                    .offset(x: drag).rotationEffect(.degrees(drag / 32))
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 20).onChanged { v in drag = v.translation.width }.onEnded {
                            v in
                            withAnimation {
                                if abs(v.translation.width) > 100 { m.moveNote(v.translation.width < 0 ? 1 : -1) }
                                drag = 0
                            }
                        })
                HStack {
                    icon("chevron.left", "上一张") { m.moveNote(-1) }.disabled(i == 0)
                    icon(m.d.hearts.contains(n) ? "heart.fill" : "heart", "喜欢寄语") { m.d.hearts.flip(n) }
                    primary("下一张", "arrow.right") { m.moveNote(1) }
                    icon("pencil", "写进日记") {
                        if m.d.draft != nil { m.panel = "append" } else { m.write(append: n) }
                    }
                }
                Button("跟读三遍，记住这句话") {
                    m.rounds = 0
                    m.panel = "practice"
                }.frame(maxWidth: .infinity)
            }
        }
    }
}
struct NotePanel: View {
    @EnvironmentObject var m: Store
    @State var text = ""
    var body: some View {
        switch m.panel {
        case "append":
            Text("把这条寄语加在草稿末尾吗？")
            Text(m.note).tile()
            primary("追加寄语并继续写") { m.write(append: m.note) }
            Button("只打开原草稿") { m.write() }
        case "draft":
            primary("继续上次书写") { m.write() }
            Button("放弃草稿，新写一篇", role: .destructive) {
                m.d.draft = nil
                m.write()
            }
        case "leaveJournal":
            primary("保存修改并离开") { m.saveEntry() }
            Button("放弃本次修改") { m.leave() }
            Button("继续编辑") { m.close() }
        case "liked":
            if m.d.hearts.isEmpty { Text("还没有喜欢的寄语") }
            ForEach(m.d.hearts, id: \.self) { v in row(v, "heart.fill", "点按移出喜欢") { m.d.hearts.flip(v) } }
        default:
            Text("跟读 \(m.rounds) / 3")
            Text(m.note).font(serif(22))
            Text("用键盘听写或手动输入，按顺序匹配至少一半文字计一次，不检测发音。").dim()
            field("输入听写结果", $text, 150, 3)
            primary("完成本次跟读") {
                let all = m.note.filter { $0.isLetter || $0.isNumber }
                var rest = all[...]
                var count = 0
                for c in text {
                    if let i = rest.firstIndex(of: c) {
                        rest = rest[rest.index(after: i)...]
                        count += 1
                    }
                }
                if all.isEmpty || count * 2 < all.count {
                    m.tip("再读一次，留意句子的顺序")
                    return
                }
                m.rounds += 1
                text = ""
                if m.rounds == 3 {
                    m.moveNote(1)
                    m.close()
                    m.tip("已完成三次跟读")
                }
            }
        }
    }
}
struct Diary: View {
    @EnvironmentObject var m: Store
    let prompts = ["今天，哪一个瞬间值得留下？", "那一刻，身体有什么感受？", "你想对那时的自己说什么？", "明天可以从哪件小事开始？"]
    var body: some View {
        Screen {
            if m.page == .journal {
                Bar("我的日记").overlay(alignment: .trailing) {
                    icon("plus", "写一篇") { if m.d.draft != nil { m.panel = "draft" } else { m.write() } }
                }
                Banner(2, "写给此刻的自己", "Letters to myself")
                if let j = m.d.draft { row("继续书写", "pencil", j.body.short(45)) { m.write() }.tile() }
                if m.d.journal.isEmpty { primary("开始写日记") { m.write() } }
                ForEach(m.d.journal) { j in
                    let consent =
                        j.personal ? (m.now.timeIntervalSince(j.date) < 604800 ? " · 已允许个性化" : " · 个性化已过期") : ""
                    row(j.body.short(55), "book", day(j.date) + " · " + j.mood + consent) { m.write(j) }.tile()
                }
            } else {
                editor
            }
        }
    }
    @ViewBuilder var editor: some View {
        Bar(m.savedEntry ? "编辑日记" : "今日手记").overlay(alignment: .trailing) { Button("保存") { m.saveEntry() } }
        Text(day(m.journal.date) + (m.savedEntry ? " · 保存后更新" : " · 自动保存本地草稿")).dim()
        Text("今天，哪个瞬间让你停了下来？").font(serif(21))
        Flow {
            ForEach(["平静", "明亮", "期待", "疲惫", "低落"], id: \.self) { mood in
                pill(mood, m.journal.mood == mood) {
                    m.journal.mood = mood
                    m.journal.reply = ""
                    m.holdEntry()
                }
            }
        }
        Flow {
            pill(m.journal.guided ? "切换为安静书写" : "引导式书写") {
                m.journal.guided.toggle()
                m.holdEntry()
            }
            pill("语音日记") { m.record("journal") }
        }
        if m.journal.guided {
            VStack(alignment: .leading, spacing: 10) {
                Text(prompts[m.journal.step % prompts.count])
                Button("继续追问  →") {
                    let s = m.journal.body
                    if s.clean.isEmpty || s == m.journal.last {
                        m.tip("先在下方写一句新的感受")
                        return
                    }
                    m.journal.step += 1
                    m.journal.last = s
                    m.holdEntry()
                }.foregroundStyle(gold)
            }.tile()
        }
        TextEditor(text: $m.journal.body).scrollContentBackground(.hidden).frame(height: 180).entry()
            .accessibilityLabel("日记正文").onChange(of: m.journal.body) { _, s in
                if s.count > 24000 { m.journal.body = String(s.prefix(24000)) }
                m.journal.reply = ""
                m.holdEntry()
            }
        Text("\(m.journal.body.count) / 24000").dim()
        if !m.journal.reply.isEmpty { Text(m.journal.reply).tile() }
        Button("读一封回信") {
            if m.journal.body.clean.isEmpty {
                m.tip("先写一句今天的感受")
                return
            }
            m.journal.reply =
                "你写下了“\(m.journal.body.short(38))”。"
                + (["疲惫", "低落"].contains(m.journal.mood) ? "辛苦了。如果现在能少做一件事情，你会把哪一件留给明天？" : "如果这一刻能在明天重现，你最想留住什么？")
            m.holdEntry()
        }
        Toggle("允许下次定制引用这篇日记的开头", isOn: $m.journal.personal).onChange(of: m.journal.personal) { m.holdEntry() }
        Text("默认关闭。开启后 7 天内可用于新故事，随时可在这里关闭。").dim()
        primary("保存日记") { m.saveEntry() }
        Button(m.savedEntry ? "删除日记" : "放弃草稿", role: .destructive) {
            m.ask("确认移除？", "移除后无法恢复。", "移除") {
                let id = m.journal.id
                if m.commit({ data in
                    data.journal.removeAll { $0.id == id }
                    if data.draft?.id == id { data.draft = nil }
                }) {
                    m.back()
                }
            }
        }
    }
}
struct Practice: View {
    @EnvironmentObject var m: Store
    @State var shift = 0
    @State var target = ""
    @State var time = Date()
    let grid = Array(repeating: GridItem(.flexible()), count: 7)
    var body: some View {
        Screen {
            if m.page == .streaks { calendar } else if m.page == .reminder { reminder } else { challenge }
        }
    }
    @ViewBuilder var challenge: some View {
        let h = m.d.habit
        let n = m.journey
        Bar("21 天声音练习").overlay(alignment: .trailing) {
            Button("统计") { m.go(.streaks) }.frame(width: 60, height: 44).contentShape(Rectangle())
        }
        Banner(
            1, h == nil ? "给自己 21 个清晨" : ((m.expired ? "本期结束" : "第 \(n) 天") + " · 累计 \(h?.days.count ?? 0) 天"),
            "A little closer, every day")
        heading(
            m.expired ? "回望这段旅程" : h?.days.contains(m.today) == true ? "今天已完成" : "每天，留一分钟给自己",
            "播放进度达到 75% 即可打卡，每天只记一次。漏掉的日子不会中断计划。")
        if let h {
            LazyVGrid(columns: grid) {
                ForEach(0..<21, id: \.self) { i in
                    marker(i + 1, h.days.contains(day(plus(h.start, i))), i + 1 == n && !m.expired)
                }
            }
            Text((h.target.nonempty ?? "全部愿望") + " · " + (h.time.nonempty ?? "未开启提醒")).dim()
            if m.expired {
                primary("开启下一期") { reset() }
            } else {
                let pool = m.d.letters.filter {
                    h.target.isEmpty ? m.d.wishes.contains($0.wish) : $0.wish == h.target
                }
                if !m.plusOn {
                    primary("查看会员状态") { m.pay(.membership) }
                } else if pool.isEmpty {
                    row("查看愿望", "book", "等待愿望来信") {
                        if h.target.isEmpty { m.go(.wishes) } else { m.history(h.target) }
                    }
                } else {
                    let o = pool[(n - 1) % pool.count]
                    Track(o)
                    primary("开始收听") { m.open(o.id) }
                }
                Button("重新开始 21 天练习") { reset() }
            }
        } else {
            primary(m.plusOn ? "选择提醒与练习内容" : "体验 Plus 练习") {
                if m.plusOn { m.go(.reminder) } else { m.pay(.challenge) }
            }
        }
    }
    func reset() { m.ask("重新开始 21 天练习？", "会保留已有打卡记录。", "重新开始") { m.d.habit = nil } }
    func marker(_ n: Int, _ done: Bool, _ active: Bool) -> some View {
        Text(done ? "✓" : String(n)).font(.footnote).frame(maxWidth: .infinity, minHeight: 34).foregroundStyle(
            done ? .white : ink
        ).background(done ? ink : sky, in: Circle()).overlay(Circle().stroke(active ? gold : .clear))
    }
    func begin(_ t: String) {
        let h = Habit(start: m.now, target: target, time: t)
        if m.commit({
            $0.habit = h
            if !t.isEmpty { $0.remind = t }
        }) {
            m.back()
            m.tip("21 天练习已开始")
        }
    }
    @ViewBuilder var reminder: some View {
        Bar("开始练习")
        Banner(0, "明天，也听听你的声音", "21 days")
        Picker("为哪个愿望练习？", selection: $target) {
            Text("全部愿望").tag("")
            ForEach(m.d.wishes, id: \.self) { Text($0).tag($0) }
        }.pickerStyle(.menu)
        Text("轻屿 · 提醒预览\n今天的来信在等你，留一分钟给自己。").tile()
        Flow { ForEach(["07:30", "13:00", "21:30"], id: \.self) { t in pill(t) { time = readTime(t) } } }
        DatePicker("练习时间", selection: $time, displayedComponents: .hourAndMinute).onAppear {
            time = readTime(m.d.remind)
        }
        Text("只在应用内展示，不申请系统通知权限。").dim()
        primary("设定时间并开始") { begin(timeString(time)) }
        Button("跳过提醒，直接开始") { begin("") }
    }
    @ViewBuilder var calendar: some View {
        let c = Calendar.current
        let month = c.date(byAdding: .month, value: shift, to: m.now)!
        let start = c.dateInterval(of: .month, for: month)!.start
        let pad = c.component(.weekday, from: start) - 1
        let count = c.range(of: .day, in: .month, for: month)!.count
        Bar("收听足迹")
        Banner(1, "连续 \(m.streak) 天", "已完成 \(m.d.done.count) 天")
        HStack {
            icon("chevron.left", "上个月") { shift -= 1 }
            Spacer()
            Text(String(day(start).prefix(7)))
            Spacer()
            icon("chevron.right", "下个月") { shift += 1 }
        }
        LazyVGrid(columns: grid) {
            ForEach(Array("日一二三四五六"), id: \.self) { Text(String($0)).dim() }
            ForEach(0..<(pad + count), id: \.self) { i in
                if i < pad {
                    Color.clear.frame(height: 34)
                } else {
                    let d = day(plus(start, i - pad))
                    marker(i - pad + 1, m.d.done.contains(d), d == m.today)
                }
            }
        }.tile()
        row("21 天声音练习", "flag") { m.go(.challenge) }
    }
}
func readTime(_ t: String) -> Date {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f.date(from: t) ?? Date()
}
func timeString(_ d: Date) -> String {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f.string(from: d)
}
