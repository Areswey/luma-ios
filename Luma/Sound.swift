import AVFoundation
import Combine
import SwiftUI

// AVAudioSession activation can block while iOS negotiates an audio route.
actor AudioRoute {
    static let shared = AudioRoute()
    private var air: AVAudioPlayer?

    func ambience(_ scene: Int?) {
        guard !Task.isCancelled else { return }
        guard let scene, let url = Bundle.main.url(forResource: "Coast", withExtension: "wav") else {
            air?.pause()
            return
        }
        if air == nil {
            air = try? AVAudioPlayer(contentsOf: url)
            air?.numberOfLoops = -1
            air?.enableRate = true
            air?.volume = 0.05
        }
        air?.rate = [0.92, 0.71, 1.2, 0.81][scene]
        air?.play()
    }

    // Keep initialization and device activation off the UI thread.
    func narration(file: URL?, pcm: Data?, at position: Double, fraction: Bool, rate: Double) throws
        -> sending AVAudioPlayer
    {
        try Task.checkCancellation()
        let sound: AVAudioPlayer
        if let file {
            sound = try AVAudioPlayer(contentsOf: file)
        } else if let pcm {
            sound = try AVAudioPlayer(data: pcm)
        } else {
            throw CocoaError(.fileReadUnknown)
        }
        if rate != 1 {
            sound.enableRate = true
            sound.rate = Float(rate)
        }
        sound.currentTime = fraction ? position * sound.duration : min(position, sound.duration)
        try Task.checkCancellation()
        guard sound.play() else { throw CocoaError(.fileReadUnknown) }
        return sound
    }
    func activate(recording: Bool = false) async throws {
        let session = AVAudioSession.sharedInstance()
        let category: AVAudioSession.Category = recording ? .playAndRecord : .playback
        if session.category != category {
            try session.setCategory(category, mode: .default, options: recording ? [.defaultToSpeaker] : [])
        }
        #if compiler(>=6.4)
            if #available(iOS 27.0, *) {
                guard try await session.activate(options: []) else { throw CocoaError(.userCancelled) }
                return
            }
        #endif
        try session.setActive(true)
    }
}

