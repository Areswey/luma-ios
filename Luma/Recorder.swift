import AVFoundation
import Combine
import SwiftUI

struct VoiceButton: View {
    @EnvironmentObject var m: Store
    var body: some View {
        let voice = Narrator(m.d.voice)
        Button {
            m.audio.pause()
            m.panel = "voices"
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "waveform").foregroundStyle(gold)
                Text(m.page == .welcome ? "换音色" : "音色 · " + voice.name).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                if m.page != .welcome { Image(systemName: "chevron.down").font(.caption2) }
            }.padding(.horizontal, 10).frame(height: 37).background(.white.opacity(0.65), in: Capsule()).overlay(
                Capsule().stroke(ink.opacity(0.11))
            ).frame(minHeight: 44)
        }.accessibilityLabel("切换音色").accessibilityValue(voice.name)
    }
}
struct VoicePicker: View {
    @EnvironmentObject var m: Store
    @StateObject var sample = Sound()
    var body: some View {
        Banner(0, "谁来读这封信？", "A voice for your letters")
        Text("“" + Narrator.example + "”").font(serif(18)).lineSpacing(5)
        VoiceOptions(sample: sample)
        Text("点选音色即可试听。之后的故事和来信都会用这个声音朗读。").dim()
        primary("完成") { m.close() }
    }
}
struct VoiceOptions: View {
    @EnvironmentObject var m: Store
    @ObservedObject var sample: Sound
    var beforePlay: () -> Void = {}
    var body: some View {
        VStack(spacing: 9) {
            ForEach(Narrator.allCases) { v in
                let chosen = m.d.voice == v.id
                let active = sample.playing && sample.voice == v
                Button {
                    beforePlay()
                    if active {
                        sample.stop()
                        return
                    }
                    m.selectVoice(v)
                    sample.ambient = false
                    sample.voice = v
                    sample.error = { message in m.tip(message) }
                    let line = Letter(id: "9", title: v.name, lines: [Narrator.example], art: 0, audio: 9)
                    sample.load(line, full: true, start: 0)
                    sample.play()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: v.icon).font(.title3).frame(width: 38, height: 38).foregroundStyle(
                            chosen ? .white : gold
                        ).background(chosen ? .white.opacity(0.14) : paper, in: Circle())
                        Text(v.name).font(serif(19))
                        Text(v.style).font(.subheadline).opacity(0.83)
                        Spacer()
                        if chosen { Image(systemName: "checkmark").font(.caption) }
                        Image(systemName: active ? "stop.fill" : "play.fill").font(.subheadline).frame(
                            width: 29, height: 29)
                    }.padding(.horizontal, 14).padding(.vertical, 10).foregroundStyle(chosen ? Color.white : ink)
                        .background(
                            chosen ? ink : Color.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 18))
                }.accessibilityLabel("试听" + v.name).accessibilityValue(
                    active ? (sample.position > 0 ? "正在试听" : "正在加载") : (chosen ? "已选择" : v.style))
            }
        }.onDisappear { sample.stop() }
    }
}
@MainActor final class Mic: ObservableObject {
    @Published var elapsed = 0.0
    @Published var recording = false
    @Published var waiting = false
    @Published var error = ""
    @Published var start = 0.0
    @Published var end = 0.0
    var recorder: AVAudioRecorder?, player: AVAudioPlayer?
    var task: Task<Void, Never>?
    var file = ""
    func stop() {
        task?.cancel()
        if let r = recorder {
            elapsed = max(elapsed, r.currentTime)
            r.stop()
            recorder = nil
            recording = false
            end = (try? AVAudioPlayer(contentsOf: r.url).duration) ?? elapsed
            elapsed = end
            start = 0
            Task { try? await AudioRoute.shared.activate() }
        }
        player?.stop()
    }
    func discard() {
        if !file.isEmpty {
            try? FileManager.default.removeItem(at: asset(file))
            file = ""
        }
    }
    func begin(_ limit: Double) {
        waiting = true
        task = Task {
            let ok = await AVAudioApplication.requestRecordPermission()
            if Task.isCancelled { return }
            guard ok else {
                waiting = false
                error = "麦克风未授权。可以直接输入文字，或在系统设置中开启。"
                return
            }
            player?.stop()
            discard()
            do {
                try await AudioRoute.shared.activate(recording: true)
                waiting = false
                guard !Task.isCancelled else {
                    try? await AudioRoute.shared.activate()
                    return
                }
                file = UUID().uuidString + ".m4a"
                let r = try AVAudioRecorder(
                    url: asset(file),
                    settings: [
                        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1,
                        AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
                    ])
                guard r.record() else {
                    try? await AudioRoute.shared.activate()
                    error = "无法开始录制"
                    return
                }
                recorder = r
                error = ""
                elapsed = 0
                recording = true
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
                    elapsed = r.currentTime
                    if elapsed >= limit {
                        stop()
                        return
                    }
                }
            } catch {
                waiting = false
                try? await AudioRoute.shared.activate()
                self.error = "录制失败，请检查麦克风是否可用"
            }
        }
    }
    func listen(_ clip: Clip) {
        stop()
        do {
            let p = try AVAudioPlayer(contentsOf: asset(clip.file))
            p.currentTime = clip.start
            player = p
            if !p.play() {
                error = "暂时无法播放样本"
                return
            }
            task = Task {
                do { try await Task.sleep(for: .seconds(clip.end - clip.start)) } catch { return }
                p.stop()
            }
        } catch { self.error = "暂时无法播放样本" }
    }
}
struct VoiceRoom: View {
    @StateObject var sample = Sound()
    @StateObject var mic = Mic()
    @EnvironmentObject var m: Store
    var body: some View {
        Bar("声音与姓名读音")
        Banner(1, "选一个声音，读给你听", "A voice for your letters")
        VoiceOptions(sample: sample) { mic.stop() }
        Text("点选即可试听。内置故事可离线收听，定制来信使用 Mac 本地配音。录音仅供回听，不训练或克隆声音。").dim()
        ForEach(["voice", "name"], id: \.self) { k in
            VStack {
                row(k == "name" ? "录制姓名读音" : "录制我的声音", "mic", m.d.clips[k]?.name ?? "未录制") {
                    mic.stop()
                    sample.stop()
                    m.record(k)
                }
                if let c = m.d.clips[k] {
                    HStack {
                        Button("回听样本") {
                            sample.stop()
                            mic.listen(c)
                        }
                        Spacer()
                        Button("移除样本", role: .destructive) {
                            m.ask("移除试听样本？", "将从本机资料中移除录音。", "移除") {
                                if m.commit({ $0.clips[k] = nil }) {
                                    mic.stop()
                                    try? FileManager.default.removeItem(at: asset(c.file))
                                }
                            }
                        }
                    }
                }
            }.tile()
        }
        Text(mic.error).foregroundStyle(.red).onDisappear { mic.stop() }
    }
}
struct RecorderView: View {
    @EnvironmentObject var m: Store
    @StateObject var mic = Mic()
    @State var name = ""
    @State var text = ""
    var transcribe: Bool { ["journal", "answer"].contains(m.micTarget) }
    var body: some View {
        let limit = transcribe ? 120 : 20
        Text("仅点按录制时请求麦克风，最长 \(limit) 秒。" + (transcribe ? "请听回放并手动校对文字，不上传或自动转写。" : "仅保存本机试听样本。")).dim()
        if m.micTarget == "name" { field("先填写姓名", $name, 16).onAppear { name = m.d.name } }
        Text(String(format: "%.1f 秒", mic.elapsed)).font(.title.monospacedDigit())
        primary(mic.recording ? "停止" : "录制", mic.recording ? "stop.fill" : "mic") {
            if mic.recording {
                mic.stop()
            } else if m.micTarget == "name" && name.clean.isEmpty {
                m.tip("请先填写姓名")
            } else {
                mic.begin(Double(limit))
            }
        }.disabled(mic.waiting)
        if !mic.error.isEmpty { Text(mic.error).foregroundStyle(.red) }
        if !mic.recording && mic.elapsed > 0 {
            Text(String(format: "裁剪范围　%.1f – %.1f 秒", mic.start, mic.end))
            Slider(value: $mic.start, in: 0...mic.elapsed).accessibilityLabel("开始时间")
            Slider(value: $mic.end, in: 0...mic.elapsed).accessibilityLabel("结束时间")
            Button("试听选中片段") { if let c = clip() { mic.listen(c) } }
        }
        if transcribe {
            field("输入听写结果或直接打字", $text, m.micTarget == "journal" ? 24000 : 80, 4)
            primary(m.micTarget == "journal" ? "合并到日记" : "填入本题") {
                if mic.recording || text.clean.isEmpty {
                    m.tip("请先停止录音并填写校对文字")
                    return
                }
                if m.micTarget == "journal" {
                    let merged = [m.journal.body, text.clean].filter { !$0.isEmpty }.joined(separator: "\n")
                    if merged.count > 24000 {
                        m.tip("超过日记字数限制")
                        return
                    }
                    m.journal.body = merged
                    m.journal.reply = ""
                    m.holdEntry()
                } else {
                    m.q.value = text.clean
                    m.holdQuiz()
                }
                m.close()
            }
        } else {
            primary("保存试听样本") {
                guard let c = clip() else { return }
                let key = m.micTarget
                let old = m.d.clips[key]
                if m.commit({ $0.clips[key] = c }) {
                    mic.file = ""
                    if let old { try? FileManager.default.removeItem(at: asset(old.file)) }
                    m.close()
                }
            }
        }
        Button("取消") {
            if text.isEmpty && mic.file.isEmpty {
                m.close()
            } else {
                m.ask("放弃录音与校对文字？", "未保存的内容将被丢弃。", "放弃") { m.close() }
            }
        }.onDisappear {
            mic.stop()
            mic.discard()
        }
    }
    func clip() -> Clip? {
        if m.micTarget == "name" && name.clean.isEmpty {
            m.tip("请先填写姓名")
            return nil
        }
        guard !mic.recording, !mic.file.isEmpty, mic.end > mic.start else {
            m.tip("请先完成录制并检查裁剪范围")
            return nil
        }
        return Clip(file: mic.file, name: name.nonempty ?? "我的声音", start: mic.start, end: mic.end)
    }
}
