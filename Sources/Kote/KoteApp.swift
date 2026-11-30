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

            GeometryReader { geometry in
                Path { path in
                    for y in stride(from: 146.0, through: geometry.size.height - 46, by: 33.0) {
                        path.move(to: CGPoint(x: 37, y: y))
                        path.addLine(to: CGPoint(x: geometry.size.width - 27, y: y))
                    }
                }
                .stroke(Palette.moss.opacity(0.10), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))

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

                if let onBodyChange {
                    PaperTextEditor(text: Binding(
                        get: { page.body },
                        set: { onBodyChange($0) }
                    ), fontName: fontName)
                    .padding(.leading, -5)
                    .overlay(alignment: .topLeading) {
                        if page.body.isEmpty {
                            Text("写下此刻，或一点小小的念头…")
                                .font(.custom(fontName, size: 18))
                                .foregroundStyle(Palette.muted.opacity(0.58))
                                .padding(.top, 8)
                                .allowsHitTesting(false)
                        }
                    }
                } else {
                    Text(page.body)
                        .font(.custom(fontName, size: 18))
                        .foregroundStyle(Palette.ink)
                        .lineSpacing(8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
}

private struct PaperTextEditor: NSViewRepresentable {
    @Binding var text: String
    let fontName: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.backgroundColor = .clear
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false

        let textView = NSTextView()
        textView.drawsBackground = false
        textView.isRichText = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 0, height: 7)
        textView.font = NSFont(name: fontName, size: 18) ?? .systemFont(ofSize: 18)
        textView.textColor = NSColor(red: 0.22, green: 0.27, blue: 0.24, alpha: 1)
        textView.string = text
        textView.delegate = context.coordinator

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.string != text {
            textView.string = text
        }
        textView.font = NSFont(name: fontName, size: 18) ?? .systemFont(ofSize: 18)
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
