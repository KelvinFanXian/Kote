import AppKit
import CoreText
import SwiftUI

@main
enum KoteApp {
    @MainActor
    static func main() {
        NotebookFont.register()
        let application = NSApplication.shared
        let delegate = KoteAppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
private final class KoteAppDelegate: NSObject, NSApplicationDelegate {
    private let keyboard = NotebookKeyboard()
    private var window: NotebookWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = makeMenu()
        let view = NSHostingView(rootView: NotebookView(keyboard: keyboard).environment(\.colorScheme, .light))
        let window = NotebookWindow(
            contentRect: CGRect(origin: .zero, size: view.fittingSize),
            styleMask: [.borderless, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Kote"
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isMovable = true
        window.hasShadow = false
        window.appearance = NSAppearance(named: .aqua)
        window.keyboard = keyboard
        keyboard.window = window
        window.contentView = view
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        self.window = window
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        keyboard.finishTitleIfNeeded()
        return .terminateNow
    }

    @objc private func closeNotebook() {
        keyboard.finishTitleIfNeeded()
        window?.close()
    }
    @objc private func minimizeNotebook() { window?.miniaturize(nil) }
    @objc private func showShortcuts() { keyboard.showHelp() }
    @objc private func openWeatherSource() { NSWorkspace.shared.open(PageWeather.sourceURL) }
    @objc private func undoEdit() { window?.firstResponder?.undoManager?.undo() }
    @objc private func redoEdit() { window?.firstResponder?.undoManager?.redo() }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu(title: "Kote")
        appItem.submenu = appMenu

        let help = appMenu.addItem(withTitle: "快捷键", action: #selector(showShortcuts), keyEquivalent: "/")
        help.target = self
        let weatherSource = appMenu.addItem(withTitle: "天气数据由 Open-Meteo 提供", action: #selector(openWeatherSource), keyEquivalent: "")
        weatherSource.target = self
        let close = appMenu.addItem(withTitle: "关闭窗口", action: #selector(closeNotebook), keyEquivalent: "w")
        close.target = self
        let minimize = appMenu.addItem(withTitle: "最小化", action: #selector(minimizeNotebook), keyEquivalent: "m")
        minimize.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 Kote", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let editItem = NSMenuItem()
        menu.addItem(editItem)
        let editMenu = NSMenu(title: "编辑")
        editItem.submenu = editMenu
        let undo = editMenu.addItem(withTitle: "撤销", action: #selector(undoEdit), keyEquivalent: "z")
        undo.target = self
        let redo = editMenu.addItem(withTitle: "重做", action: #selector(redoEdit), keyEquivalent: "z")
        redo.target = self
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        return menu
    }
}

@MainActor
private final class NotebookWindow: NSWindow {
    weak var keyboard: NotebookKeyboard?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, keyboard?.handle(event) == true { return }
        super.sendEvent(event)
    }

    override func becomeKey() {
        super.becomeKey()
        if keyboard?.mode == .normal { keyboard?.focusBody() }
    }
}

@MainActor
private enum NotebookFont {
    private(set) static var name = "Songti SC"

    static func register() {
        let local = NotebookStore.defaultDirectory.appendingPathComponent("KoteFont.ttf")
        let bundled = Bundle.module.url(forResource: "HanyiSentyFlorCalligraphy", withExtension: "ttf")
        for url in [local, bundled].compactMap({ $0 }) {
            guard FileManager.default.fileExists(atPath: url.path),
                  let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
                  let descriptor = descriptors.first,
                  let postScriptName = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            guard NSFont(name: postScriptName, size: PaperBodyLayout.fontSize) != nil else { continue }
            name = postScriptName
            return
        }
    }
}

private struct NotebookPage: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var body = ""
    var createdAt = Date()
    var creationTimeZone: String? = TimeZone.current.identifier
    var weather: PageWeather?

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = creationTimeZone.flatMap(TimeZone.init(identifier:)) ?? .autoupdatingCurrent
        return calendar
    }

    var dateLabel: String {
        let parts = calendar.dateComponents([.year, .month, .day], from: createdAt)
        return String(format: "%04d/%02d/%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    var weekdayLabel: String {
        let labels = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return labels[calendar.component(.weekday, from: createdAt) - 1]
    }
}

@MainActor
private final class NotebookStore: ObservableObject {
    @Published private(set) var pages: [NotebookPage]
    @Published private(set) var selectedIndex = 0
    @Published private(set) var saveError: String?
    @Published private(set) var selectionError: String?

    let directoryURL: URL
    private let fileURL: URL
    private let selectionURL: URL
    private let fetchWeather: @MainActor (Date) async -> PageWeather?
    private var savedPageID: UUID?

    static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("HuaJian", isDirectory: true)
    }

    var currentPage: NotebookPage { pages[selectedIndex] }

    init(
        directoryURL: URL = NotebookStore.defaultDirectory,
        fetchWeather: @escaping @MainActor (Date) async -> PageWeather? = {
            await PageWeatherService.shared.snapshot(near: $0)
        }
    ) {
        self.directoryURL = directoryURL
        self.fetchWeather = fetchWeather
        fileURL = directoryURL.appendingPathComponent("pages.json")
        selectionURL = directoryURL.appendingPathComponent("last-page.txt")
        try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                let decoded = try JSONDecoder().decode([NotebookPage].self, from: Data(contentsOf: fileURL))
                pages = decoded.isEmpty ? [NotebookPage()] : decoded
            } catch {
                let recoveryURL = directoryURL.appendingPathComponent(
                    "pages-recovery-\(Int(Date().timeIntervalSince1970)).json"
                )
                try? FileManager.default.copyItem(at: fileURL, to: recoveryURL)
                pages = [NotebookPage()]
                saveError = "笔记文件读取失败，原文件已保留为恢复副本。"
            }
        } else {
            pages = [NotebookPage()]
        }

        if let bookmark = try? String(contentsOf: selectionURL, encoding: .utf8),
           let pageID = UUID(uuidString: bookmark),
           let index = pages.firstIndex(where: { $0.id == pageID }) {
            selectedIndex = index
            savedPageID = pageID
        }
    }

    func updateTitle(_ title: String, pageID: UUID) {
        guard let index = pages.firstIndex(where: { $0.id == pageID }), pages[index].title != title else { return }
        pages[index].title = title
        save()
    }

    func updateBody(_ body: String, pageID: UUID) {
        guard let index = pages.firstIndex(where: { $0.id == pageID }), pages[index].body != body else { return }
        pages[index].body = body
        save()
    }

    func addPage() {
        let page = NotebookPage()
        pages.append(page)
        selectedIndex = pages.count - 1
        save()

        Task { [weak self, fetchWeather] in
            guard let weather = await fetchWeather(page.createdAt),
                  let self,
                  let index = pages.firstIndex(where: { $0.id == page.id }) else { return }
            pages[index].weather = weather
            save()
        }
    }

    func removeCurrentPage() {
        if pages.count == 1 {
            pages[0] = NotebookPage()
        } else {
            pages.remove(at: selectedIndex)
            selectedIndex = min(selectedIndex, pages.count - 1)
        }
        save()
    }

    func select(_ index: Int) {
        guard pages.indices.contains(index) else { return }
        selectedIndex = index
        rememberCurrentPage()
    }

    func save() {
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(pages)
            try data.write(to: fileURL, options: .atomic)
            saveError = nil
            rememberCurrentPage()
        } catch {
            saveError = "保存失败：\(error.localizedDescription)"
        }
    }

    private func rememberCurrentPage() {
        let pageID = currentPage.id
        guard savedPageID != pageID else { return }
        do {
            try Data(pageID.uuidString.utf8).write(to: selectionURL, options: .atomic)
            savedPageID = pageID
            selectionError = nil
        } catch {
            selectionError = "页面位置保存失败：\(error.localizedDescription)"
        }
    }
}

private enum Palette {
    static let ink = Color(red: 0.22, green: 0.27, blue: 0.24)
    static let muted = Color(red: 0.48, green: 0.47, blue: 0.40)
    static let paper = Color(red: 0.995, green: 0.974, blue: 0.913)
    static let moss = Color(red: 0.29, green: 0.39, blue: 0.34)
    static let gold = Color(red: 0.75, green: 0.60, blue: 0.36)
}

private struct NotebookView: View {
    private struct PageTurn {
        let previousPage: NotebookPage
        let isBackward: Bool
    }

    @ObservedObject var keyboard: NotebookKeyboard
    @StateObject private var store = NotebookStore()
    @FocusState private var titleFocused: Bool
    @State private var pageTurn: PageTurn?
    @State private var flipProgress = 0.0

    private var isTurning: Bool { pageTurn != nil }

    var body: some View {
        notebook
            .overlay {
                switch keyboard.mode {
                case .help:
                    shortcutPanel
                case .confirmDelete:
                    modalPanel {
                        Text("删除第 \(store.selectedIndex + 1) 页？")
                            .font(.headline)
                        Text("按回车确认，Esc 取消")
                            .foregroundStyle(Palette.muted)
                    }
                default:
                    EmptyView()
                }
            }
            .onChange(of: keyboard.mode) { _, mode in
                titleFocused = mode == .title
            }
            .onReceive(keyboard.actions, perform: perform)
    }

    private var shortcutPanel: some View {
        modalPanel {
            Text("Kote 快捷键")
                .font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
                shortcutRow("i / a / I / A", "插入、追加、行首、行尾")
                shortcutRow("o / O", "下方或上方另起一行")
                shortcutRow("Ctrl+C / Esc / Ctrl-[", "退出编辑，返回普通模式")
                shortcutRow("h j k l / w b", "移动光标，按词移动")
                shortcutRow("0 $ / gg G", "行首行尾，正文首尾")
                shortcutRow("x / dd / yy / p", "删字、删行、复制行、粘贴")
                shortcutRow("u / Ctrl-r", "撤销、重做")
                shortcutRow("[ ] / :数字", "上一页、下一页、跳到指定页")
                shortcutRow(":title / :new", "改标题、新建一页")
                shortcutRow(":delete / :folder", "删除当前页、打开笔记目录")
                shortcutRow(":w / :q / :wq", "保存、关窗、保存后关窗")
                shortcutRow("⌘M / ⌘Q / ⌘/", "最小化、退出、查看快捷键")
            }
            Text("冒号命令按回车执行，Esc 关闭此表。")
                .foregroundStyle(Palette.muted)
        }
    }

    private func shortcutRow(_ keys: String, _ instruction: String) -> some View {
        GridRow {
            Text(keys).font(.system(size: 11, weight: .medium, design: .monospaced))
            Text(instruction)
        }
    }

    private func modalPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14, content: content)
            .font(.system(size: 11))
            .foregroundStyle(Palette.ink)
            .padding(20)
            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).stroke(Palette.gold.opacity(0.35))
            }
            .shadow(color: Palette.ink.opacity(0.3), radius: 18, y: 8)
            .padding(18)
    }

    private var pageStatus: String? {
        if keyboard.mode == .command { return ":" + keyboard.command }
        return store.saveError ?? store.selectionError ?? keyboard.message
    }

    private func perform(_ action: NotebookKeyboard.Action) {
        switch action {
        case .turn(let direction):
            goToPage(store.selectedIndex + direction)
        case .jump(let number):
            goToPage(number - 1)
        case .addPage:
            guard !isTurning else { return }
            let oldPage = store.currentPage
            store.addPage()
            animateTurn(from: oldPage)
        case .deletePage:
            guard !isTurning else {
                keyboard.report("等翻页结束后再删除")
                return
            }
            store.removeCurrentPage()
        case .rename(let title):
            store.updateTitle(title, pageID: store.currentPage.id)
        case .write(let close):
            store.save()
            if store.saveError == nil {
                if close { keyboard.window?.close() }
                else { keyboard.report("已保存") }
            }
        case .openFolder:
            NSWorkspace.shared.open(store.directoryURL)
        }
    }

    private var notebook: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 21)
                .fill(Palette.moss.gradient)
                .overlay {
                    RoundedRectangle(cornerRadius: 21)
                        .strokeBorder(Palette.ink.opacity(0.25), lineWidth: 1)
                }
                .frame(width: 378, height: 475)
                .offset(x: 8, y: 10)

            ForEach((0..<3).reversed(), id: \.self) { layer in
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color(
                        red: 0.95 - Double(layer) * 0.025,
                        green: 0.92 - Double(layer) * 0.025,
                        blue: 0.84 - Double(layer) * 0.025
                    ))
                    .frame(width: 370, height: 470)
                    .offset(x: CGFloat(layer) * 2 + 1, y: CGFloat(layer) * 3 + 3)
            }

            pageView(store.currentPage, editable: true)

            if let pageTurn {
                if pageTurn.isBackward {
                    pageView(pageTurn.previousPage, editable: false)
                        .allowsHitTesting(false)
                }

                pageView(pageTurn.isBackward ? store.currentPage : pageTurn.previousPage, editable: false)
                    .modifier(PageTurnModifier(progress: flipProgress, isBackward: pageTurn.isBackward))
                    .frame(width: 410, height: 500)
                    .clipped()
                    .allowsHitTesting(false)
                    .zIndex(2)
            }
        }
        .frame(width: 410, height: 500)
    }

    private func pageView(_ page: NotebookPage, editable: Bool) -> some View {
        PaperPage(
            page: page,
            pageNumber: store.pages.firstIndex(where: { $0.id == page.id }).map { $0 + 1 } ?? store.selectedIndex + 1,
            fontName: NotebookFont.name,
            keyboard: keyboard,
            titleFocus: $titleFocused,
            status: editable ? pageStatus : nil,
            onTitleChange: editable && keyboard.mode == .title ? { store.updateTitle($0, pageID: page.id) } : nil,
            onBodyChange: editable ? { store.updateBody($0, pageID: page.id) } : nil
        )
        .frame(width: 370, height: 470)
        .overlay(alignment: .top) {
            if editable { pageDragHandle }
        }
        .accessibilityHidden(!editable)
    }

    private var pageDragHandle: some View {
        HStack(spacing: 4) {
            Circle().frame(width: 2, height: 2)
            Capsule().frame(width: 20, height: 2)
            Circle().frame(width: 2, height: 2)
        }
        .foregroundStyle(Palette.gold.opacity(0.85))
        .accessibilityHidden(true)
        .frame(maxWidth: .infinity)
        .frame(height: 22)
        .overlay { PaperDragRegion() }
    }

    private func goToPage(_ target: Int) {
        guard !isTurning else { return }
        guard store.pages.indices.contains(target) else {
            keyboard.report("页码范围 1–\(store.pages.count)")
            return
        }
        guard target != store.selectedIndex else { return }
        let oldPage = store.currentPage
        let isBackward = target < store.selectedIndex
        store.select(target)
        animateTurn(from: oldPage, isBackward: isBackward)
    }

    private func animateTurn(from oldPage: NotebookPage, isBackward: Bool = false) {
        pageTurn = PageTurn(previousPage: oldPage, isBackward: isBackward)
        flipProgress = 0
        withAnimation(.easeInOut(duration: 0.62)) {
            flipProgress = 1
        } completion: {
            pageTurn = nil
            flipProgress = 0
        }
    }
}

