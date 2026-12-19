import Combine
import SwiftUI

struct Question: Decodable {
    let key, title, description, prompt: String
    let options: [String]
}
struct Letter: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var title: String
    var english = "", category = "我的来信", wish = ""
    var lines: [String]
    var ambience = "", detail = ""
    var spans: [Double]?
    var seconds: Double = 0
    var art: Int
    var audio: Int?
    var answers: [String: String] = [:]
    var custom: Bool { Int(id) == nil }
    var length: Double { seconds > 0 ? seconds : weights.reduce(0, +) }
    var weights: [Double] { spans ?? lines.map { max(2, Double($0.count) * 0.385 + 0.6) } }
    func start(_ i: Int) -> Double { length * weights.prefix(i).reduce(0, +) / max(1, weights.reduce(0, +)) }
    func index(_ t: Double) -> Int { lines.indices.last { start($0) <= t } ?? 0 }
}
struct Catalog: Decodable {
    let questions, portrait: [Question]
    let stories: [Letter]
    let notes, moments, demo: [String]
    let duration: Double
    static let shared = try! JSONDecoder().decode(
        Catalog.self, from: Data(contentsOf: Bundle.main.url(forResource: "Letters", withExtension: "json")!))
}
let book = Catalog.shared
struct Quiz: Codable {
    var art = 0, index = 0
    var portrait = false, extended = false
    var answers: [String: String] = [:]
    var started = Date()
    var reminded = 0
    var questions: [Question] { portrait ? book.portrait : Array(book.questions.prefix(extended ? 19 : 6)) }
    var current: Question { questions[index] }
    var value: String {
        get { answers[current.key] ?? "" }
        set { answers[current.key] = newValue }
    }
}
struct Person: Codable, Identifiable { var id = UUID().uuidString, name = "", note = "" }
struct Playlist: Codable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var items: [String] = []
    var loop = false
}
struct Plan: Codable {
    var option: String, source: String, end: Date
    var cancelled = false
}
struct Habit: Codable {
    var start: Date, target: String, time: String
    var days: Set<String> = []
}
struct Journal: Codable, Identifiable, Equatable {
    var id = UUID().uuidString, date = Date(), body = "", mood = "平静"
    var personal = false, guided = false, step = 0, last = "", reply = ""
}
struct Memory: Codable, Identifiable {
    var id = UUID().uuidString, date = Date(), achieved = false, title = "", note = "", photo = "v0", wish = ""
}
struct Board: Codable, Identifiable, Equatable {
    var id = UUID().uuidString, title = "", caption = "", note = "", folder = ""
    var photos = ["v0"], stripes = false, paths: [[CGPoint]] = []
}
struct Idea: Codable, Identifiable {
    var id = UUID().uuidString
    var wish: String, title: String, art: Int, tone: Int
}
struct Clip: Codable { var file: String, name: String, start: Double, end: Double }
struct LibraryData: Codable {
    var signed = false, invited = false, team = false, linked = false
    var name = "", avatar = "", art = 0, first = "", payDraft = ""
    var quiz: Quiz?, plan: Plan?, habit: Habit?, draft: Journal?
    var answers: [String: String] = [:], people: [Person] = []
    var wishes: [String] = [], artByWish: [String: Int] = [:], letters: [Letter] = []
    var titleSets: [[Idea]] = [], quota: [String: Int] = [:]
    var likes: [String] = [], history: [String] = [], progress: [String: Double] = [:]
    var lists: [Playlist] = [], done: Set<String> = []
    var journal: [Journal] = [], memories: [Memory] = []
    var boards: [Board] = [], drafts: [Board] = [], folders: [String] = []
    var noteIndex = 0, noteDay = "", hearts: [String] = []
    var voice = "柔和", rate = 1.0, ambient = true, autoplay = false
    var clips: [String: Clip] = [:], recall = "", language = "跟随系统", remind = "07:30"
    var created = Date(), nextReview: Date?, nextLink: Date?, declined: Date?
    var quizNotices = false, offerNotice = false, notified = "", opens = 0
    var rated = false, opinion = "", rating = "", events: [String: Int] = [:]
    var offset = 0, failNext = false
}
enum Page: Hashable {
    case welcome, questions, making, preview, pay, home, library, cards, vision, profile, player, preparing,
        challenge, journal, writing, wishes, list, create, wishHistory, streaks, reminder, archive, board, records,
        voiceRoom, report
    var main: Bool { ![Page.welcome, .questions, .making, .preview, .pay, .preparing].contains(self) }
}
enum Destination: Equatable {
    case membership, first
    case story(String)
    case edit(String)
    case queue(String, Bool)
    case playlist(Bool)
    case wish(String)
    case challenge, create
}
struct Prompt: Identifiable {
    let id = UUID()
    var title: String, message: String, action: String, confirm: () -> Void
}
extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func short(_ n: Int) -> String { count > n ? String(prefix(n)) + "…" : self }
    var nonempty: String? { clean.isEmpty ? nil : clean }
}
extension Array where Element == String {
    mutating func flip(_ s: String) { if contains(s) { removeAll { $0 == s } } else { insert(s, at: 0) } }
}
func day(_ d: Date) -> String {
    let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}
