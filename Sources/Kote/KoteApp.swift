import AppKit
import CoreText
import SwiftUI

@main
struct KoteApp: App {
    init() {
        FloralFont.register()
    }

    var body: some Scene {
        Window("Kote", id: "notebook") {
            NotebookView()
                .frame(width: 442)
                .preferredColorScheme(.light)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

@MainActor
private enum FloralFont {
    static var name = "Songti SC"

    static func register() {
        guard let url = Bundle.module.url(
            forResource: "HanyiSentyFlorCalligraphy",
            withExtension: "ttf"
        ) else { return }

        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        if let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
           let descriptor = descriptors.first,
           let postScriptName = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String {
            name = postScriptName
        }
    }
}

private struct NotebookPage: Codable, Identifiable {
    var id = UUID()
    var title = ""
    var body = ""
    var createdAt = Date()
}

@MainActor
private final class NotebookStore: ObservableObject {
    @Published private(set) var pages: [NotebookPage]
    @Published private(set) var selectedIndex = 0
    @Published private(set) var saveError: String?

    let directoryURL: URL
    private let fileURL: URL

    var currentPage: NotebookPage { pages[selectedIndex] }

    init() {
        directoryURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("HuaJian", isDirectory: true)
        fileURL = directoryURL.appendingPathComponent("pages.json")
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
    }

    func updateTitle(_ title: String) {
        pages[selectedIndex].title = title
        save()
    }

    func updateBody(_ body: String) {
        pages[selectedIndex].body = body
        save()
    }

    func addPage() {
        pages.append(NotebookPage())
        selectedIndex = pages.count - 1
        save()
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
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(pages)
            try data.write(to: fileURL, options: .atomic)
            saveError = nil
        } catch {
            saveError = "保存失败：\(error.localizedDescription)"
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
    @StateObject private var store = NotebookStore()
    @State private var turningPage: NotebookPage?
    @State private var flipProgress = 0.0
    @State private var flipDirection = 1
    @State private var showDeleteConfirmation = false

    private var isTurning: Bool { turningPage != nil }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.95, green: 0.94, blue: 0.89), Color(red: 0.90, green: 0.91, blue: 0.85)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, 36)
                    .padding(.top, 28)
                    .padding(.bottom, 4)

                notebook

                controls
                    .padding(.horizontal, 36)

                if let saveError = store.saveError {
                    Text(saveError)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .padding(.top, 6)
                        .padding(.horizontal, 36)
                }
            }
            .padding(.bottom, 14)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("Kote")
                .font(.system(size: 30, weight: .semibold, design: .serif))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                NSWorkspace.shared.open(store.directoryURL)
            } label: {
                Image(systemName: "folder")
                    .font(.system(size: 16, weight: .light))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.moss)
            .background(.white.opacity(0.48), in: Circle())
            .accessibilityLabel("打开本机笔记目录")
            .help("打开本机笔记目录")
        }
    }

    private var notebook: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 21)
                .fill(Palette.moss.gradient)
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Palette.gold.opacity(0.55), lineWidth: 1)
                        .padding(10)
                }
                .frame(width: 378, height: 475)
                .rotationEffect(.degrees(1.3))
                .offset(x: 8, y: 10)
                .shadow(color: Palette.ink.opacity(0.23), radius: 22, x: 8, y: 16)

            ForEach(0..<3) { layer in
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color(red: 0.88 + Double(layer) * 0.025, green: 0.85 + Double(layer) * 0.025, blue: 0.77 + Double(layer) * 0.025))
                    .frame(width: 370, height: 470)
                    .offset(x: CGFloat(layer) * 2 + 1, y: CGFloat(layer) * 3 + 3)
            }

            pageView(store.currentPage, editable: true)

            if let turningPage {
                pageView(turningPage, editable: false)
                    .modifier(PageTurnModifier(progress: flipProgress, direction: flipDirection))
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
            pageNumber: (store.pages.firstIndex(where: { $0.id == page.id }) ?? store.selectedIndex) + 1,
            fontName: FloralFont.name,
            onTitleChange: editable ? { store.updateTitle($0) } : nil,
            onBodyChange: editable ? { store.updateBody($0) } : nil
        )
        .frame(width: 370, height: 470)
        .shadow(color: Palette.ink.opacity(0.16), radius: 8, x: 4, y: 7)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button { flip(by: -1) } label: {
                Image(systemName: "arrow.left")
                    .frame(width: 36, height: 36)
            }
            .disabled(store.selectedIndex == 0 || isTurning)
            .accessibilityLabel("上一页")
            .help("上一页")

            Text(String(format: "%02d  /  %02d", store.selectedIndex + 1, store.pages.count))
                .font(.system(size: 12, weight: .medium, design: .serif))
                .monospacedDigit()
                .tracking(2)
                .foregroundStyle(Palette.muted)

            Button { flip(by: 1) } label: {
                Image(systemName: "arrow.right")
                    .frame(width: 36, height: 36)
            }
            .disabled(store.selectedIndex == store.pages.count - 1 || isTurning)
            .accessibilityLabel("下一页")
            .help("下一页")

            Spacer()

            Button {
                guard !isTurning else { return }
                let oldPage = store.currentPage
                store.addPage()
                animateTurn(from: oldPage, direction: 1)
            } label: {
                Image(systemName: "plus")
                    .frame(width: 36, height: 36)
            }
            .disabled(isTurning)
            .accessibilityLabel("新添一页")
            .help("新添一页")

            Button {
                showDeleteConfirmation = true
            } label: {
                Image(systemName: "trash")
                    .frame(width: 36, height: 36)
            }
            .disabled(isTurning)
            .accessibilityLabel("撕去这一页")
            .help("撕去这一页")
            .confirmationDialog("撕去这一页？", isPresented: $showDeleteConfirmation) {
                Button("撕去这一页", role: .destructive) { store.removeCurrentPage() }
                Button("留下", role: .cancel) {}
            } message: {
                Text("这一页的文字会从本机笔记中删除。")
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.moss)
    }

    private func flip(by direction: Int) {
        let target = store.selectedIndex + direction
        guard store.pages.indices.contains(target), !isTurning else { return }
        let oldPage = store.currentPage
        store.select(target)
        animateTurn(from: oldPage, direction: direction)
    }

    private func animateTurn(from oldPage: NotebookPage, direction: Int) {
        turningPage = oldPage
        flipDirection = direction
        flipProgress = 0
        withAnimation(.easeInOut(duration: 0.62)) {
            flipProgress = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.64) {
            turningPage = nil
            flipProgress = 0
        }
    }
}