private struct PaperDragRegion: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.toolTip = "拖动窗口"
        return view
    }

    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}

private struct PageTurnModifier: ViewModifier, Animatable {
    var progress: Double
    let isBackward: Bool

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let fold = isBackward ? 1 - progress : progress
        return content
            .rotation3DEffect(
                .degrees(-180 * fold),
                axis: (x: 0, y: 1, z: 0),
                anchor: .leading,
                perspective: 0.25
            )
            .opacity(fold < 0.5 ? 1 : 0)
    }
}

private struct PaperPage: View {
    let page: NotebookPage
    let pageNumber: Int
    let fontName: String
    let keyboard: NotebookKeyboard
    let titleFocus: FocusState<Bool>.Binding
    let status: String?
    let onTitleChange: ((String) -> Void)?
    let onBodyChange: ((String) -> Void)?

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 18)
                .fill(
                    LinearGradient(
                        colors: [Palette.paper, Color(red: 0.97, green: 0.94, blue: 0.87)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Rectangle()
                .fill(Palette.gold.opacity(0.20))
                .frame(width: 1)
                .padding(.leading, 24)
                .padding(.vertical, 23)

            VStack(spacing: 0) {
                ForEach(0..<7) { _ in
                    Circle()
                        .fill(Palette.moss.opacity(0.33))
                        .frame(width: 5, height: 5)
                    Spacer()
                }
            }
            .frame(width: 5)
            .padding(.leading, 12)
            .padding(.vertical, 38)

            VStack(alignment: .leading, spacing: 0) {
                pageHeader

                Rectangle()
                    .fill(Palette.gold.opacity(0.44))
                    .frame(height: 1)
                    .padding(.top, 15)
                    .padding(.bottom, 20)

                if let onTitleChange {
                    TextField("这一页的名字", text: Binding(
                        get: { page.title },
                        set: { onTitleChange($0) }
                    ))
                    .textFieldStyle(.plain)
                    .font(.custom(fontName, size: 24))
                    .foregroundStyle(Palette.ink)
                    .focused(titleFocus)
                } else {
                    Text(page.title.isEmpty ? "这一页的名字" : page.title)
                        .font(.custom(fontName, size: 24))
                        .foregroundStyle(page.title.isEmpty ? Palette.muted.opacity(0.58) : Palette.ink)
                        .lineLimit(1)
                }

                Text("·  ·  ·")
                    .font(.system(size: 13, weight: .light))
                    .tracking(4)
                    .foregroundStyle(Palette.gold)
                    .padding(.top, 8)
                    .padding(.bottom, 2)

                GeometryReader { geometry in
                    if let onBodyChange {
                        PaperTextEditor(text: Binding(
                            get: { page.body },
                            set: { onBodyChange($0) }
                        ), fontName: fontName, keyboard: keyboard)
                        .id(page.id)
                        .overlay {
                            if page.body.isEmpty {
                                bodyPreview(size: geometry.size, includeRules: false)
                                    .accessibilityHidden(true)
                                    .allowsHitTesting(false)
                            }
                        }
                    } else {
                        bodyPreview(size: geometry.size, includeRules: true)
                    }
                }

                HStack {
                    if let status {
                        Text(status)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "leaf")
                        .font(.system(size: 12, weight: .ultraLight))
                        .foregroundStyle(Palette.gold)
                }
                .frame(height: 12)
                .padding(.top, 5)
            }
            .padding(.leading, 43)
            .padding(.trailing, 29)
            .padding(.top, 31)
            .padding(.bottom, 28)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(Palette.gold.opacity(0.20), lineWidth: 1)
        }
    }

    private var pageHeader: some View {
        HStack(spacing: 8) {
            Text(String(format: "NO. %03d", pageNumber))
                .tracking(1.3)
            Spacer(minLength: 0)
            if let weather = page.weather {
                let summary = [weather.condition, weather.temperatureRange].compactMap { $0 }.joined(separator: " ")
                Link(summary, destination: PageWeather.sourceURL)
                    .buttonStyle(.plain)
                    .help("天气来源：Open-Meteo。温度取整。")
                    .accessibilityLabel("\(summary)，来源 Open-Meteo")
            }
            Text(page.dateLabel)
                .tracking(0.7)
            Text(page.weekdayLabel)
        }
        .font(.system(size: 10, weight: .medium, design: .serif))
        .foregroundStyle(Palette.muted)
        .lineLimit(1)
    }

    private func bodyPreview(size: CGSize, includeRules: Bool) -> some View {
        let isPlaceholder = page.body.isEmpty
        let attributes = PaperBodyLayout.attributes(fontName: fontName, isPlaceholder: isPlaceholder)
        let text = NSAttributedString(
            string: isPlaceholder ? "写下此刻，或一点小小的念头…" : page.body,
            attributes: attributes
        )

        return ZStack(alignment: .topLeading) {
            if includeRules {
                Path(PaperBodyLayout.rules(in: CGRect(origin: .zero, size: size)))
                    .stroke(Color(nsColor: PaperBodyLayout.ruleColor), lineWidth: 1)
            }
            if size.width > 0, size.height > 0 {
                Image(nsImage: PaperBodyLayout.preview(text, size: size))
            }
        }
    }
}