@MainActor final class Sound: ObservableObject {
    @Published var playing = false
    @Published var preparing = false
    @Published var position = 0.0
    @Published var item: Letter?
    var full = false, logged = false, ambient = true, rate = 1.0, voice = Narrator.ning, limit = 0.0
    private var player: AVAudioPlayer?
    private var airTask: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    private var activation: Task<Void, Never>?
    private var parts: [Passage] = []
    private var current: Int?
    private var renders: [Int: Task<[Data], Error>] = [:]
    private let groupSize = 2
    var onEnd: (() -> Void)?, onProgress: (() -> Void)?, error: ((String) -> Void)?
    func configure(_ d: LibraryData) {
        ambient = d.ambient
        rate = d.rate
        voice = Narrator(d.voice)
    }
    func load(_ original: Letter, full: Bool, start: Double, prime: Bool = true) {
        stop()
        let o = voice.timed(original)
        item = o
        self.full = full
        logged = false
        limit = full ? o.length : (o.custom ? o.start(3) : min(12, o.length))
        position = start < limit - 1 ? start : 0
        if o.audio == nil {
            parts = Passage.split(o, full: full)
            if prime, let i = partIndex { _ = render(i / groupSize) }
        }
    }
    private var partIndex: Int? { parts.firstIndex { position < $0.to - 0.001 } }
    @discardableResult private func render(_ i: Int) -> Task<[Data], Error> {
        if let task = renders[i] { return task }
        let start = i * groupSize
        let passages = Array(parts[start..<min(parts.count, start + groupSize)])
        let speaker = voice
        let task = Task { try await LocalNarrator.synthesize(passages, voice: speaker) }
        renders[i] = task
        return task
    }
    func soundscape() {
        let scene = playing && ambient ? item?.art : nil
        airTask?.cancel()
        airTask = Task { await AudioRoute.shared.ambience(scene) }
    }
    func pause() {
        playing = false
        preparing = false
        activation?.cancel()
        timer?.cancel()
        player?.pause()
        soundscape()
    }
    func stop() {
        pause()
        for task in renders.values { task.cancel() }
        renders.removeAll()
        parts.removeAll()
        current = nil
        player = nil
        item = nil
        full = false
        position = 0
    }
    func seek(_ v: Double) {
        let active = playing
        pause()
        position = max(0, min(v, limit - 0.05))
        if active { play() }
    }
    func toggle() { if playing { pause() } else { play() } }
    func play() {
        guard item != nil else { return }
        if position >= limit - 0.18 { position = 0 }
        startPart()
    }
    private func startPart() {
        guard let o = item else { return }
        timer?.cancel()
        activation?.cancel()
        player?.pause()
        let index = partIndex
        current = index
        playing = true
        preparing = o.audio == nil
        activation = Task {
            do {
                let url: URL?
                let data: Data?
                let offset: Double
                if let track = o.audio {
                    url = try voice.track(track)
                    data = nil
                    offset = position
                } else if let index {
                    let part = parts[index]
                    for k in Array(renders.keys) where abs(k - index / groupSize) > 1 {
                        renders.removeValue(forKey: k)?.cancel()
                    }
                    offset = min(0.998, max(0, (position - part.from) / (part.to - part.from)))
                    url = nil
                    data = try await render(index / groupSize).value[index % groupSize]
                } else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                try Task.checkCancellation()
                try await AudioRoute.shared.activate()
                try Task.checkCancellation()
                let next = try await AudioRoute.shared.narration(
                    file: url, pcm: data, at: offset, fraction: index != nil, rate: rate)
                guard !Task.isCancelled, playing, item?.id == o.id else {
                    next.stop()
                    return
                }
                player = next
                preparing = false
                if let index {
                    let group = index / groupSize + 1
                    if group * groupSize < parts.count { render(group) }
                }
                soundscape()
                watchPlayback()
            } catch {
                if !Task.isCancelled {
                    if let index { renders.removeValue(forKey: index / groupSize) }
                    pause()
                    if let connection = error as? URLError,
                        [.cannotConnectToHost, .timedOut, .networkConnectionLost].contains(connection.code)
                    {
                        self.error?("请在 Mac 打开「启动配音」后重试")
                    } else {
                        self.error?(o.audio == nil ? "配音未完成，请重试或改写这段内容" : "暂时无法播放这段旁白，请重试")
                    }
                }
            }
        }
    }
    private func watchPlayback() {
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(90)) } catch { return }
                self?.advance()
            }
        }
    }
    private func advance() {
        guard playing, let p = player else { return }
        let part = current.map { parts[$0] }
        let from = part?.from ?? 0
        let to = part?.to ?? p.duration
        if p.isPlaying {
            position = min(limit, from + (to - from) * p.currentTime / max(p.duration, 0.001))
            onProgress?()
            if position >= limit { finish() }
        } else if to - position > 1, p.currentTime > 0 {
            pause()
        } else {
            position = min(limit, to)
            onProgress?()
            if let current, parts.indices.contains(current + 1), position < limit - 0.001 {
                startPart()
            } else {
                finish()
            }
        }
    }
    private func finish() {
        pause()
        position = 0
        onEnd?()
    }
}
extension Store {
    func selectVoice(_ voice: Narrator) {
        audio.pause()
        guard d.voice != voice.id else { return }
        let previous = Narrator(d.voice)
        func retime(_ letter: Letter, _ value: Double) -> Double {
            let old = previous.timed(letter)
            let new = voice.timed(letter)
            let i = old.index(value)
            let fraction = min(1, max(0, (value - old.start(i)) / max(0.001, old.start(i + 1) - old.start(i))))
            return new.start(i) + fraction * (new.start(i + 1) - new.start(i))
        }
        for (id, p) in d.progress { if let o = find(id), o.audio != nil { d.progress[id] = retime(o, p) } }
        d.voice = voice.id
        audio.configure(d)
        if let item = audio.item {
            audio.load(item, full: audio.full, start: retime(item, audio.position), prime: false)
        }
        flush()
    }
    func soundToggle() {
        d.ambient.toggle()
        audio.configure(d)
        audio.soundscape()
    }
    func sample(_ o: Letter) {
        if audio.item?.id == o.id && !audio.full {
            audio.toggle()
            return
        }
        audio.configure(d)
        audio.load(o, full: false, start: 0)
        audio.play()
        if o.custom { event("试听片段") }
    }
    func remember() { if audio.full, let id = audio.item?.id { d.progress[id] = audio.position } }
    func pauseAll() {
        remember()
        audio.stop()
        queue = []
        activeList = ""
        single = false
        objectWillChange.send()
    }
    func open(_ id: String, autostart: Bool = true, queued: Bool = false) {
        guard let o = find(id) else { return }
        if !allowed(o) {
            if o.custom { preview(o) } else { pay(.story(id)) }
            return
        }
        if !queued {
            activeList = ""
            queue.removeAll { $0 == id }
            autoCount = 0
        }
        if audio.item?.id == id && audio.full {
            go(.player)
            if autostart && !audio.playing { audio.play() }
            return
        }
        remember()
        audio.pause()
        single = false
        if o.custom && o.audio == nil && page != .making {
            preparePlayer(id, autostart)
        } else {
            playNow(o, autostart)
        }
    }
    func preparePlayer(_ id: String, _ start: Bool) {
        selected = id
        preparingFailed = false
        go(.preparing, replace: page == .player)
        loadTask?.cancel()
        loadTask = Task {
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
            guard page == .preparing, let o = find(id) else { return }
            if failure() {
                preparingFailed = true
                return
            }
            playNow(o, start)
        }
    }
    func playNow(_ o: Letter, _ start: Bool, _ mini: Bool = false) {
        audio.configure(d)
        audio.load(o, full: true, start: d.progress[o.id] ?? 0)
        if !mini { go(.player, replace: page == .preparing || page == .making) }
        if start { audio.play() }
    }
    func togglePlayer() {
        if let o = audio.item, !allowed(o) && audio.full {
            pauseAll()
            tab(.home)
            open(o.id)
            return
        }
        audio.toggle()
        remember()
    }
    func tick() {
        guard let o = audio.item, audio.full, audio.position > 0 else { return }
        if !audio.logged {
            audio.logged = true
            if d.history.isEmpty && d.events["首次播放"] == nil { event("首次播放") }
            d.history.removeAll { $0 == o.id }
            d.history.insert(o.id, at: 0)
            d.history = Array(d.history.prefix(40))
        }
        if Int(audio.position) / 3 != Int(d.progress[o.id] ?? 0) / 3 { remember() }
        if audio.position >= o.length * 0.75 {
            let date = today
            if !d.done.contains(date) {
                d.done.insert(date)
                event("今日打卡")
                tip("今日练习完成 · 连续 \(streak) 天")
            }
            if let h = d.habit, !h.days.contains(date), !expired {
                d.habit?.days.insert(date)
                tip("今日挑战完成 · 累计 \(h.days.count+1) 天")
            }
        }
    }
    func ended() {
        guard let o = audio.item, audio.full else { return }
        d.progress[o.id] = nil
        guard panel.isEmpty, prompt == nil else { return }
        if single {
            audio.play()
            return
        }
        refill()
        if !queue.isEmpty {
            nextTrack()
            return
        }
        guard page == .player else { return }
        if d.autoplay {
            let pool = autoCount >= 10 ? d.history.compactMap(find).filter(allowed) : all.filter(allowed)
            autoCount += 1
            if let next = pool.first(where: { $0.id != o.id && !d.history.contains($0.id) }) {
                open(next.id, queued: true)
                return
            }
            if !pool.isEmpty {
                let n = ((pool.firstIndex(of: o) ?? -1) + 1) % pool.count
                playNow(pool[n], true)
                return
            }
        }
        panel = "end"
    }
    func refill() {
        if queue.isEmpty, let l = d.lists.first(where: { $0.id == activeList }), l.loop {
            queue = l.items.compactMap(find).filter(allowed).map(\.id)
        }
    }
    func nextTrack() {
        refill()
        if !queue.isEmpty {
            let id = queue.removeFirst()
            if page != .player, let o = find(id), allowed(o) {
                remember()
                playNow(o, true, true)
            } else {
                open(id, queued: true)
            }
        } else {
            let arr = all.filter(allowed)
            let i = arr.firstIndex { $0.id == audio.item?.id } ?? -1
            if !arr.isEmpty { open(arr[(i + 1) % arr.count].id, queued: true) }
        }
    }
    func enqueue(_ id: String, _ next: Bool) {
        guard audio.full, let o = find(id) else {
            tip("请先播放一篇故事")
            return
        }
        guard allowed(o) else {
            pay(.queue(id, next))
            return
        }
        if id == audio.item?.id {
            tip("正在播放这篇故事")
            return
        }
        if next {
            queue.removeAll { $0 == id }
            queue.insert(id, at: 0)
        } else if !queue.contains(id) {
            queue.append(id)
        } else {
            tip("已在队列中")
            return
        }
        close()
        tip(next ? "已设为下一首" : "已添加至队尾")
    }
    func share(_ id: String) {
        sharing = id
        panel = "share"
    }
}
struct PlayDisk: View {
    @ObservedObject var sound: Sound
    let id: String
    var body: some View {
        Image(
            systemName: sound.playing && sound.item?.id == id
                ? (sound.preparing ? "waveform" : "pause.fill") : "play.fill"
        ).foregroundStyle(.white).frame(width: 42, height: 42).background(ink, in: Circle())
    }
}
struct MiniPlayer: View {
    @EnvironmentObject var m: Store
    @ObservedObject var sound: Sound
    var body: some View {
        HStack {
            if let o = sound.item {
                Button {
                    m.navigate(.player)
                } label: {
                    HStack {
                        Picture(o.art).frame(width: 45, height: 40).clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading) {
                            Text(o.title).lineLimit(1)
                            Text(clock(sound.position)).font(.caption)
                        }
                        Spacer()
                    }
                }
                icon(sound.playing ? "pause.fill" : "play.fill", "播放或暂停") { m.togglePlayer() }
                icon("xmark", "停止") { m.pauseAll() }
            }
        }.padding(.horizontal, 16).padding(.vertical, 5).background(.thinMaterial)
    }
}
struct Player: View {
    @EnvironmentObject var m: Store
    var body: some View { PlayerBody(s: m.audio) }
}
struct PlayerBody: View {
    @EnvironmentObject var m: Store
    @ObservedObject var s: Sound
    @State var drag: Double?
    var body: some View {
        Screen {
            if let o = s.item {
                Bar("正在收听").overlay(alignment: .trailing) { icon("ellipsis", "故事操作") { m.more(o.id) } }
                VStack(spacing: 6) {
                    Picture(o.art).aspectRatio(1.33, contentMode: .fit)
                    HStack {
                        Image(systemName: "waveform").foregroundStyle(gold)
                        Spacer()
                        Text(book.stories[o.art].english).font(serif(15))
                    }.padding(7)
                }.padding(10).background(paper).shadow(color: ink.opacity(0.18), radius: 13, y: 7).rotationEffect(
                    .degrees(-2)
                ).padding(.horizontal, 18)
                HStack {
                    Text(o.title).font(serif(24))
                    Spacer()
                    Heart(id: o.id)
                }
                HStack {
                    VoiceButton()
                    Spacer()
                    Button("故事全文") { m.panel = "transcript" }
                }
                Text(s.preparing ? "正在为这段来信配音…" : o.lines[o.index(s.position)]).font(serif(17)).lineSpacing(5)
                    .frame(maxWidth: .infinity, minHeight: 70).multilineTextAlignment(.center)
                VStack(spacing: 0) {
                    Slider(
                        value: Binding(get: { drag ?? s.position }, set: { drag = $0 }), in: 0...max(1, s.limit),
                        onEditingChanged: { active in
                            if !active, let v = drag {
                                s.seek(v)
                                m.remember()
                                drag = nil
                            }
                        })
                    HStack {
                        Text(clock(drag ?? s.position)).accessibilityIdentifier("timeElapsed")
                        Spacer()
                        Text(clock(s.limit))
                    }.font(.caption.monospacedDigit())
                    HStack {
                        Button(String(format: "%g×", m.d.rate)) {
                            let r = [0.8, 1, 1.2, 1.5]
                            m.d.rate = r[((r.firstIndex(of: m.d.rate) ?? 0) + 1) % 4]
                            s.configure(m.d)
                            s.seek(s.position)
                        }
                        Spacer()
                        icon("gobackward.10", "后退 10 秒") {
                            s.seek(s.position - 10)
                            m.remember()
                        }
                        Button {
                            m.togglePlayer()
                        } label: {
                            Image(systemName: s.playing ? "pause.fill" : "play.fill").font(.title2)
                                .foregroundStyle(.white).frame(width: 60, height: 60).background(ink, in: Circle())
                        }.accessibilityLabel(s.playing ? "暂停" : "播放")
                        icon("goforward.10", "前进 10 秒") {
                            s.seek(s.position + 10)
                            m.remember()
                        }
                        Spacer()
                        icon("forward.end", "下一首") { m.nextTrack() }
                    }
                }
                HStack {
                    icon(m.d.ambient ? "speaker.wave.2" : "speaker.slash", "环境音") { m.soundToggle() }
                    Spacer()
                    icon(m.single ? "repeat.1.circle.fill" : "repeat.1", "单曲循环") { m.single.toggle() }
                    Spacer()
                    icon("list.bullet", "播放队列") { m.panel = "queue" }
                    Spacer()
                    icon("square.and.arrow.up", "分享") { m.share(o.id) }
                }
                Toggle("自动续播", isOn: $m.d.autoplay)
                row("声音与姓名读音", "waveform") {
                    s.pause()
                    m.go(.voiceRoom)
                }
                if o.custom { row("改写来信", "pencil") { m.editStory(o.id) } }
            } else {
                Bar("正在收听")
                Text("请重新选择一篇故事。")
            }
        }
    }
}
