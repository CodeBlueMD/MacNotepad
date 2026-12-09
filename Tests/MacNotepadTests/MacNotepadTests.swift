import XCTest
@testable import MacNotepad

final class MacNotepadTests: XCTestCase {
    func testDefaultSaveLocationUnderDocuments() {
        let prefs = EditorPreferences()
        XCTAssertTrue(prefs.defaultSaveDirectoryPath.hasSuffix("/Documents/MacNotepad"))
    }

    func testQuickSaveToDefaultDirectory() throws {
        let prefs = EditorPreferences(
            defaultSaveDirectoryPath: NSTemporaryDirectory() + "MacNotepadTestDocs",
            autoCreateDefaultSaveFolder: true
        )
        var tab = DocumentTab(title: "scratch-note", content: "Hello MacNotepad", isDirty: true, language: .markdown)
        let savedURL = try SessionManager.shared.quickSaveToDefaultDirectory(tab: &tab, preferences: prefs)
        XCTAssertTrue(FileManager.default.fileExists(atPath: savedURL.path))
        XCTAssertEqual(savedURL.lastPathComponent, "scratch-note.md")
        XCTAssertFalse(tab.isDirty)
        try? FileManager.default.removeItem(at: savedURL.deletingLastPathComponent())
        _ = prefs
    }

    func testRegexFindAndReplace() {
        let sample = "user_01\nuser_02\nadmin_01"
        let opts = SearchOptions(query: "user_(\\d+)", replacement: "member-$1", useRegex: true)
        let matches = SearchEngine.findMatches(in: sample, options: opts)
        XCTAssertEqual(matches.count, 2)

        let replaced = SearchEngine.replaceAll(in: sample, options: opts)
        XCTAssertEqual(replaced.replacementsCount, 2)
        XCTAssertTrue(replaced.updatedText.contains("member-01"))
    }

    func testSingleMatchReplace() {
        let sample = "hello world hello"
        let matches = SearchEngine.findMatches(in: sample, options: SearchOptions(query: "hello"))
        XCTAssertEqual(matches.count, 2)
        let singleReplaced = SearchEngine.replace(in: sample, targetRange: matches[0].range, with: "greetings")
        XCTAssertEqual(singleReplaced, "greetings world hello")
    }

    func testLineAndColumnLookup() {
        let text = "ab\ncde\n" as NSString
        XCTAssertEqual(TextMetrics.lineAndColumn(at: 0, in: text).line, 1)
        XCTAssertEqual(TextMetrics.lineAndColumn(at: 5, in: text).line, 2)
        XCTAssertEqual(TextMetrics.lineAndColumn(at: 5, in: text).column, 3)
        XCTAssertEqual(TextMetrics.lineAndColumn(at: 7, in: text).line, 3)
        XCTAssertEqual(TextMetrics.lineAndColumn(at: 7, in: text).column, 1)
    }

    func testFindInFiles() throws {
        let text = """
        class Engine {
            func run() {
                print("ok")
            }
        }
        """
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        try text.write(to: tempDir.appendingPathComponent("Engine.txt"), atomically: true, encoding: .utf8)
        let matches = SearchEngine.findInFiles(directoryURL: tempDir, options: SearchOptions(query: "func run"))
        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches.first?.lineNumber, 2)
    }

    #if canImport(AppKit)
    func testRichPasteConverterPreservesFormatting() {
        let html = """
        <html><body>
        <h1>Project Plan</h1>
        <p>This is <b>bold</b>, <i>italic</i>, <s>old</s>, and a <a href="https://example.com">link</a>.</p>
        </body></html>
        """
        let data = Data(html.utf8)
        let attributed = try? NSAttributedString(
            data: data,
            options: [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue
            ],
            documentAttributes: nil
        )
        XCTAssertNotNil(attributed)
        let markdown = RichPasteConverter.markdown(from: attributed!)
        XCTAssertTrue(markdown.contains("# Project Plan"), "Expected H1 heading, got: \(markdown)")
        XCTAssertTrue(markdown.contains("**bold**"), "Expected bold, got: \(markdown)")
        XCTAssertTrue(markdown.contains("*italic*"), "Expected italic, got: \(markdown)")
        XCTAssertTrue(markdown.contains("~~old~~"), "Expected strikethrough, got: \(markdown)")
        XCTAssertTrue(markdown.contains("[link](https://example.com"), "Expected link, got: \(markdown)")
    }

    func testEditorBulletListAndEnterContinuation() {
        let editor = EditorTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        editor.language = .markdown
        editor.string = ""
        editor.setSelectedRange(NSRange(location: 0, length: 0))

        // 1. Click Bulleted List on empty line -> inserts "- " with 0-length caret at end
        editor.makeBullet(nil)
        XCTAssertEqual(editor.string, "- ")
        XCTAssertEqual(editor.selectedRange(), NSRange(location: 2, length: 0))

        // 2. Type item and press Enter -> continues bullet on next line
        editor.insertText("First item", replacementRange: NSRange(location: NSNotFound, length: 0))
        editor.insertNewline(nil)
        XCTAssertEqual(editor.string, "- First item\n- ")
        XCTAssertEqual(editor.selectedRange(), NSRange(location: (editor.string as NSString).length, length: 0))

        // 3. Type second item, then press Enter on normal line after clearing bullet
        editor.insertText("Second item", replacementRange: NSRange(location: NSNotFound, length: 0))
        editor.clearFormatting(nil)
        XCTAssertEqual(editor.string, "- First item\nSecond item")
        editor.insertNewline(nil)
        XCTAssertEqual(editor.string, "- First item\nSecond item\n")

        // 4. Even in Plain Text with liveMarkdownFormattingEnabled = false, bullets continue on Enter and indent on Tab
        editor.language = .plainText
        editor.liveMarkdownFormattingEnabled = false
        editor.string = "- 12"
        editor.setSelectedRange(NSRange(location: 4, length: 0))
        editor.insertNewline(nil)
        XCTAssertEqual(editor.string, "- 12\n- ")
        editor.insertTab(nil)
        XCTAssertEqual(editor.string, "- 12\n  - ")
    }
    #endif
}