private enum PaperBodyLayout {
    static let rowHeight: CGFloat = 33
    static let fontSize: CGFloat = 21
    static let ruleColor = NSColor(srgbRed: 0.29, green: 0.39, blue: 0.34, alpha: 0.16)

    static func attributes(fontName: String, isPlaceholder: Bool = false) -> [NSAttributedString.Key: Any] {
        let font = NSFont(name: fontName, size: fontSize) ?? NSFont.systemFont(ofSize: fontSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = rowHeight
        paragraph.maximumLineHeight = rowHeight

        return [
            .font: font,
            .paragraphStyle: paragraph,
            .baselineOffset: baselineOffset(for: font),
            .foregroundColor: isPlaceholder
                ? NSColor(srgbRed: 0.48, green: 0.47, blue: 0.40, alpha: 0.58)
                : NSColor(srgbRed: 0.22, green: 0.27, blue: 0.24, alpha: 1)
        ]
    }

    private static func baselineOffset(for font: NSFont) -> CGFloat {
        let layout = NSLayoutManager()
        let defaultHeight = layout.defaultLineHeight(for: font)
        let baseline = layout.defaultBaselineOffset(for: font) + max(0, rowHeight - defaultHeight)
        let sample = NSAttributedString(string: "方田小楷", attributes: [.font: font])
        let ink = CTLineGetBoundsWithOptions(CTLineCreateWithAttributedString(sample), .useGlyphPathBounds)
        return (baseline - ink.midY - rowHeight / 2).rounded()
    }

    static func rules(in rect: CGRect, scrollOffset: CGFloat = 0) -> CGPath {
        let path = CGMutablePath()
        let firstY = rect.minY + 0.5 - scrollOffset.truncatingRemainder(dividingBy: rowHeight)
        for y in stride(from: firstY, to: rect.maxY, by: rowHeight) where y >= rect.minY {
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }

    static func preview(_ text: NSAttributedString, size: CGSize) -> NSImage {
        NSImage(size: size, flipped: true) { rect in
            let storage = NSTextStorage(attributedString: text)
            let layout = NSLayoutManager()
            let container = NSTextContainer(size: rect.size)
            container.lineFragmentPadding = 0
            layout.addTextContainer(container)
            storage.addLayoutManager(layout)
            layout.drawGlyphs(forGlyphRange: layout.glyphRange(for: container), at: rect.origin)
            return true
        }
    }
}

private final class RuledScrollView: NSScrollView {
    weak var keyboard: NotebookKeyboard?
    override var isFlipped: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, let editor = documentView as? NSTextView {
            keyboard?.attachBody(editor)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        PaperBodyLayout.ruleColor.setStroke()
        let rules = NSBezierPath(cgPath: PaperBodyLayout.rules(in: bounds, scrollOffset: documentVisibleRect.minY))
        rules.lineWidth = 1
        rules.stroke()
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        needsDisplay = true
    }
}

private final class PaperBodyTextView: NSTextView {
    weak var keyboard: NotebookKeyboard?

    override var shouldDrawInsertionPoint: Bool {
        keyboard?.mode == .insert && super.shouldDrawInsertionPoint
    }

    override func updateInsertionPointStateAndRestartTimer(_ restartFlag: Bool) {
        super.updateInsertionPointStateAndRestartTimer(restartFlag)
        if keyboard?.mode == .normal { setNeedsDisplay(visibleRect) }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard keyboard?.mode == .normal, let window, window.isKeyWindow,
              window.firstResponder === self else { return }
        let selection = selectedRange()
        guard selection.length == 0 else { return }

        let text = string as NSString
        var range = selection
        if selection.location < text.length {
            let character = text.rangeOfComposedCharacterSequence(at: selection.location)
            if text.rangeOfCharacter(from: .newlines, range: character).location == NSNotFound {
                range = character
            }
        }

        let screenRect = firstRect(forCharacterRange: range, actualRange: nil)
        var caretRect = convert(window.convertFromScreen(screenRect), from: nil)
        guard caretRect.height > 0 else { return }
        if range.length == 0 || caretRect.width == 0 {
            let size = (typingAttributes[.font] as? NSFont)?.pointSize ?? PaperBodyLayout.fontSize
            caretRect.size.width = size * 0.65
        }
        caretRect.origin.x = min(caretRect.minX, bounds.maxX - caretRect.width)
        insertionPointColor.withAlphaComponent(0.3).setFill()
        caretRect.fill()
    }
}

private struct PaperTextEditor: NSViewRepresentable {
    @Binding var text: String
    let fontName: String
    let keyboard: NotebookKeyboard

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = RuledScrollView()
        scrollView.keyboard = keyboard
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false

        let textView = PaperBodyTextView(usingTextLayoutManager: false)
        textView.keyboard = keyboard
        textView.drawsBackground = false
        textView.isRichText = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainerInset = .zero
        scrollView.documentView = textView
        configure(textView)
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        scrollView.contentView.scroll(to: textView.frame.origin)
        textView.delegate = context.coordinator
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if !textView.hasMarkedText(), textView.string != text {
            configure(textView)
        }
    }

    private func configure(_ textView: NSTextView) {
        let attributes = PaperBodyLayout.attributes(fontName: fontName)
        textView.defaultParagraphStyle = attributes[.paragraphStyle] as? NSParagraphStyle
        textView.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attributes))
        textView.typingAttributes = attributes
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PaperTextEditor
        private let pageUndoManager = UndoManager()

        init(_ parent: PaperTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
        }

        func undoManager(for view: NSTextView) -> UndoManager? { pageUndoManager }
    }
}
