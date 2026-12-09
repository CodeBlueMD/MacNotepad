#if canImport(AppKit)
import AppKit

/// The editing surface: Notepad line tools, smart Enter/Tab for code and Markdown,
/// auto-closing brackets, and Notion-style lightweight formatting commands.
public final class EditorTextView: NSTextView {
    public var currentLineHighlightColor: NSColor = NSColor.white.withAlphaComponent(0.04)
    var language: SyntaxLanguage = .plainText
    var autoCloseBrackets = true
    var liveMarkdownFormattingEnabled = true

    private var isMarkdown: Bool {
        language == .markdown || (language == .plainText && liveMarkdownFormattingEnabled)
    }
    private var supportsListEditing: Bool {
        language == .markdown || language == .plainText
    }
    private var nsText: NSString { string as NSString }

    // MARK: - Rich Copy & Paste (Maintain Format / Paste Without Formatting)

    /// Pastes clipboard content, preserving rich formatting (bold, italic, headings, lists, links, code)
    /// as lightweight Markdown when Markdown formatting is active.
    public override func paste(_ sender: Any?) {
        if liveMarkdownFormattingEnabled && isMarkdown,
           let richMarkdown = RichPasteConverter.markdownFromPasteboard(.general),
           !richMarkdown.isEmpty {
            insertPlain(richMarkdown)
            Task { @MainActor in
                WorkspaceStore.shared.flashStatus("Pasted with formatting (⇧⌘V for plain text)")
            }
            return
        }
        pasteWithoutFormatting(sender)
    }

    /// Pastes raw plain text from the clipboard, removing all rich formatting.
    @objc public func pasteWithoutFormatting(_ sender: Any?) {
        guard let plain = NSPasteboard.general.string(forType: .string) else {
            super.pasteAsPlainText(sender)
            return
        }
        let normalized = plain.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        insertPlain(normalized)
    }

    /// Copies selected text as plain text, and when in Markdown mode also places rendered HTML/RTF
    /// on the pasteboard so pasting into Mail, Word, or Notes preserves formatting.
    public override func copy(_ sender: Any?) {
        let sel = selectedRange()
        guard sel.length > 0 else {
            super.copy(sender)
            return
        }
        let raw = nsText.substring(with: sel)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(raw, forType: .string)

        if liveMarkdownFormattingEnabled && isMarkdown {
            let html = MarkdownService.html(from: raw)
            if let htmlData = html.data(using: .utf8) {
                pb.setData(htmlData, forType: .html)
            }
            if let attr = MarkdownService.attributedString(from: raw, title: ""),
               let rtfData = try? attr.data(
                   from: NSRange(location: 0, length: attr.length),
                   documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
               ) {
                pb.setData(rtfData, forType: .rtf)
            }
        }
    }

    /// Right-click context menu matching Windows 11 Notepad (Paste, Paste without Formatting, Clear Formatting, Format submenu).
    public override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu(title: "Editor")
        let hasSelection = selectedRange().length > 0