func plus(_ d: Date, _ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: d)! }
func days(_ from: Date, _ to: Date) -> Int {
    let c = Calendar.current
    return c.dateComponents([.day], from: c.startOfDay(for: from), to: c.startOfDay(for: to)).day ?? 0
}
func clock(_ time: Double) -> String { String(format: "%d:%02d", Int(time) / 60, Int(time) % 60) }
let plans = ["周付", "年付", "月付"]
func price(_ p: String) -> String { p == "年付" ? "¥198 / 年" : p == "月付" ? "¥28 / 月" : "¥48 / 周" }
let files: URL = {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    #if DEBUG
        if let value = ProcessInfo.processInfo.environment["LUMA_TEST_PROFILE"], let id = UUID(uuidString: value) {
            return FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
        }
    #endif
    return base.appendingPathComponent("Luma", isDirectory: true)
}()
func asset(_ name: String) -> URL { files.appendingPathComponent(name) }

@MainActor final class Store: ObservableObject {
    @Published var d = LibraryData() { didSet { scheduleSave() } }
    @Published var route: [Page] = [.welcome]
    @Published var panel = ""
    @Published var toast = ""
    @Published var prompt: Prompt?
    @Published var guest: LibraryData?
    @Published var scene = 0
    @Published var q = Quiz()
    @Published var editing = false
    @Published var previewID = ""
    @Published var choice = "年付"
    @Published var payTarget: Destination = .membership
    @Published var selectingPlan = false
    @Published var preparingFailed = false
    @Published var busy = false
    @Published var filter = "全部"
    @Published var query = ""
    @Published var topic = ""
    @Published var listID = ""
    @Published var focusWish = ""
    @Published var idea: Idea?
    @Published var selected = ""
    @Published var personID = ""
    @Published var listItem = ""
    @Published var currentFolder = ""
    @Published var journal = Journal()
    @Published var initialJournal = Journal()
    @Published var board = Board()
    @Published var initialBoard = Board()
    @Published var memory = Memory()
    @Published var achieved = false
    @Published var picture = ""
    @Published var sharing = ""
    @Published var quote = ""
    @Published var pending: Page?
    @Published var micTarget = ""
    @Published var rounds = 0
    @Published var audio = Sound()
    @Published var queue: [String] = []
    @Published var activeList = ""
    @Published var single = false
    var loadTask: Task<Void, Never>?, homeTask: Task<Void, Never>?, writeTask: Task<Void, Never>?,
        toastTask: Task<Void, Never>?
    var autoCount = 0
    var canSave = true
    var page: Page { route.last ?? .welcome }
    var demo: Bool { guest != nil }
    var now: Date { plus(Date(), d.offset) }
    var today: String { day(now) }
    var plusOn: Bool {
        guard let p = d.plan else { return false }
        return p.source == "示例" || today < day(p.end)
    }
    var all: [Letter] { (d.letters + book.stories).map(Narrator(d.voice).timed) }
    var firstLetter: Letter? { find(previewID) }
    var list: Playlist? { d.lists.first { $0.id == listID } }
    func find(_ id: String) -> Letter? { all.first { $0.id == id } }
    func allowed(_ o: Letter) -> Bool { plusOn || (Int(o.id) ?? 100) < 4 || (o.id == "5" && d.invited) }
    var resume: [Letter] {
        d.history.compactMap(find).filter { o in
            let p = d.progress[o.id] ?? 0
            return allowed(o) && p >= 5 && (o.length * 1000).rounded() - (p * 1000).rounded() > 15000
        }
    }
    var remaining: Int { max(0, 12 - (d.quota[today] ?? 0)) }
    var streak: Int {
        var i = d.done.contains(today) ? 0 : 1
        let start = i
        while d.done.contains(day(plus(now, -i))) { i += 1 }
        return i - start
    }
    init() {
        do {
            try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: asset("Profile.json").path) {
                d = try JSONDecoder().decode(LibraryData.self, from: Data(contentsOf: asset("Profile.json")))
            }
        } catch {
            canSave = false
            toast = "读取资料失败，已暂停覆盖本机记录"
        }
        scene = d.art
        previewID = d.first
        d.opens += 1
        if d.signed {
            route = [.home]
        } else if d.quiz == nil && firstLetter != nil {
            route = [.welcome, .preview]
            if !d.payDraft.isEmpty {
                choice = d.payDraft
                payTarget = .first
                route.append(.pay)
            }
        } else {
            event("打开欢迎页")
        }
        audio.onEnd = { [weak self] in self?.ended() }
        audio.onProgress = { [weak self] in self?.tick() }
        audio.error = { [weak self] s in self?.tip(s) }
        checkReturn()
        scheduleSave()
    }
    func scheduleSave() {
        writeTask?.cancel()
        guard !demo && canSave else { return }
        writeTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            self?.flush()
        }
    }
    @discardableResult func flush() -> Bool {
        if demo { return true }
        guard canSave else { return false }
        do {
            try JSONEncoder().encode(d).write(
                to: asset("Profile.json"), options: [.atomic, .completeFileProtectionUnlessOpen])
            return true
        } catch {
            tip("保存失败，请检查设备可用空间")
            return false
        }
    }
    func commit(_ change: (inout LibraryData) -> Void) -> Bool {
        let old = d
        var updated = d
        change(&updated)
        d = updated
        if flush() { return true }
        d = old
        return false
    }
    func event(_ k: String) { d.events[k, default: 0] += 1 }
    func tip(_ s: String) {
        toastTask?.cancel()
        toast = s
        toastTask = Task {
            do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
            toast = ""
        }
    }
    func ask(_ title: String, _ message: String, _ action: String = "确认", _ work: @escaping () -> Void) {
        prompt = Prompt(title: title, message: message, action: action, confirm: work)
    }
    func close() {
        if !panel.isEmpty { panel = "" }
        if prompt != nil { prompt = nil }
    }
    func go(_ p: Page, replace: Bool = false) {
        close()
        if replace && route.count > 1 { route.removeLast() }
        if page != p { route.append(p) }
    }
    func tab(_ p: Page) {
        close()
        route = [p]
        if p == .library {
            query = ""
            filter = "全部"
        }
    }
    func back() {
        close()
        if route.count > 1 { route.removeLast() } else { tab(d.signed ? .home : .welcome) }
    }
    func navigate(_ p: Page? = nil) {
        if page == .writing && !savedEntry {
            holdEntry()
            flush()
        }
        if page == .board && board != initialBoard {
            pending = p
            panel = "leaveBoard"
            return
        }
        if page == .writing && journal != initialJournal && d.journal.contains(where: { $0.id == journal.id }) {
            pending = p
            panel = "leaveJournal"
            return
        }
        if let p {
            if p == .player { go(.player) } else if p == .pay { pay(.membership) } else { tab(p) }
        } else {
            back()
        }
    }
    func leave() {
        let target = pending
        pending = nil
        close()
        if let target {
            if target == .player { go(.player) } else if target == .pay { pay(.membership) } else { tab(target) }
        } else {
            back()
        }
    }
    func resetUI() {
        audio.stop()
        queue = []
        single = false
        activeList = ""
        filter = "全部"
        query = ""
        currentFolder = ""
        scene = d.art
        previewID = d.first
        choice = "年付"
        editing = false
        loadTask?.cancel()
        busy = false
        close()
    }
    func enterDemo() {
        guard !demo else { return }
        flush()
        guest = d
        let voice = d.voice
        d = LibraryData()
        d.voice = voice
        resetUI()
        d.name = "星禾"
        d.signed = true
        d.opens = 1
        let w = "在海边开一家独立书店"
        d.wishes = [w]
        d.plan = Plan(option: "年付", source: "示例", end: now)
        let o = Letter(title: w, wish: w, lines: book.demo, seconds: book.duration, art: 0, audio: 8)
        d.letters = [o]
        d.first = o.id
        previewID = o.id
        d.boards = [
            Board(title: "海边的新生活", note: "想让海风吹进我的书店。"),
            Board(title: "想和你一起去的地方", note: "漫长的夏天，一次没有行程表的旅行。", photos: ["v2"]),
        ]
        tab(.home)
    }
    func exitDemo() {
        guard let original = guest else { return }
        d = original
        guest = nil
        resetUI()
        tab(d.signed ? .home : .welcome)
    }
    func reset() {
        guard !demo else { return }
        do {
            resetUI()
            for url in try FileManager.default.contentsOfDirectory(at: files, includingPropertiesForKeys: nil) {
                try FileManager.default.removeItem(at: url)
            }
            canSave = true
            d = LibraryData()
            resetUI()
            tab(.welcome)
            event("打开欢迎页")
        } catch { tip("清除未完成，请重试") }
    }
}
