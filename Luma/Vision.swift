import PhotosUI
import SwiftUI

extension Store {
    func newBoard(_ b: Board? = nil) {
        board = b ?? Board(folder: currentFolder, photos: ["v\(d.art)"])
        initialBoard = board
        pending = nil
        picture = ""
        go(.board)
    }
    func saveBoard(_ draft: Bool) {
        var b = board
        b.title = b.title.clean
        if !draft && b.title.isEmpty {
            tip("先写下标题")
            return
        }
        if commit({ data in
            data.drafts.removeAll { $0.id == b.id }
            if draft {
                data.drafts.insert(b, at: 0)
            } else if let i = data.boards.firstIndex(where: { $0.id == b.id }) {
                data.boards[i] = b
            } else {
                data.boards.insert(b, at: 0)
            }
        }) {
            if !draft { currentFolder = b.folder }
            leave()
            tip(draft ? "已存为草稿" : "愿景已保存")
        }
    }
    func addImages(_ photos: [String]) {
        if let i = Int(picture), board.photos.indices.contains(i) {
            board.photos.replaceSubrange(i...i, with: photos)
        } else {
            board.photos += photos
        }
        picture = ""
    }
    func newMemory(_ w: String = "") {
        if !w.isEmpty { achieved = true }
        memory = Memory(date: now, achieved: achieved, title: w, photo: "v\(art(w))", wish: w)
        panel = "memory"
    }
    func storeMemory(_ retireActive: Bool) {
        let a = memory
        let old = d
        if a.title.clean.isEmpty {
            tip("请填写标题")
            return
        }
        if let i = d.memories.firstIndex(where: { $0.id == a.id }) {
            d.memories[i] = a
        } else {
            d.memories.insert(a, at: 0)
        }
        if retireActive { retire(a.wish) }
        guard flush() else {
            d = old
            return
        }
        close()
        if page != .archive { go(.archive, replace: retireActive && page == .wishHistory) }
    }
}
struct CameraPicker: UIViewControllerRepresentable {
    var done: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var done: (UIImage?) -> Void
        init(_ done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) { done(info[.originalImage] as? UIImage) }
    }
}
struct PhotoInput: View {
    @EnvironmentObject var m: Store
    @State var picked: [PhotosPickerItem] = []
    @State var camera = false
    let maxCount: Int
    var apply: ([String]) -> Void
    var body: some View {
        Flow {
            PhotosPicker(
                selection: $picked, maxSelectionCount: maxCount, selectionBehavior: .ordered, matching: .images
            ) { Label("相册", systemImage: "photo").padding(12).background(sky, in: Capsule()) }
            Button {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    camera = true
                } else {
                    m.tip("当前设备没有可用相机，请从相册选择")
                }
            } label: {
                Label("拍照", systemImage: "camera").padding(12).background(sky, in: Capsule())
            }
        }
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { image in
                camera = false
                if let image, let name = save(image) { apply([name]) }
            }
        }
        .task(id: picked) {
            guard !picked.isEmpty else { return }
            var keys = [String]()
            for item in picked {
                if let bytes = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: bytes),
                    let key = save(image)
                {
                    keys.append(key)
                }
                if Task.isCancelled { return }
            }
            if !keys.isEmpty { apply(keys) } else { m.tip("无法读取这张图片，请重新选择") }
            picked = []
        }
    }
    func save(_ image: UIImage) -> String? {
        let scale = min(1, 1100 / max(image.size.width, image.size.height))
        let name = UUID().uuidString + ".jpg"
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let imageData = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.84) {
            _ in image.draw(in: CGRect(origin: .zero, size: size))
        }
        do {
            try imageData.write(to: asset(name), options: .atomic)
            return name
        } catch {
            m.tip("照片保存失败")
            return nil
        }
    }
}
struct Montage: View {
    let b: Board
    var body: some View {
        GeometryReader { g in
            let c = b.stripes ? b.photos.count : (b.photos.count == 1 ? 1 : 2)
            let rows = Int(ceil(Double(b.photos.count) / Double(c)))
            VStack(spacing: 3) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 3) {
                        ForEach((r * c)..<min(b.photos.count, (r + 1) * c), id: \.self) { i in Picture(b.photos[i])
                        }
                    }
                }
            }.frame(width: g.size.width, height: g.size.height)
            Canvas { ctx, size in
                for line in b.paths {
                    var path = Path()
                    for (i, p) in line.enumerated() {
                        let pt = CGPoint(x: p.x * size.width, y: p.y * size.height)
                        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                    ctx.stroke(
                        path, with: .color(paper),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            }
        }.aspectRatio(1.18, contentMode: .fit)
            .overlay(alignment: .bottomLeading) {
                Text(b.caption).font(serif(23)).foregroundStyle(.white).shadow(radius: 4).padding(15)
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}
struct Vision: View {
    @EnvironmentObject var m: Store
    @State var drawing = false
    @State var stroke = false
    var body: some View {
        Screen { if m.page == .vision { overview } else { editor } }.scrollDisabled(drawing)
    }
    @ViewBuilder var overview: some View {
        HStack {
            heading("愿景板", "把想去的地方，放在眼前。")
            Spacer()
            icon("plus", "添加愿景") { m.newBoard() }
        }
        Flow {
            ForEach([""] + m.d.folders, id: \.self) { f in
                pill(f.isEmpty ? "全部" : f, f == m.currentFolder) { m.currentFolder = f }
            }
            pill("＋ 集合") {
                m.selected = ""
                m.panel = "folder"
            }
            if !m.currentFolder.isEmpty {
                pill("管理集合") {
                    m.selected = m.currentFolder
                    m.panel = "folder"
                }
            }
            pill("草稿 \(m.d.drafts.count)") { m.panel = "drafts" }
        }
        let pins = m.d.boards.filter { m.currentFolder.isEmpty || $0.folder == m.currentFolder }
        if pins.isEmpty {
            Banner(2, "从一张照片开始", "Vision board")
            primary("添加愿景") { m.newBoard() }
        }
        ForEach(pins) { b in
            Button {
                m.newBoard(b)
            } label: {
                VStack(alignment: .leading, spacing: 9) {
                    Montage(b: b)
                    Text(b.title).font(serif(21))
                    if !b.note.isEmpty { Text(b.note).dim() }
                }
            }.accessibilityLabel(b.title)
        }
    }
    @ViewBuilder var editor: some View {
        Bar("愿景工作台").overlay(alignment: .trailing) { Button("保存") { m.saveBoard(false) } }
        Montage(b: m.board).overlay {
            if drawing {
                GeometryReader { g in
                    Color.clear.contentShape(Rectangle()).gesture(
                        DragGesture(minimumDistance: 0).onChanged { v in
                            let p = CGPoint(x: v.location.x / g.size.width, y: v.location.y / g.size.height)
                            if !stroke {
                                m.board.paths.append([p])
                                stroke = true
                            } else if !m.board.paths.isEmpty {
                                let i = m.board.paths.count - 1
                                m.board.paths[i].append(p)
                            }
                        }.onEnded { _ in stroke = false })
                }
            }
        }
        Flow {
            pill(m.board.stripes ? "切换拼贴" : "切换竖幅") { m.board.stripes.toggle() }
            pill(drawing ? "完成涂鸦" : "自由涂鸦", drawing) { drawing.toggle() }
            pill("撤销一笔") { if !m.board.paths.isEmpty { m.board.paths.removeLast() } }
        }
        Flow {
            ForEach(m.board.photos.indices, id: \.self) { i in
                pill("替换 \(i+1)", m.picture == String(i)) { m.picture = m.picture == String(i) ? "" : String(i) }
            }
            if m.board.photos.count > 1 {
                pill("移除选中图") {
                    if let i = Int(m.picture) {
                        m.board.photos.remove(at: i)
                        m.picture = ""
                    } else {
                        m.tip("请先点一个替换位置")
                    }
                }
            }
        }
        HStack {
            ForEach(0..<4, id: \.self) { i in
                Button {
                    m.addImages(["v\(i)"])
                } label: {
                    Picture(i).frame(height: 58).clipShape(RoundedRectangle(cornerRadius: 10))
                }.accessibilityLabel(book.stories[i].title)
            }
        }
        PhotoInput(maxCount: 3) { m.addImages($0) }
        Button("搜索插画") { m.panel = "art" }
        field("愿景标题", $m.board.title, 30)
        field("题字", $m.board.caption, 28)
        field("小记", $m.board.note, 240, 3)
        Picker("集合", selection: $m.board.folder) {
            Text("未分类").tag("")
            ForEach(m.d.folders, id: \.self) { Text($0).tag($0) }
        }
        primary("保存愿景") { m.saveBoard(false) }
        Button("存为草稿") { m.saveBoard(true) }
        if m.d.boards.contains(where: { $0.id == m.board.id }) {
            Button("移除这张愿景", role: .destructive) {
                m.ask("移除这张愿景？", "已保存的愿景会被删除。", "移除") {
                    let id = m.board.id
                    m.d.boards.removeAll { $0.id == id }
                    m.back()
                }
            }
        }
    }
}
struct ImagePanel: View {
    @EnvironmentObject var m: Store
    @State var text = ""
    @State var retire = false
    var body: some View {
        switch m.panel {
        case "avatar":
            if !m.d.avatar.isEmpty { Picture(m.d.avatar).frame(width: 140, height: 140).clipShape(Circle()) }
            PhotoInput(maxCount: 1) { keys in if m.commit({ $0.avatar = keys[0] }) { m.close() } }
            Text("照片仅存本机。设备不支持拍照时可以选择相册。").dim()
            if !m.d.avatar.isEmpty { Button("移除头像") { if m.commit({ $0.avatar = "" }) { m.close() } } }
        case "folder":
            field("集合名称", $text, 20).onAppear { text = m.selected }
            primary("保存") {
                let v = text.clean
                guard !v.isEmpty && (m.selected == v || !m.d.folders.contains(v)) else {
                    m.tip("请填写尚未使用的名称")
                    return
                }
                if m.selected.isEmpty {
                    m.d.folders.append(v)
                    m.currentFolder = v
                    m.close()
                } else {
                    change(v)
                }
            }
            if !m.selected.isEmpty {
                Button("删除集合", role: .destructive) { m.ask("删除这个集合？", "其中的愿景将保留在全部中。", "删除") { change("") } }
            }
        case "drafts":
            if m.d.drafts.isEmpty { Text("没有未完成的草稿") }
            ForEach(m.d.drafts) { b in
                HStack {
                    row(b.title.nonempty ?? "未命名愿景", "pencil", b.note.short(36)) { m.newBoard(b) }
                    icon("trash", "删除草稿") {
                        m.ask("删除这份草稿？", "已保存的愿景不受影响。", "删除") { m.d.drafts.removeAll { $0.id == b.id } }
                    }
                }
            }
        case "leaveBoard":
            primary("保存草稿并离开") { m.saveBoard(true) }
            Button("放弃本次修改") { m.leave() }
            Button("继续编辑") { m.close() }
        case "art":
            field("搜索插画", $text)
            let set = book.stories.prefix(4).filter { text.isEmpty || $0.title.contains(text) }
            if set.isEmpty { Text("没有匹配的插画，可尝试“海”。") }
            ForEach(set) { o in
                row(o.title, "photo") {
                    m.addImages(["v\(o.art)"])
                    m.close()
                }
            }
        case "memory": memory
        default: detail
        }
    }
    func change(_ to: String) {
        let from = m.selected
        m.d.folders.removeAll { $0 == from }
        if !to.isEmpty { m.d.folders.append(to) }
        for i in m.d.boards.indices where m.d.boards[i].folder == from { m.d.boards[i].folder = to }
        for i in m.d.drafts.indices where m.d.drafts[i].folder == from { m.d.drafts[i].folder = to }
        m.currentFolder = to
        m.close()
    }
    @ViewBuilder var memory: some View {
        let a = m.memory
        let exists = m.d.memories.contains { $0.id == a.id }
        Picture(a.photo).frame(height: 184).clipShape(RoundedRectangle(cornerRadius: 20))
        PhotoInput(maxCount: 1) { m.memory.photo = $0[0] }
        Button("换一张插画") { m.memory.photo = "v\(((Int(a.photo.dropFirst()) ?? 3)+1)%4)" }
        field("给这一刻起个名字", $m.memory.title, 70)
        field("事情是怎样发生的？", $m.memory.note, 1000, 3)
        if !exists && !a.wish.isEmpty { Toggle("同时归档这个愿望，保留来信和练习记录", isOn: $retire) }
        primary("保存记录") { m.storeMemory(retire) }
        if exists {
            Button("删除记录", role: .destructive) {
                m.ask("删除记录？", "照片和文字将一起移除。", "删除") {
                    m.d.memories.removeAll { $0.id == a.id }
                    m.close()
                }
            }
        }
    }
    @ViewBuilder var detail: some View {
        let a = m.memory
        Picture(a.photo).frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 22))
        heading(a.title, day(a.date))
        Text(a.note)
        if !a.wish.isEmpty {
            ForEach(m.related(a.wish)) { o in row(o.title, "play") { m.open(o.id) } }
            if m.d.wishes.contains(a.wish) {
                Button("查看愿望") { m.history(a.wish) }
            } else {
                Button("恢复到我的愿望") {
                    guard m.d.wishes.count < 8 else {
                        m.tip("已存 8 个愿望，请先移出一个")
                        return
                    }
                    if m.commit({ $0.wishes.insert(a.wish, at: 0) }) { m.history(a.wish) }
                }
            }
        }
        primary("编辑记录") { m.panel = "memory" }
        Button("保存分享图") { m.panel = "shareMemory" }
    }
}
