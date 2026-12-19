import SwiftUI

let ink = Color(red: 0.115, green: 0.24, blue: 0.29)
let muted = Color(red: 0.29, green: 0.39, blue: 0.42)
let gold = Color(red: 0.57, green: 0.31, blue: 0.10)
let paper = Color(red: 0.99, green: 0.98, blue: 0.955)
let sky = Color(red: 0.87, green: 0.92, blue: 0.93)
let backdrop = LinearGradient(colors: [sky, paper], startPoint: .top, endPoint: .bottom)
let tabs: [Page] = [.home, .library, .cards, .vision, .profile]
let names = ["今日", "故事馆", "寄语", "愿景", "我的"]
let icons = ["house", "book", "rectangle.portrait.on.rectangle.portrait", "photo", "person"]
let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 2)
func serif(_ size: CGFloat) -> Font { .system(size: size, design: .serif) }

extension View {
    func tile(_ c: Color = .white.opacity(0.78)) -> some View {
        self.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(
            c, in: RoundedRectangle(cornerRadius: 21))
    }
    func dim() -> some View { font(.subheadline).foregroundStyle(muted).lineSpacing(4) }
    func entry() -> some View {
        padding(14).background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 15)).overlay(
            RoundedRectangle(cornerRadius: 15).stroke(ink.opacity(0.15)))
    }
    func largeTitle() -> some View { font(serif(27)).lineSpacing(5).fixedSize(horizontal: false, vertical: true) }
    func toast(_ m: Store, root: Bool = false) -> some View {
        self.overlay(alignment: .top) {
            if !m.toast.isEmpty {
                Text(m.toast).font(.subheadline).foregroundStyle(.white).padding(13).background(ink, in: Capsule())
                    .padding(8).allowsHitTesting(false)
            }
        }
        .alert(
            m.prompt?.title ?? "",
            isPresented: Binding(
                get: { m.prompt != nil && (!root || m.panel.isEmpty) },
                set: { visible in
                    if !visible, let id = m.prompt?.id {
                        Task { @MainActor in if m.prompt?.id == id { m.prompt = nil } }
                    }
                }),
            presenting: m.prompt
        ) { a in
            Button(a.action, role: .destructive) { Task { @MainActor in a.confirm() } }
            Button("取消", role: .cancel) {}
        } message: {
            Text($0.message)
        }
    }
}
struct Filled: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.headline).frame(maxWidth: .infinity, minHeight: 55).foregroundStyle(.white)
            .background(ink, in: Capsule()).shadow(color: ink.opacity(0.15), radius: 9, y: 5).scaleEffect(
                c.isPressed ? 0.97 : 1)
    }
}
func primary(_ text: String, _ icon: String = "", _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack {
            Text(text)
            if !icon.isEmpty { Image(systemName: icon) }
        }
    }.buttonStyle(Filled()).accessibilityLabel(text)
}
func pill(_ text: String, _ on: Bool = false, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(text).font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(minHeight: 42)
            .foregroundStyle(on ? Color.white : ink).background(on ? ink : ink.opacity(0.065), in: Capsule())
    }
}
func icon(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: symbol).font(.system(size: 18)).frame(width: 43, height: 44).contentShape(Rectangle())
    }.accessibilityLabel(label)
}
func row(_ label: String, _ sf: String, _ note: String = "", _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 12) {
            Image(systemName: sf).frame(width: 23).foregroundStyle(muted)
            VStack(alignment: .leading, spacing: 5) {
                Text(label)
                if !note.isEmpty { Text(note).dim() }
            }
            Spacer(minLength: 2)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(muted)
        }.multilineTextAlignment(.leading).padding(.vertical, 9).frame(minHeight: 49).contentShape(Rectangle())
    }.accessibilityLabel(label).accessibilityValue(note)
}
func heading(_ text: String, _ note: String = "") -> some View {
    VStack(alignment: .leading, spacing: 7) {
        Text(text).largeTitle()
        if !note.isEmpty { Text(note).dim() }
    }
}
func field(_ title: String, _ binding: Binding<String>, _ limit: Int = 80, _ lines: Int = 1) -> some View {
    TextField(title, text: binding, axis: lines > 1 ? .vertical : .horizontal).lineLimit(
        lines...max(lines, lines * 3)
    ).entry()
        .onChange(of: binding.wrappedValue) { _, v in
            if v.count > limit { binding.wrappedValue = String(v.prefix(limit)) }
        }
        .accessibilityLabel(title)
}
struct Flow: Layout {
    func place(_ width: CGFloat, _ views: Subviews) -> ([CGPoint], CGFloat) {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var h: CGFloat = 0
        var points = [CGPoint]()
        for v in views {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width {
                x = 0
                y += h + 8
                h = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += s.width + 8
            h = max(h, s.height)
        }
        return (points, y + h)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 320
        return CGSize(width: w, height: place(w, subviews).1)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(bounds.width, subviews).0) {
            v.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }
}
struct Logo: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "sun.horizon").font(.title2).foregroundStyle(gold)
            Text("Luma").font(serif(30).weight(.medium)).tracking(-1.1)
        }
    }
}
func photo(_ key: String) -> UIImage {
    if key.hasPrefix("v"), key.count == 2, let path = Bundle.main.path(forResource: key, ofType: "webp") {
        return UIImage(contentsOfFile: path) ?? UIImage()
    }
    return UIImage(contentsOfFile: asset(key).path) ?? UIImage()
}
struct Picture: View {
    var key: String
    init(_ key: String) { self.key = key }
    init(_ n: Int) { self.key = "v\(n%4)" }
    var body: some View {
        GeometryReader { g in
            Image(uiImage: photo(key)).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height)
                .clipped().contentShape(Rectangle())
        }.contentShape(Rectangle())
    }
}
struct Stamp: View {
    var body: some View {
        HStack(spacing: -8) {
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in
                    Image(systemName: "waveform.path").resizable().frame(width: 58, height: 9)
                }
            }
            VStack(spacing: 2) {
                Text("LUMA POST").font(.system(size: 7))
                Image(systemName: "sun.horizon")
                Text("• 01 •").font(.system(size: 7))
            }.frame(width: 61, height: 61).overlay(Circle().stroke()).padding(4).overlay(Circle().stroke())
        }.rotationEffect(.degrees(-12)).foregroundStyle(.white.opacity(0.72))
    }
}
struct Banner: View {
    let n: Int, title: String, sub: String
    init(_ n: Int, _ t: String = "", _ s: String = "") {
        self.n = n
        title = t
        sub = s
    }
    var body: some View {
        Picture(n).frame(height: title.isEmpty ? 120 : 145)
            .overlay(
                LinearGradient(
                    colors: [.clear, .black.opacity(title.isEmpty ? 0.1 : 0.60)], startPoint: .top,
                    endPoint: .bottom)
            )
            .overlay(alignment: .topTrailing) { Stamp().padding(10) }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(serif(22))
                    Text(sub).font(.footnote)
                }.foregroundStyle(.white).padding(16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}
struct Bar: View {
    @EnvironmentObject var m: Store
    let title: String
    var custom: (() -> Void)?
    init(_ title: String, _ custom: (() -> Void)? = nil) {
        self.title = title
        self.custom = custom
    }
    var body: some View {
        HStack {
            icon("chevron.left", "返回") { if let custom { custom() } else { m.navigate() } }
            Spacer()
        }.overlay { Text(title).font(.headline).lineLimit(1).padding(.horizontal, 46).allowsHitTesting(false) }
            .zIndex(2)
    }
}
struct Screen<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18, content: content).frame(
                maxWidth: .infinity, alignment: .leading
            ).padding(.horizontal, 20).padding(.vertical, 16).padding(.bottom, 20)
        }.scrollDismissesKeyboard(.interactively)
    }
}
struct MainContent: View {
    @EnvironmentObject var m: Store
    @ViewBuilder var body: some View {
        switch m.page {
        case .welcome: Welcome()
        case .questions: Questions()
        case .preview: PreviewLetter()
        case .pay: Paywall()
        case .making, .preparing: ProgressScreen()
        case .home: Today()
        case .library: Library()
        case .wishes, .wishHistory, .create, .list: LibraryDetail()
        case .player: Player()
        case .cards: Notes()
        case .challenge, .reminder, .streaks: Practice()
        case .writing, .journal: Diary()
        case .vision, .board: Vision()
        case .profile, .archive, .records, .voiceRoom, .report: Profile()
        }
    }
}
struct Root: View {
    @EnvironmentObject var m: Store
    @Environment(\.scenePhase) private var phase
    var body: some View {
        VStack(spacing: 0) {
            if m.page.main && m.page != .board && m.page != .writing && m.page != .player {
                HStack {
                    Button {
                        m.navigate(.home)
                    } label: {
                        Logo()
                    }
                    Spacer()
                    if m.demo { Button("退出示例") { m.exitDemo() }.font(.caption) }
                    Button {
                        m.navigate(.pay)
                    } label: {
                        Label(m.plusOn ? "Plus" : "体验 Plus", systemImage: "sparkles").font(.subheadline)
                            .foregroundStyle(gold)
                    }
                }.padding(.horizontal, 20).padding(.vertical, 11)
                Divider()
            }
            MainContent().id(m.page).frame(maxWidth: .infinity, maxHeight: .infinity)
            if m.page.main {
                if m.page != .player && m.audio.full && m.audio.item != nil { MiniPlayer(sound: m.audio) }
                HStack(spacing: 0) {
                    ForEach(tabs.indices, id: \.self) { i in
                        let active = m.route.first == tabs[i]
                        Button {
                            m.navigate(tabs[i])
                        } label: {
                            VStack(spacing: 6) {
                                Capsule().fill(active ? gold : .clear).frame(width: 24, height: 2)
                                Image(systemName: icons[i] + (active ? ".fill" : "")).font(.system(size: 18))
                                Text(names[i]).font(.caption.weight(active ? .semibold : .regular))
                            }.frame(maxWidth: .infinity).contentShape(Rectangle())
                        }
                        .foregroundStyle(active ? ink : muted).accessibilityLabel(names[i]).accessibilityIdentifier(
                            "tab\(i)")
                    }
                }.padding(.bottom, 3).background(.ultraThinMaterial).overlay(alignment: .top) { Divider() }
            }
        }.background(backdrop.ignoresSafeArea()).buttonStyle(.plain).foregroundStyle(ink).tint(ink)
            .accessibilityHidden(!m.panel.isEmpty)
            .toast(m, root: true).preferredColorScheme(.light)
            .sheet(
                isPresented: Binding(
                    get: { !m.panel.isEmpty },
                    set: { visible in
                        if !visible && !m.panel.isEmpty {
                            let previous = m.panel
                            Task { @MainActor in if previous == m.panel { m.close() } }
                        }
                    })
            ) {
                Panel().environmentObject(m).preferredColorScheme(.light)
            }
            .onChange(of: m.page, initial: true) { _, p in
                m.homeTask?.cancel()
                if p == .home { m.onHome() }
            }
            .onChange(of: phase) { _, p in
                if p == .active {
                    m.checkReturn()
                    if m.page == .home { m.onHome() }
                } else {
                    m.remember()
                    m.flush()
                }
            }
    }
}
@main struct LumaApp: App {
    @StateObject var store = Store()
    var body: some Scene {
        WindowGroup { Root().environmentObject(store).environment(\.locale, Locale(identifier: "zh_CN")) }
    }
}