        let cutItem = NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "")
        cutItem.isEnabled = hasSelection
        menu.addItem(cutItem)

        let copyItem = NSMenuItem(title: "Copy", action: #selector(copy(_:)), keyEquivalent: "")
        copyItem.isEnabled = hasSelection
        menu.addItem(copyItem)

        menu.addItem(NSMenuItem(title: "Paste", action: #selector(paste(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Paste without Formatting", action: #selector(pasteWithoutFormatting(_:)), keyEquivalent: ""))

        menu.addItem(.separator())

        let formatMenu = NSMenu(title: "Format")
        formatMenu.addItem(NSMenuItem(title: "Bold", action: #selector(toggleBold(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Italic", action: #selector(toggleItalic(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Strikethrough", action: #selector(toggleStrikethrough(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Highlight", action: #selector(toggleHighlight(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Inline Code", action: #selector(toggleInlineCode(_:)), keyEquivalent: ""))
        formatMenu.addItem(.separator())
        formatMenu.addItem(NSMenuItem(title: "Heading 1", action: #selector(makeHeading1(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Heading 2", action: #selector(makeHeading2(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Heading 3", action: #selector(makeHeading3(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Body Text", action: #selector(makeBodyText(_:)), keyEquivalent: ""))
        formatMenu.addItem(.separator())
        formatMenu.addItem(NSMenuItem(title: "Bulleted List", action: #selector(makeBullet(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Numbered List", action: #selector(makeNumbered(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Checklist", action: #selector(makeTodo(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Insert Link", action: #selector(insertLink(_:)), keyEquivalent: ""))
        formatMenu.addItem(NSMenuItem(title: "Insert Table", action: #selector(insertTable(_:)), keyEquivalent: ""))

        let formatParent = NSMenuItem(title: "Format", action: nil, keyEquivalent: "")
        formatParent.submenu = formatMenu
        menu.addItem(formatParent)

        menu.addItem(NSMenuItem(title: "Clear Formatting", action: #selector(clearFormatting(_:)), keyEquivalent: ""))

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Insert Today's Date", action: #selector(insertDate(_:)), keyEquivalent: ""))

        return menu
    }

    // MARK: - Focus

    /// Gives keyboard focus back to the editor in the main window (after the palette or find bar closes).
    static func focusInMainWindow() {
        guard let window = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) else { return }
        func find(_ view: NSView) -> EditorTextView? {
            if let editor = view as? EditorTextView { return editor }
            for sub in view.subviews { if let found = find(sub) { return found } }
            return nil
        }
        if let content = window.contentView, let editor = find(content) {
            window.makeFirstResponder(editor)
        }
    }

    /// New editors (window open, tab switch) take keyboard focus unless something else already has it.
    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        // Runs after SwiftUI's own initial focus pass, which would otherwise pick the sidebar search field.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self, weak window] in
            guard let self, let window, self.window === window else { return }
            let responder = window.firstResponder
            if responder == nil || responder === window || !(responder is NSTextView) || (responder as? NSTextView)?.isFieldEditor == true {
                window.makeFirstResponder(self)
            }
        }
    }

    // MARK: - Drawing

    public override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard selectedRanges.count == 1, let layoutManager, textContainer != nil else { return }
        let selected = selectedRange()
        guard selected.location <= nsText.length else { return }

        var lineRect: NSRect
        if selected.location == nsText.length, layoutManager.extraLineFragmentTextContainer != nil {
            lineRect = layoutManager.extraLineFragmentRect
        } else {
            let lineRange = nsText.lineRange(for: NSRange(location: selected.location, length: 0))
            let glyphRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: lineRange.location, length: min(1, lineRange.length)), actualCharacterRange: nil)
            lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphRange.location, effectiveRange: nil)
        }
        lineRect.origin.x = 0
        lineRect.origin.y += textContainerInset.height
        lineRect.size.width = bounds.width
        currentLineHighlightColor.setFill()
        lineRect.fill()
    }

    public override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
    }

    // MARK: - Mouse

    public override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if isMarkdown, event.clickCount == 1, !event.modifierFlags.contains(.shift) {
            let index = characterIndexForInsertion(at: point)
            if let flip = MarkdownStyler.checkboxToggleRange(at: index, in: nsText) {
                let current = nsText.substring(with: flip)
                replace(flip, with: current == " " ? "x" : " ", select: nil)
                return
            }
        }
        super.mouseDown(with: event)
    }

    // MARK: - Typing

    private static let pairs: [String: String] = ["(": ")", "[": "]", "{": "}", "\"": "\"", "'": "'", "`": "`"]

    public override func insertText(_ insertString: Any, replacementRange: NSRange) {
        guard let typed = (insertString as? String) ?? (insertString as? NSAttributedString)?.string else {
            super.insertText(insertString, replacementRange: replacementRange)
            return
        }

        let selection = selectedRange()
        if autoCloseBrackets, typed.count == 1, replacementRange.location == NSNotFound, language != .plainText {
            // Step over an auto-inserted closing character.
            if selection.length == 0, Self.pairs.values.contains(typed), selection.location < nsText.length,
               nsText.substring(with: NSRange(location: selection.location, length: 1)) == typed {
                setSelectedRange(NSRange(location: selection.location + 1, length: 0))
                return
            }
            if let close = Self.pairs[typed], shouldAutoPair(typed, at: selection) {
                if selection.length > 0 {
                    let inner = nsText.substring(with: selection)
                    replace(selection, with: typed + inner + close, select: NSRange(location: selection.location + 1, length: selection.length))
                } else {
                    replace(selection, with: typed + close, select: NSRange(location: selection.location + 1, length: 0))
                }
                return
            }
        }

        super.insertText(insertString, replacementRange: replacementRange)
    }

    private func shouldAutoPair(_ char: String, at selection: NSRange) -> Bool {
        if selection.length > 0 { return char != "'" || !isMarkdown }
        let next = selection.location < nsText.length ? nsText.character(at: selection.location) : 0x20
        if let scalar = UnicodeScalar(next), CharacterSet.alphanumerics.contains(scalar) { return false }
        if char == "\"" || char == "'" || char == "`" {
            if isMarkdown && char != "`" { return false }
            let prev = selection.location > 0 ? nsText.character(at: selection.location - 1) : 0x20
            if let scalar = UnicodeScalar(prev), CharacterSet.alphanumerics.contains(scalar) { return false }
        }
        return true
    }

    public override func deleteBackward(_ sender: Any?) {
        let sel = selectedRange()
        if autoCloseBrackets, sel.length == 0, sel.location > 0, sel.location < nsText.length {
            let prev = nsText.substring(with: NSRange(location: sel.location - 1, length: 1))
            let next = nsText.substring(with: NSRange(location: sel.location, length: 1))
            if Self.pairs[prev] == next {
                replace(NSRange(location: sel.location - 1, length: 2), with: "", select: NSRange(location: sel.location - 1, length: 0))
                return
            }
        }
        super.deleteBackward(sender)
    }

    public override func insertNewline(_ sender: Any?) {
        guard selectedRanges.count == 1 else { super.insertNewline(sender); return }
        let sel = selectedRange()
        let lineRange = nsText.lineRange(for: NSRange(location: sel.location, length: 0))
        let beforeCaret = nsText.substring(with: NSRange(location: lineRange.location, length: sel.location - lineRange.location))
        let indent = String(beforeCaret.prefix { $0 == " " || $0 == "\t" })

        if supportsListEditing, let item = MarkdownService.listItem(beforeCaret) {
            if item.text.trimmingCharacters(in: .whitespaces).isEmpty {
                // Enter on an empty list item ends the list (outdents first if nested).
                if item.indent > 0 {
                    let unit = beforeCaret.hasPrefix("\t") ? 1 : min(beforeCaret.prefix { $0 == " " }.count, 2)
                    replace(NSRange(location: lineRange.location, length: unit), with: "", select: NSRange(location: sel.location - unit, length: 0))
                } else {
                    replace(NSRange(location: lineRange.location, length: sel.location - lineRange.location), with: "", select: nil)
                }
                return
            }
            var marker: String
            if item.ordered {
                let number = Int(beforeCaret.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber }) ?? 1
                marker = "\(number + 1). "
            } else {
                marker = String(beforeCaret.trimmingCharacters(in: .whitespaces).prefix(1)) + " "
            }
            if item.task != nil { marker += "[ ] " }
            insertPlain("\n" + indent + marker)
            return
        }
        if supportsListEditing, beforeCaret.trimmingCharacters(in: .whitespaces).hasPrefix(">") {
            if beforeCaret.trimmingCharacters(in: .whitespaces) == ">" {
                replace(NSRange(location: lineRange.location, length: sel.location - lineRange.location), with: "", select: nil)
            } else {
                insertPlain("\n" + indent + "> ")
            }
            return
        }

        if !isMarkdown && language != .plainText {
            let trimmed = beforeCaret.trimmingCharacters(in: .whitespaces)
            let unit = indentUnit
            let opensBlock = trimmed.hasSuffix("{") || trimmed.hasSuffix("[") || trimmed.hasSuffix("(") || (language == .python && trimmed.hasSuffix(":"))
            if opensBlock {
                let next = sel.location < nsText.length ? nsText.substring(with: NSRange(location: sel.location, length: 1)) : ""
                if ["}", "]", ")"].contains(next) {
                    let insert = "\n" + indent + unit + "\n" + indent
                    replace(sel, with: insert, select: NSRange(location: sel.location + 1 + (indent + unit as NSString).length, length: 0))
                } else {
                    insertPlain("\n" + indent + unit)
                }
                return
            }
        }
        insertPlain("\n" + indent)
    }

    private var indentUnit: String {
        if supportsListEditing { return "  " }
        if string.contains("\n\t") { return "\t" }
        return language == .json || language == .html || language == .javascript || language == .css ? "  " : "    "
    }

    public override func insertTab(_ sender: Any?) {
        let sel = selectedRange()
        let lines = nsText.lineRange(for: sel)
        let multiLine = nsText.substring(with: sel).contains("\n")
        if multiLine || (supportsListEditing && MarkdownService.listItem(nsText.substring(with: lines)) != nil) {
            indentLines(sender)
        } else if language != .plainText {
            insertPlain(indentUnit)
        } else {
            super.insertTab(sender)
        }
    }

    public override func insertBacktab(_ sender: Any?) {
        outdentLines(sender)
    }

    public override func cancelOperation(_ sender: Any?) {
        super.cancelOperation(sender)
    }

    // MARK: - Edit helpers (all undoable)

    private func insertPlain(_ text: String) {
        let sel = selectedRange()
        replace(sel, with: text, select: NSRange(location: sel.location + (text as NSString).length, length: 0))
    }

    func replace(_ range: NSRange, with text: String, select: NSRange?) {
        guard shouldChangeText(in: range, replacementString: text) else { return }
        textStorage?.replaceCharacters(in: range, with: text)
        didChangeText()
        if let select {
            setSelectedRange(select)
            scrollRangeToVisible(select)
        }
    }

    /// Range covering all whole lines touched by the selection (without the final newline of the document).
    private func selectedLineBlock() -> NSRange {
        let sel = selectedRanges.map(\.rangeValue).reduce(selectedRange()) { NSUnionRange($0, $1) }
        var adjusted = sel
        // A selection ending at the start of a line doesn't include that line.
        if adjusted.length > 0, NSMaxRange(adjusted) <= nsText.length, NSMaxRange(adjusted) > 0,
           nsText.character(at: NSMaxRange(adjusted) - 1) == 0x0A {
            adjusted.length -= 1
        }
        return nsText.lineRange(for: adjusted)
    }

    /// Applies `transform` to each line of the selected block.
    /// Preserves a 0-length caret when no text was selected so typing or hitting Enter doesn't overwrite the line.
    private func transformLines(_ transform: ([String]) -> [String]) {
        let initialSelection = selectedRange()
        let block = selectedLineBlock()
        var text = nsText.substring(with: block)
        let hadNewline = text.hasSuffix("\n")
        if hadNewline { text.removeLast() }
        let oldLength = (text as NSString).length
        let newBody = transform(text.components(separatedBy: "\n")).joined(separator: "\n")
        let newBodyLength = (newBody as NSString).length
        let newText = hadNewline ? newBody + "\n" : newBody

        let nextSelection: NSRange
        if initialSelection.length == 0 {
            let delta = newBodyLength - oldLength
            let offsetInBlock = max(0, initialSelection.location - block.location)
            let target = min(block.location + newBodyLength, max(block.location, block.location + offsetInBlock + delta))
            nextSelection = NSRange(location: target, length: 0)
        } else {
            nextSelection = NSRange(location: block.location, length: max(0, newBodyLength))
        }

        replace(block, with: newText, select: nextSelection)
    }

    // MARK: - Line commands (Notepad++)

    @objc func goToLine(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Go to Line"
        alert.informativeText = "Enter a line number (or line:column)."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        field.placeholderString = "e.g. 42 or 42:7"
        alert.accessoryView = field
        alert.addButton(withTitle: "Go")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let parts = field.stringValue.split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard let line = parts.first else { return }
        var location = 0
        var current = 1
        while current < line, location < nsText.length {
            let nl = nsText.range(of: "\n", range: NSRange(location: location, length: nsText.length - location))
            if nl.location == NSNotFound { break }
            location = nl.location + 1
            current += 1
        }
        let lineEnd = NSMaxRange(nsText.lineRange(for: NSRange(location: location, length: 0)))
        let column = parts.count > 1 ? max(1, parts[1]) - 1 : 0
        let target = NSRange(location: min(location + column, lineEnd, nsText.length), length: 0)
        setSelectedRange(target)
        scrollRangeToVisible(target)
        window?.makeFirstResponder(self)
    }

    private var commentSyntax: (prefix: String, suffix: String)? {
        switch language {
        case .swift, .javascript: return ("// ", "")
        case .python, .bash: return ("# ", "")
        case .sql: return ("-- ", "")
        case .css: return ("/* ", " */")
        case .html, .markdown: return ("<!-- ", " -->")
        default: return nil
        }
    }

    @objc func toggleLineComment(_ sender: Any?) {
        guard let syntax = commentSyntax else { NSSound.beep(); return }
        transformLines { lines in
            let nonEmpty = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            let trimmedPrefix = syntax.prefix.trimmingCharacters(in: .whitespaces)
            let allCommented = !nonEmpty.isEmpty && nonEmpty.allSatisfy { $0.trimmingCharacters(in: .whitespaces).hasPrefix(trimmedPrefix) }
            let minIndent = nonEmpty.map { $0.prefix { $0 == " " || $0 == "\t" }.count }.min() ?? 0
            return lines.map { line in
                guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return line }
                if allCommented {
                    var l = line
                    if let r = l.range(of: syntax.prefix) ?? l.range(of: trimmedPrefix) { l.removeSubrange(r) }
                    let trimmedSuffix = syntax.suffix.trimmingCharacters(in: .whitespaces)
                    if !trimmedSuffix.isEmpty, let r = l.range(of: syntax.suffix, options: .backwards) ?? l.range(of: trimmedSuffix, options: .backwards) {
                        l.removeSubrange(r)
                    }
                    return l
                }
                let idx = line.index(line.startIndex, offsetBy: minIndent)
                return String(line[..<idx]) + syntax.prefix + String(line[idx...]) + syntax.suffix
            }
        }
    }

    @objc func duplicateLines(_ sender: Any?) {
        let block = selectedLineBlock()
        let text = nsText.substring(with: block)
        let sel = selectedRange()
        // The copy goes below and the selection moves with it, like Notepad++/Xcode.
        if text.hasSuffix("\n") {
            replace(NSRange(location: NSMaxRange(block), length: 0), with: text,
                    select: NSRange(location: sel.location + block.length, length: sel.length))
        } else {
            replace(NSRange(location: NSMaxRange(block), length: 0), with: "\n" + text,
                    select: NSRange(location: sel.location + block.length + 1, length: sel.length))
        }
    }

    @objc func deleteLines(_ sender: Any?) {
        var block = selectedLineBlock()
        if NSMaxRange(block) == nsText.length, block.location > 0, !nsText.substring(with: block).hasSuffix("\n") {
            block = NSRange(location: block.location - 1, length: block.length + 1) // remove the preceding newline instead
        }
        replace(block, with: "", select: NSRange(location: min(block.location, nsText.length - block.length), length: 0))
    }

    @objc func moveLinesUp(_ sender: Any?) { moveLines(up: true) }
    @objc func moveLinesDown(_ sender: Any?) { moveLines(up: false) }

    private func moveLines(up: Bool) {
        let block = selectedLineBlock()
        let sel = selectedRange()
        if up {
            guard block.location > 0 else { NSSound.beep(); return }
            let prev = nsText.lineRange(for: NSRange(location: block.location - 1, length: 0))
            var blockText = nsText.substring(with: block)
            var prevText = nsText.substring(with: prev)
            if !blockText.hasSuffix("\n") { blockText += "\n"; prevText.removeLast() } // block was the last line
            let combined = NSRange(location: prev.location, length: NSMaxRange(block) - prev.location)
            replace(combined, with: blockText + prevText, select: NSRange(location: sel.location - prev.length, length: sel.length))
        } else {
            guard NSMaxRange(block) < nsText.length else { NSSound.beep(); return }
            let next = nsText.lineRange(for: NSRange(location: NSMaxRange(block), length: 0))
            var blockText = nsText.substring(with: block)
            var nextText = nsText.substring(with: next)
            if !nextText.hasSuffix("\n") { nextText += "\n"; blockText.removeLast() } // next was the last line
            let combined = NSRange(location: block.location, length: NSMaxRange(next) - block.location)
            replace(combined, with: nextText + blockText, select: NSRange(location: sel.location + (nextText as NSString).length, length: sel.length))
        }
    }

    @objc func indentLines(_ sender: Any?) {
        let unit = indentUnit
        transformLines { $0.map { $0.isEmpty ? $0 : unit + $0 } }
    }

    @objc func outdentLines(_ sender: Any?) {
        let width = indentUnit == "\t" ? 1 : (indentUnit as NSString).length
        transformLines { lines in
            lines.map { line in
                if line.hasPrefix("\t") { return String(line.dropFirst()) }
                let spaces = line.prefix { $0 == " " }.count
                return String(line.dropFirst(min(spaces, width)))
            }
        }
    }

    private func wordRange(at location: Int) -> NSRange {
        selectionRange(forProposedRange: NSRange(location: location, length: 0), granularity: .selectByWord)
    }

    // MARK: - Markdown formatting (Notion-style)

    private func toggleWrap(_ marker: String) {
        let markerLength = (marker as NSString).length
        replaceEachSelectionWrapping(marker: marker, markerLength: markerLength)
    }

    private func replaceEachSelectionWrapping(marker: String, markerLength: Int) {
        var sel = selectedRange()
        if sel.length == 0 {
            let word = wordRange(at: sel.location)
            if word.length > 0 && !nsText.substring(with: word).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { sel = word }
        }
        let inner = nsText.substring(with: sel)
        // Unwrap if already wrapped (either inside or just outside the selection).
        if inner.hasPrefix(marker), inner.hasSuffix(marker), (inner as NSString).length >= markerLength * 2 {
            let stripped = String(inner.dropFirst(marker.count).dropLast(marker.count))
            replace(sel, with: stripped, select: NSRange(location: sel.location, length: (stripped as NSString).length))
            return
        }
        if sel.location >= markerLength, NSMaxRange(sel) + markerLength <= nsText.length,
           nsText.substring(with: NSRange(location: sel.location - markerLength, length: markerLength)) == marker,
           nsText.substring(with: NSRange(location: NSMaxRange(sel), length: markerLength)) == marker {
            let outer = NSRange(location: sel.location - markerLength, length: sel.length + markerLength * 2)
            replace(outer, with: inner, select: NSRange(location: outer.location, length: sel.length))
            return
        }
        replace(sel, with: marker + inner + marker, select: NSRange(location: sel.location + markerLength, length: sel.length))
    }

    @objc func toggleBold(_ sender: Any?) { toggleWrap("**") }
    @objc func toggleItalic(_ sender: Any?) { toggleWrap("*") }
    @objc func toggleStrikethrough(_ sender: Any?) { toggleWrap("~~") }
    @objc func toggleHighlight(_ sender: Any?) { toggleWrap("==") }
    @objc func toggleInlineCode(_ sender: Any?) { toggleWrap("`") }

    @objc func insertLink(_ sender: Any?) {
        let sel = selectedRange()
        let label = sel.length > 0 ? nsText.substring(with: sel) : "link"
        let pasteboard = NSPasteboard.general.string(forType: .string) ?? ""
        let url = pasteboard.hasPrefix("http") && !pasteboard.contains(" ") ? pasteboard : "https://"
        let text = "[\(label)](\(url))"
        let urlStart = sel.location + (label as NSString).length + 3
        replace(sel, with: text, select: NSRange(location: urlStart, length: (url as NSString).length))
    }

    /// Replaces the block-level prefix (heading, list, quote, to-do) of each selected line.
    private func setLinePrefix(_ prefix: String, numbered: Bool = false) {
        transformLines { lines in
            var n = 0
            let nonEmptyLines = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            let allHave = !nonEmptyLines.isEmpty && nonEmptyLines.allSatisfy {
                Self.stripBlockPrefix($0).prefix == prefix || (numbered && Self.stripBlockPrefix($0).isNumbered)
            }
            return lines.map { line in
                guard !line.trimmingCharacters(in: .whitespaces).isEmpty || lines.count == 1 else { return line }
                let parts = Self.stripBlockPrefix(line)
                if allHave && !prefix.isEmpty { return parts.indent + parts.body } // toggle off
                n += 1
                return parts.indent + (numbered ? "\(n). " : prefix) + parts.body
            }
        }
    }

    static func stripBlockPrefix(_ line: String) -> (indent: String, prefix: String, body: String, isNumbered: Bool) {
        let indent = String(line.prefix { $0 == " " || $0 == "\t" })
        var body = String(line.dropFirst(indent.count))
        let patterns = ["^#{1,6} ", "^[-*+] \\[[ xX]\\] ", "^[-*+] ", "^\\d+[.)] ", "^> "]
        for pattern in patterns {
            if let r = body.range(of: pattern, options: .regularExpression) {
                let prefix = String(body[r])
                body.removeSubrange(r)
                let normalized = prefix.hasPrefix("- [") || prefix.hasPrefix("* [") ? "- [ ] " : prefix
                return (indent, normalized, body, pattern == "^\\d+[.)] ")
            }
        }
        return (indent, "", body, false)
    }

    @objc func makeBodyText(_ sender: Any?) { transformLines { $0.map { let p = Self.stripBlockPrefix($0); return p.indent + p.body } } }
    @objc func makeHeading1(_ sender: Any?) { setLinePrefix("# ") }
    @objc func makeHeading2(_ sender: Any?) { setLinePrefix("## ") }
    @objc func makeHeading3(_ sender: Any?) { setLinePrefix("### ") }
    @objc func makeHeading4(_ sender: Any?) { setLinePrefix("#### ") }
    @objc func makeHeading5(_ sender: Any?) { setLinePrefix("##### ") }
    @objc func makeHeading6(_ sender: Any?) { setLinePrefix("###### ") }
    @objc func makeTodo(_ sender: Any?) { setLinePrefix("- [ ] ") }
    @objc func makeBullet(_ sender: Any?) { setLinePrefix("- ") }
    @objc func makeNumbered(_ sender: Any?) { setLinePrefix("1. ", numbered: true) }
    @objc func makeQuote(_ sender: Any?) { setLinePrefix("> ") }

    /// Strips heading/list prefixes and inline Markdown markers (`**`, `__`, `*`, `_`, `~~`, `==`, `` ` ``, links) from the selected lines.
    @objc func clearFormatting(_ sender: Any?) {
        transformLines { lines in
            lines.map { line in
                let p = Self.stripBlockPrefix(line)
                var cleaned = p.body
                if let regex = try? NSRegularExpression(pattern: "\\[([^\\]]+)\\]\\([^\\)]+\\)") {
                    let range = NSRange(location: 0, length: (cleaned as NSString).length)
                    cleaned = regex.stringByReplacingMatches(in: cleaned, range: range, withTemplate: "$1")
                }
                for marker in ["***", "**", "__", "~~", "==", "`", "*"] {
                    cleaned = cleaned.replacingOccurrences(of: marker, with: "")
                }
                if let underscoreItalic = try? NSRegularExpression(pattern: "(?<!\\w)_([^_]+)_(?!\\w)") {
                    let range = NSRange(location: 0, length: (cleaned as NSString).length)
                    cleaned = underscoreItalic.stringByReplacingMatches(in: cleaned, range: range, withTemplate: "$1")
                }
                return p.indent + cleaned
            }
        }
    }

    @objc func insertTable2x2(_ sender: Any?) {
        insertBlock("| Column 1 | Column 2 |\n| --- | --- |\n|  |  |\n", selectOffset: 2, selectLength: 8)
    }

    @objc func insertTable4x4(_ sender: Any?) {
        insertBlock("| Column 1 | Column 2 | Column 3 | Column 4 |\n| --- | --- | --- | --- |\n|  |  |  |  |\n|  |  |  |  |\n|  |  |  |  |\n", selectOffset: 2, selectLength: 8)
    }

    @objc func sortLinesAscending(_ sender: Any?) {
        transformLines { $0.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending } }
    }

    @objc func deduplicateSelectedLines(_ sender: Any?) {
        transformLines { lines in
            var seen = Set<String>()
            return lines.filter { seen.insert($0).inserted }
        }
    }

    @objc func trimWhitespace(_ sender: Any?) {
        transformLines { lines in
            lines.map { $0.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression) }
        }
    }

    @objc func uppercaseSelected(_ sender: Any?) {
        let sel = selectedRange().length > 0 ? selectedRange() : selectedLineBlock()
        let updated = nsText.substring(with: sel).uppercased()
        replace(sel, with: updated, select: sel)
    }

    @objc func lowercaseSelected(_ sender: Any?) {
        let sel = selectedRange().length > 0 ? selectedRange() : selectedLineBlock()
        let updated = nsText.substring(with: sel).lowercased()
        replace(sel, with: updated, select: sel)
    }

    @objc func titleCaseSelected(_ sender: Any?) {
        let sel = selectedRange().length > 0 ? selectedRange() : selectedLineBlock()
        let updated = nsText.substring(with: sel).capitalized
        replace(sel, with: updated, select: sel)
    }

    @objc func toggleCheckbox(_ sender: Any?) {
        transformLines { lines in
            lines.map { line in
                if let r = line.range(of: "^(\\s*[-*+] )\\[ \\]", options: .regularExpression) {
                    return line.replacingCharacters(in: r, with: line[r].replacingOccurrences(of: "[ ]", with: "[x]"))
                }
                if let r = line.range(of: "^(\\s*[-*+] )\\[[xX]\\]", options: .regularExpression) {
                    return line.replacingCharacters(in: r, with: line[r].replacingOccurrences(of: "[x]", with: "[ ]").replacingOccurrences(of: "[X]", with: "[ ]"))
                }
                let p = Self.stripBlockPrefix(line)
                return p.indent + "- [ ] " + p.body
            }
        }
    }

    @objc func insertTable(_ sender: Any?) {
        insertBlock("| Column 1 | Column 2 | Column 3 |\n| --- | --- | --- |\n|  |  |  |\n|  |  |  |\n", selectOffset: 2, selectLength: 8)
    }

    @objc func insertDivider(_ sender: Any?) { insertBlock("---\n", selectOffset: 4, selectLength: 0) }

    @objc func insertDate(_ sender: Any?) {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        insertPlain(formatter.string(from: Date()))
    }

    /// Inserts a block on its own line (replacing a lone "/" trigger if present).
    private func insertBlock(_ block: String, selectOffset: Int, selectLength: Int) {
        let sel = selectedRange()
        let line = nsText.lineRange(for: NSRange(location: sel.location, length: 0))
        let lineText = nsText.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines)
        let replaceRange: NSRange
        var text = block
        if lineText.isEmpty || lineText == "/" {
            var r = line
            if r.length > 0, nsText.character(at: NSMaxRange(r) - 1) == 0x0A { r.length -= 1 }
            replaceRange = r
            if text.hasSuffix("\n") && NSMaxRange(line) < nsText.length { text.removeLast() }
        } else {
            replaceRange = NSRange(location: NSMaxRange(line), length: 0)
            if !nsText.substring(with: line).hasSuffix("\n") { text = "\n" + text }
        }
        let base = replaceRange.location + (text.hasPrefix("\n") && !block.hasPrefix("\n") ? 1 : 0)
        replace(replaceRange, with: text, select: NSRange(location: min(base + selectOffset, replaceRange.location + (text as NSString).length), length: selectLength))
    }

}
#endif
