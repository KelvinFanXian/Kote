import AppKit
import Combine

@MainActor
final class NotebookKeyboard: ObservableObject {
    enum Mode: Equatable {
        case normal, insert, title, command, help, confirmDelete
    }

    enum Action {
        case turn(Int), jump(Int), addPage, deletePage, rename(String), write(close: Bool), openFolder
    }

    @Published private(set) var mode: Mode = .normal {
        didSet {
            guard oldValue != mode else { return }
            bodyEditor?.updateInsertionPointStateAndRestartTimer(mode == .insert)
            bodyEditor?.needsDisplay = true
        }
    }
    @Published private(set) var command = ""
    @Published private(set) var message: String?
    let actions = PassthroughSubject<Action, Never>()

    weak var window: NSWindow?
    weak var bodyEditor: NSTextView?
    private let clipboard: NSPasteboard
    private var pendingKey: String?
    private var lineClipboardVersion: Int?

    init(clipboard: NSPasteboard = .general) {
        self.clipboard = clipboard
    }

    func attachBody(_ editor: NSTextView) {
        bodyEditor = editor
        window?.initialFirstResponder = editor
        Task { @MainActor [weak self, weak editor] in
            guard let self, self.bodyEditor === editor,
                  self.mode == .normal || self.mode == .insert else { return }
            self.focusBody()
        }
    }

    func focusBody() {
        guard let bodyEditor, let window, bodyEditor.window === window else { return }
        if window.firstResponder !== bodyEditor { window.makeFirstResponder(bodyEditor) }
    }

    func report(_ text: String) { message = text }

    func showHelp() {
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        if window?.isVisible != true { window?.makeKeyAndOrderFront(nil) }
        setMode(.help)
    }

    func handle(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers ?? ""

        if modifiers.contains(.command) { return false }
        if modifiers.contains(.option) { return mode != .insert && mode != .title }

        let isEditing = mode == .insert || mode == .title
        let isControl = modifiers.contains(.control)
        let isEscape = event.keyCode == 53 || (isControl && key == "[")
        let exitsEditing = isEditing && isControl && key.lowercased() == "c"
        let isReturn = event.keyCode == 36 || event.keyCode == 76
        if isEditing,
           let input = window?.firstResponder as? NSTextView, input.hasMarkedText() {
            return false
        }

        if isEscape || exitsEditing {
            if mode == .title { finishTitleIfNeeded() }
            else { setMode(.normal) }
            return true
        }

        switch mode {
        case .insert:
            return false
        case .title:
            if isReturn { finishTitleIfNeeded() }
            return isReturn
        case .help:
            if isReturn || key == "?" || key == "q" { setMode(.normal) }
            return true
        case .confirmDelete:
            if isReturn && !event.isARepeat {
                setMode(.normal)
                actions.send(.deletePage)
            }
            return true
        case .command:
            if modifiers.contains(.control) { return true }
            if isReturn {
                if !event.isARepeat { runCommand() }
            } else if event.keyCode == 51 {
                if !command.isEmpty { command.removeLast() }
            } else if key.utf8.count == 1,
                      key.utf8.allSatisfy({ (32...126).contains($0) }), command.count < 40 {
                command += key
            }
            return true
        case .normal:
            if message != nil { message = nil }
            if modifiers.contains(.shift), (123...126).contains(event.keyCode) {
                focusBody()
                return false
            }
            return handleNormalKey(key, event: event, control: isControl)
        }
    }

    func finishTitleIfNeeded() {
        guard mode == .title else { return }
        let input = window?.firstResponder as? NSTextView
        let title = input?.isFieldEditor == true ? input?.string : nil
        setMode(.normal)
        if let title { actions.send(.rename(title)) }
    }

    private func setMode(_ next: Mode) {
        if mode == .insert, next != .insert { bodyEditor?.breakUndoCoalescing() }
        pendingKey = nil
        message = nil
        mode = next
        if next == .command { command = "" }
        if next == .normal || next == .insert {
            focusBody()
            Task { @MainActor [weak self] in
                guard let self, self.mode == next else { return }
                self.focusBody()
            }
        }
    }

    private func handleNormalKey(_ key: String, event: NSEvent, control: Bool) -> Bool {
        if control {
            pendingKey = nil
            if key.lowercased() == "r" { bodyEditor?.undoManager?.redo() }
            return true
        }
        if let pendingKey {
            self.pendingKey = nil
            if !event.isARepeat && pendingKey == key {
                if key == "g" { bodyEditor?.moveToBeginningOfDocument(nil) }
                if key == "d" { changeLine(delete: true) }
                if key == "y" { changeLine(delete: false) }
            }
            return true
        }

        switch key {
        case "[", "]":
            if !event.isARepeat { actions.send(.turn(key == "[" ? -1 : 1)) }
        case "?": showHelp()
        case ":": setMode(.command)
        case "i", "a", "I", "A", "o", "O": startInserting(key)
        case "g", "d", "y":
            if !event.isARepeat { pendingKey = key }
        default: moveOrEdit(key, keyCode: event.keyCode)
        }
        return true
    }