private struct PageTurnModifier: ViewModifier, Animatable {
    var progress: Double
    let direction: Int

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(
                .degrees(Double(direction) * -180 * progress),
                axis: (x: 0, y: 1, z: 0),
                anchor: direction == 1 ? .leading : .trailing,
                perspective: 0.25
            )
            .opacity(progress < 0.5 ? 1 : 0)
    }
}

private struct PaperPage: View {
    let page: NotebookPage
    let pageNumber: Int
    let fontName: String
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
                HStack {
                    Text(String(format: "NO. %03d", pageNumber))
                    Spacer()
                    Text(page.createdAt.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits)))
                }
                .font(.system(size: 10, weight: .medium, design: .serif))
                .tracking(1.7)
                .foregroundStyle(Palette.muted)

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
                } else {
                    Text(page.title.isEmpty ? "这一页的名字" : page.title)
                        .font(.custom(fontName, size: 24))
                        .foregroundStyle(Palette.ink)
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
                        ), fontName: fontName)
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
                    Spacer()
                    Image(systemName: "leaf")
                        .font(.system(size: 12, weight: .ultraLight))
                        .foregroundStyle(Palette.gold)
                }
                .padding(.top, 5)
            }
            .padding(.leading, 43)
            .padding(.trailing, 29)
            .padding(.top, 31)
            .padding(.bottom, 28)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(Palette.gold.opacity(0.20), lineWidth: 1)
        }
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
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = rowHeight
        paragraph.maximumLineHeight = rowHeight

        return [
            .font: NSFont(name: fontName, size: fontSize) ?? NSFont.systemFont(ofSize: fontSize),
            .paragraphStyle: paragraph,
            // TextKit puts the extra line height above the baseline. Raise the ink into the center of the row.
            .baselineOffset: 5,
            // The calligraphy font has one weight. A negative stroke width draws both the fill and a thin outline.
            .strokeWidth: isPlaceholder ? 0 : -2.4,
            .foregroundColor: isPlaceholder
                ? NSColor(srgbRed: 0.48, green: 0.47, blue: 0.40, alpha: 0.58)
                : NSColor(srgbRed: 0.22, green: 0.27, blue: 0.24, alpha: 1)
        ]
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
    override var isFlipped: Bool { true }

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

private struct PaperTextEditor: NSViewRepresentable {
    @Binding var text: String
    let fontName: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = RuledScrollView()
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false

        let textView = NSTextView(usingTextLayoutManager: false)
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
        scrollView.contentView.scroll(to: textView.frame.origin)
        textView.delegate = context.coordinator
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.string != text {
            configure(textView)
        }
    }

    private func configure(_ textView: NSTextView) {
        let attributes = PaperBodyLayout.attributes(fontName: fontName)
        textView.defaultParagraphStyle = attributes[.paragraphStyle] as? NSParagraphStyle
        textView.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attributes))
        textView.typingAttributes = attributes
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PaperTextEditor

        init(_ parent: PaperTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
        }
    }
}