    private func startInserting(_ key: String) {
        guard let editor = bodyEditor else { return }
        focusBody()
        switch key {
        case "a":
            if editor.selectedRange().location < lineContentEnd(in: editor) { editor.moveRight(nil) }
        case "I": editor.moveToBeginningOfLine(nil)
        case "A": editor.moveToEndOfLine(nil)
        case "o":
            editor.moveToEndOfParagraph(nil)
            replace(editor.selectedRange(), with: "\n", in: editor)
        case "O":
            editor.moveToBeginningOfParagraph(nil)
            replace(editor.selectedRange(), with: "\n", in: editor)
            editor.moveLeft(nil)
        default: break
        }
        setMode(.insert)
    }

    private func moveOrEdit(_ key: String, keyCode: UInt16) {
        guard let editor = bodyEditor else { return }
        focusBody()
        switch (key, keyCode) {
        case ("h", _), (_, 123): editor.moveLeft(nil)
        case ("j", _), (_, 125): editor.moveDown(nil)
        case ("k", _), (_, 126): editor.moveUp(nil)
        case ("l", _), (_, 124): editor.moveRight(nil)
        case ("w", _): editor.moveWordRight(nil)
        case ("b", _): editor.moveWordLeft(nil)
        case ("0", _): editor.moveToBeginningOfLine(nil)
        case ("$", _): editor.moveToEndOfLine(nil)
        case ("G", _): editor.moveToEndOfDocument(nil)
        case ("x", _):
            if editor.selectedRange().location < lineContentEnd(in: editor) {
                separateUndo(in: editor) { editor.deleteForward(nil) }
            }
        case ("p", _): separateUndo(in: editor) { paste(in: editor) }
        case ("u", _): editor.undoManager?.undo()
        default: break
        }
    }

    private func separateUndo(in editor: NSTextView, edit: () -> Void) {
        editor.breakUndoCoalescing()
        edit()
        editor.breakUndoCoalescing()
    }

    private func replace(_ range: NSRange, with text: String, in editor: NSTextView) {
        let replacement = NSAttributedString(string: text, attributes: editor.typingAttributes)
        guard editor.performValidatedReplacement(in: range, with: replacement) else { return }
        let caret = NSRange(location: range.location + replacement.length, length: 0)
        editor.setSelectedRange(caret)
        editor.scrollRangeToVisible(caret)
    }

    private func lineContentEnd(in editor: NSTextView) -> Int {
        let source = editor.string as NSString
        var end = 0
        source.getLineStart(nil, end: nil, contentsEnd: &end, for: editor.selectedRange())
        return end
    }

    private func changeLine(delete: Bool) {
        guard let editor = bodyEditor else { return }
        let source = editor.string as NSString
        let line = source.lineRange(for: NSRange(location: editor.selectedRange().location, length: 0))
        clipboard.clearContents()
        clipboard.setString(source.substring(with: line), forType: .string)
        lineClipboardVersion = clipboard.changeCount
        if delete && line.length > 0 {
            separateUndo(in: editor) { replace(line, with: "", in: editor) }
        }
    }

    private func paste(in editor: NSTextView) {
        guard lineClipboardVersion == clipboard.changeCount,
              let line = clipboard.string(forType: .string) else {
            editor.paste(nil)
            return
        }
        let source = editor.string as NSString
        let currentLine = source.lineRange(for: NSRange(location: editor.selectedRange().location, length: 0))
        let position = NSMaxRange(currentLine)
        let hasLineBreak = position > currentLine.location && position > lineContentEnd(in: editor)
        var text = hasLineBreak || source.length == 0 ? line : "\n" + line
        if position < source.length, line.unicodeScalars.last.map(CharacterSet.newlines.contains) != true {
            text += "\n"
        }
        replace(NSRange(location: position, length: 0), with: text, in: editor)
    }

    private func runCommand() {
        let input = command.trimmingCharacters(in: .whitespaces)
        setMode(.normal)
        switch input {
        case "": break
        case "w": actions.send(.write(close: false))
        case "q": window?.close()
        case "wq": actions.send(.write(close: true))
        case "e", "title": setMode(.title)
        case "new": actions.send(.addPage)
        case "n", "next": actions.send(.turn(1))
        case "prev": actions.send(.turn(-1))
        case "delete": setMode(.confirmDelete)
        case "folder": actions.send(.openFolder)
        case "h", "help": showHelp()
        default:
            if let page = Int(input), page > 0 {
                actions.send(.jump(page))
            } else {
                report("未知命令 · 按 ? 查看快捷键")
            }
        }
    }
}
