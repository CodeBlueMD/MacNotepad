#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Windows 11 Notepad for macOS — featuring the authentic Windows 11 Notepad integrated tab titlebar
/// and connected File/Edit/View + Rich Formatting + Writing Tools toolbar.
public struct MainWorkspaceView: View {
    @ObservedObject private var store = WorkspaceStore.shared
    @State private var dropTargetTabID: UUID?

    public init() {}

    private var activeTab: DocumentTab? { store.activeTab }

    private func binding(forTabID id: UUID, fallback: DocumentTab) -> Binding<DocumentTab> {
        Binding(
            get: {
                store.tabs.first(where: { $0.id == id }) ?? fallback
            },
            set: { updated in
                guard let i = store.tabs.firstIndex(where: { $0.id == id }) else { return }
                store.tabs[i] = updated
            }
        )
    }
    private var isFocusMode: Bool { store.focusMode }

    private var activeMatches: [SearchMatch] {
        guard let tab = activeTab, store.showFindBar, !store.searchOptions.query.isEmpty else { return [] }
        return SearchEngine.findMatches(in: tab.content, options: store.searchOptions)
    }

    private func focusedRange(in matches: [SearchMatch]) -> NSRange? {
        guard !matches.isEmpty else { return nil }
        let safeIdx = min(max(0, store.currentMatchIndex), matches.count - 1)
        return matches[safeIdx].range
    }

    public var body: some View {
        let matches = activeMatches

        VStack(spacing: 0) {
            if !isFocusMode {
                NotepadTopChromeView(store: store)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if let tab = activeTab, store.externallyChangedTabIDs.contains(tab.id) {
                externalChangeBanner(for: tab)
            }

            ZStack(alignment: .topTrailing) {
                if let tab = activeTab {
                    CodeEditorView(
                        tab: binding(forTabID: tab.id, fallback: tab),
                        preferences: store.preferences,
                        searchHighlights: matches.map(\.range),
                        focusedMatchRange: focusedRange(in: matches)
                    )
                    .id(tab.id)
                    .frame(maxWidth: isFocusMode ? 880 : .infinity)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Color.clear
                }

                if store.showFindBar {
                    NotepadFindBarView(store: store, matchCount: matches.count)
                        .padding(.top, 8)
                        .padding(.trailing, 16)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }

            if !isFocusMode {
                NotepadStatusBarView(store: store)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background(themeBackgroundColor)
        .preferredColorScheme(preferredScheme)
        .ignoresSafeArea(.container, edges: .top)
        .sheet(isPresented: $store.showSettingsSheet) {
            NotepadSettingsSheet(store: store)
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleFileDrop(providers)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: isFocusMode)
    }

    private var preferredScheme: ColorScheme? {
        switch store.preferences.theme {
        case .darkMica, .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }

    private var themeBackgroundColor: Color {
        switch store.preferences.theme {
        case .darkMica: Color(red: 0.10, green: 0.106, blue: 0.125)
        case .dark: Color(red: 0.10, green: 0.10, blue: 0.10)
        case .light: Color(red: 0.985, green: 0.985, blue: 0.992)
        case .system: Color(NSColor.textBackgroundColor)
        }
    }

    private func externalChangeBanner(for tab: DocumentTab) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text("“\(tab.title)” was modified outside MacNotepad.")
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Button("Reload from Disk") { store.reloadTab(tab.id) }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            Button("Keep My Changes") { store.keepLocalVersion(tab.id) }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.yellow.opacity(0.15))
        .overlay(Rectangle().frame(height: 0.5).foregroundStyle(Color.yellow.opacity(0.3)), alignment: .bottom)
    }

    private func handleFileDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                guard let data = item as? Data,
                      let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                Task { @MainActor in
                    store.open(urls: [url])
                }
            }
        }
        return true
    }
}

// MARK: - Windows 11 Notepad Top Chrome (Row 1: Titlebar Tabs + Row 2: Connected Menu & Formatting Bar)

struct NotepadTopChromeView: View {
    @ObservedObject var store: WorkspaceStore
    @State private var hoveredTabID: UUID?

    private var isDark: Bool {
        store.preferences.theme.isDark
    }

    /// Top window rail behind inactive tabs (Mica blue-gray tint in light mode, deep slate in dark mode).
    private var railBackgroundColor: Color {
        isDark
            ? Color(red: 0.082, green: 0.090, blue: 0.110)
            : Color(red: 0.845, green: 0.872, blue: 0.910)
    }

    /// Shared surface color of the active tab AND the second row toolbar so they merge seamlessly.
    private var activeSurfaceColor: Color {
        isDark
            ? Color(red: 0.145, green: 0.157, blue: 0.188)
            : Color(red: 0.933, green: 0.945, blue: 0.965)
    }

    private var subtleBorderColor: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.11)
    }

    private var primaryControlColor: Color {
        isDark ? Color.white.opacity(0.88) : Color.black.opacity(0.82)
    }

    private var secondaryControlColor: Color {
        isDark ? Color.white.opacity(0.60) : Color.black.opacity(0.55)
    }

    var body: some View {
        VStack(spacing: 0) {
            tabTitleBarRow
            menuAndFormattingToolbarRow
        }
    }

    // MARK: Row 1 — Title Bar with Notepad Icon, Raised Active Tab, and '+' Button

    private var tabTitleBarRow: some View {
        HStack(alignment: .bottom, spacing: 0) {
            // Space for macOS traffic lights + Windows 11 Notepad app icon
            HStack(spacing: 10) {
                Spacer().frame(width: 68)
                WindowsNotepadAppIcon()
                    .frame(width: 18, height: 18)
            }
            .padding(.bottom, 8)
            .padding(.trailing, 8)

            // Horizontal scrollable tabs sitting flush with the bottom of Row 1
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(store.tabs) { tab in
                        let isActive = (tab.id == (store.activeTabID ?? store.tabs.first?.id))
                        let isHovered = (hoveredTabID == tab.id)

                        HStack(spacing: 8) {
                            Text(tab.title)
                                .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                                .foregroundStyle(isActive ? primaryControlColor : secondaryControlColor)
                                .lineLimit(1)

                            Spacer(minLength: 16)

                            if tab.isDirty {
                                Circle()
                                    .fill(Color.accentColor)
                                    .frame(width: 6, height: 6)
                                    .help("Unsaved changes")
                            }

                            Button {
                                store.closeTab(tab.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(isActive ? primaryControlColor.opacity(0.8) : secondaryControlColor)
                                    .frame(width: 18, height: 18)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(isHovered ? Color.primary.opacity(0.08) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help("Close Tab (⌘W)")
                        }
                        .padding(.horizontal, 14)
                        .frame(minWidth: 165, maxWidth: 230, minHeight: 33, maxHeight: 33)
                        .background(
                            Group {
                                if isActive {
                                    UnevenRoundedRectangle(
                                        topLeadingRadius: 8,
                                        bottomLeadingRadius: 0,
                                        bottomTrailingRadius: 0,
                                        topTrailingRadius: 8,
                                        style: .continuous
                                    )
                                    .fill(activeSurfaceColor)
                                } else if isHovered {
                                    UnevenRoundedRectangle(
                                        topLeadingRadius: 7,
                                        bottomLeadingRadius: 0,
                                        bottomTrailingRadius: 0,
                                        topTrailingRadius: 7,
                                        style: .continuous
                                    )
                                    .fill(Color.primary.opacity(0.05))
                                } else {
                                    Color.clear
                                }
                            }
                        )
                        .overlay(alignment: .trailing) {
                            if !isActive {
                                Rectangle()
                                    .fill(subtleBorderColor)
                                    .frame(width: 1, height: 16)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            store.activeTabID = tab.id
                        }
                        .onHover { hovering in
                            hoveredTabID = hovering ? tab.id : nil
                        }
                    }

                    // '+' New Tab button right after the last tab
                    Button {
                        _ = store.newTab(title: store.tabs.isEmpty ? "Untitled" : nil)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(primaryControlColor.opacity(0.8))
                            .frame(width: 28, height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.primary.opacity(0.04))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("New Tab (⌘N)")
                    .padding(.leading, 6)
                    .padding(.bottom, 2)
                }
                .padding(.top, 6)
            }

            Spacer(minLength: 24)
        }
        .frame(height: 39)
        .background(railBackgroundColor)
    }

    // MARK: Row 2 — Connected Menu (File / Edit / View), Center Formatting Bar, & Right Tool Icons

    private var menuAndFormattingToolbarRow: some View {
        HStack(spacing: 0) {
            // 1. Left Menu Items: File   Edit   View
            HStack(spacing: 4) {
                fileMenuButton
                editMenuButton
                viewMenuButton
            }

            Spacer(minLength: 16)

            // 2. Center Formatting Toolbar: H1 ⌄ | ≡ ⌄ | B | I | S | 🔗 | ⊞ ⌄ | Aa✓
            HStack(spacing: 6) {
                headingMenuButton
                listMenuButton

                toolbarDivider

                // Bold (B)
                Button {
                    sendEditorAction(#selector(EditorTextView.toggleBold(_:)))
                } label: {
                    Text("B")
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(primaryControlColor)
                        .frame(width: 28, height: 26)
                }
                .buttonStyle(NotepadToolbarButtonStyle())
                .help("Bold (⌘B)")

                // Italic (I)
                Button {
                    sendEditorAction(#selector(EditorTextView.toggleItalic(_:)))
                } label: {
                    Text("I")
                        .font(.system(size: 13.5, weight: .regular, design: .serif).italic())
                        .foregroundStyle(primaryControlColor)
                        .frame(width: 28, height: 26)
                }
                .buttonStyle(NotepadToolbarButtonStyle())
                .help("Italic (⌘I)")

                // Strikethrough (S)
                Button {
                    sendEditorAction(#selector(EditorTextView.toggleStrikethrough(_:)))
                } label: {
                    Image(systemName: "strikethrough")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(primaryControlColor)
                        .frame(width: 28, height: 26)
                }
                .buttonStyle(NotepadToolbarButtonStyle())
                .help("Strikethrough (⇧⌘X)")

                // Link (🔗)
                Button {
                    sendEditorAction(#selector(EditorTextView.insertLink(_:)))
                } label: {
                    Image(systemName: "link")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(primaryControlColor)
                        .frame(width: 28, height: 26)
                }
                .buttonStyle(NotepadToolbarButtonStyle())
                .help("Insert Link (⌘K)")

                // Table (⊞ ⌄)
                tableMenuButton

                // Clear Formatting / Aa✓
                Button {
                    sendEditorAction(#selector(EditorTextView.clearFormatting(_:)))
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        Text("Aa")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(primaryControlColor)
                            .padding(.trailing, 3)
                        Image(systemName: "checkmark")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(primaryControlColor)
                    }
                    .frame(width: 30, height: 26)
                }
                .buttonStyle(NotepadToolbarButtonStyle())
                .help("Clear Formatting")
            }

            Spacer(minLength: 16)

            // 3. Right Tool Icons: 🪄 ⌄ (Writing/Text Tools) | 📣• (Quick Save/Actions) | 📓 (Spell/Markdown) | ⚙️ (Settings)
            HStack(spacing: 6) {
                writingToolsMenuButton

                // Megaphone with blue dot (Quick Save & Find)
                Menu {
                    Button("Quick Save to ~/Documents/MacNotepad (⌘S)") { store.save() }
                    Button("Find & Replace… (⌘F)") { withAnimation { store.showFindBar.toggle() } }
                    Divider()
                    Button("Reveal Notes Folder in Finder") {
                        NSWorkspace.shared.open(store.notesDirectory)
                    }
                    Button("Copy File Path") { store.copyActiveFilePath() }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "megaphone")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(primaryControlColor)
                        Circle()
                            .fill(Color.blue)
                            .frame(width: 5.5, height: 5.5)
                            .offset(x: 2, y: -2)
                    }
                    .frame(width: 28, height: 26)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Quick Save & Actions")

                // Notebook / Spellcheck & Markdown toggle icon
                Menu {
                    Toggle("Live Markdown Styling", isOn: $store.preferences.liveMarkdownStyling)
                    Toggle("Continuous Spell Checking", isOn: $store.preferences.spellCheckEnabled)
                    Toggle("Auto-close Brackets & Quotes", isOn: $store.preferences.autoCloseBrackets)
                    Divider()
                    Button("Find & Replace… (⌘F)") { withAnimation { store.showFindBar.toggle() } }
                } label: {
                    Image(systemName: "character.book.closed")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(primaryControlColor)
                        .frame(width: 28, height: 26)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Proofing & Markdown Options")

                // Settings Gear (⚙️)
                Button {
                    store.showSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(primaryControlColor)
                        .frame(width: 28, height: 26)
                }
                .buttonStyle(NotepadToolbarButtonStyle())
                .help("Settings (⌘,)")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(activeSurfaceColor)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(subtleBorderColor)
                .frame(height: 1)
        }
    }

    private var toolbarDivider: some View {
        Rectangle()
            .fill(subtleBorderColor)
            .frame(width: 1, height: 16)
            .padding(.horizontal, 2)
    }

    // MARK: - Left Menus (File, Edit, View)

    private var fileMenuButton: some View {
        Menu {
            Button("New Tab (⌘N)") { store.newTab() }
            Button("New Markdown Note") { store.newNote() }
            Button("Open… (⌘O)") { store.openFilePanel() }
            Menu("Open Recent") {
                ForEach(store.preferences.recentFilePaths, id: \.self) { path in
                    Button((path as NSString).abbreviatingWithTildeInPath) {
                        store.open(urls: [URL(fileURLWithPath: path)])
                    }
                }
                if !store.preferences.recentFilePaths.isEmpty { Divider() }
                Button("Clear Menu") { store.clearRecents() }
                    .disabled(store.preferences.recentFilePaths.isEmpty)
            }
            Divider()
            Button("Save (⌘S)") { store.save() }
            Button("Save As… (⇧⌘S)") { store.saveAs() }
            Button("Save All (⌥⌘S)") { store.saveAll() }
            Divider()
            Button("Close Tab (⌘W)") { store.closeActiveTab() }
            Button("Reopen Closed Tab (⇧⌘T)") { store.reopenClosedTab() }
            Divider()
            Button("Print… (⌘P)") { sendEditorAction(#selector(NSView.printView(_:))) }
            Divider()
            Button("Reveal in Finder") { store.revealActiveFileInFinder() }
            Button("Copy File Path") { store.copyActiveFilePath() }
        } label: {
            Text("File")
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(primaryControlColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var editMenuButton: some View {
        Menu {
            Button("Undo (⌘Z)") { sendEditorAction(Selector(("undo:"))) }
            Button("Redo (⇧⌘Z)") { sendEditorAction(Selector(("redo:"))) }
            Divider()
            Button("Cut (⌘X)") { sendEditorAction(#selector(NSText.cut(_:))) }
            Button("Copy (⌘C)") { sendEditorAction(#selector(EditorTextView.copy(_:))) }
            Button("Paste (⌘V)") { sendEditorAction(#selector(EditorTextView.paste(_:))) }
            Button("Paste without Formatting (⇧⌘V)") { sendEditorAction(#selector(EditorTextView.pasteWithoutFormatting(_:))) }
            Button("Select All (⌘A)") { sendEditorAction(#selector(NSText.selectAll(_:))) }
            Divider()
            Button("Clear Formatting (⌥⌘\\)") { sendEditorAction(#selector(EditorTextView.clearFormatting(_:))) }
            Divider()
            Button("Find & Replace… (⌘F)") { withAnimation { store.showFindBar.toggle() } }
            Button("Go to Line… (⌘L)") { sendEditorAction(#selector(EditorTextView.goToLine(_:))) }
            Divider()
            Button("Toggle Comment (⌘/)") { sendEditorAction(#selector(EditorTextView.toggleLineComment(_:))) }
            Button("Duplicate Line (⇧⌘D)") { sendEditorAction(#selector(EditorTextView.duplicateLines(_:))) }
            Button("Delete Line (⇧⌘K)") { sendEditorAction(#selector(EditorTextView.deleteLines(_:))) }
            Button("Move Line Up (⌥↑)") { sendEditorAction(#selector(EditorTextView.moveLinesUp(_:))) }
            Button("Move Line Down (⌥↓)") { sendEditorAction(#selector(EditorTextView.moveLinesDown(_:))) }
            Divider()
            Button("Insert Today's Date (⇧⌘;)") { sendEditorAction(#selector(EditorTextView.insertDate(_:))) }
        } label: {
            Text("Edit")
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(primaryControlColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var viewMenuButton: some View {
        Menu {
            Button("Zoom In (⌘+)") { store.preferences.zoomPercentage = min(300, store.preferences.zoomPercentage + 10) }
            Button("Zoom Out (⌘-)") { store.preferences.zoomPercentage = max(50, store.preferences.zoomPercentage - 10) }
            Button("Actual Size (100%) (⌘0)") { store.preferences.zoomPercentage = 100 }
            Divider()
            Toggle("Word Wrap (⌥⌘Z)", isOn: $store.preferences.wordWrap)
            Toggle("Show Line Numbers", isOn: $store.preferences.showLineNumbers)
            Toggle("Show Invisibles (⌥⌘I)", isOn: $store.preferences.showWhitespace)
            Toggle("Live Markdown Styling", isOn: $store.preferences.liveMarkdownStyling)
            Divider()
            Picker("Theme", selection: $store.preferences.theme) {
                ForEach(AppTheme.allCases) { theme in
                    Text(theme.rawValue).tag(theme)
                }
            }
            Divider()
            Toggle("Focus Mode (⌥⌘F)", isOn: $store.focusMode)
        } label: {
            Text("View")
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(primaryControlColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - Center Formatting Dropdowns (H1 ⌄, List ⌄, Table ⌄)

    private var headingMenuButton: some View {
        Menu {
            Button("Heading 1 (⌥⌘1)") { sendEditorAction(#selector(EditorTextView.makeHeading1(_:))) }
            Button("Heading 2 (⌥⌘2)") { sendEditorAction(#selector(EditorTextView.makeHeading2(_:))) }
            Button("Heading 3 (⌥⌘3)") { sendEditorAction(#selector(EditorTextView.makeHeading3(_:))) }
            Button("Heading 4") { sendEditorAction(#selector(EditorTextView.makeHeading4(_:))) }
            Button("Heading 5") { sendEditorAction(#selector(EditorTextView.makeHeading5(_:))) }
            Button("Heading 6") { sendEditorAction(#selector(EditorTextView.makeHeading6(_:))) }
            Divider()
            Button("Body Text (⌥⌘0)") { sendEditorAction(#selector(EditorTextView.makeBodyText(_:))) }
            Button("Block Quote (⌥⌘7)") { sendEditorAction(#selector(EditorTextView.makeQuote(_:))) }
        } label: {
            HStack(spacing: 3) {
                Text("H1")
                    .font(.system(size: 12.5, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .opacity(0.75)
            }
            .foregroundStyle(primaryControlColor)
            .padding(.horizontal, 7)
            .frame(height: 26)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Heading Style")
    }

    private var listMenuButton: some View {
        Menu {
            Button("Bulleted List (⌥⌘5)") { sendEditorAction(#selector(EditorTextView.makeBullet(_:))) }
            Button("Numbered List (⌥⌘6)") { sendEditorAction(#selector(EditorTextView.makeNumbered(_:))) }
            Button("Checklist / To-do (⌥⌘4)") { sendEditorAction(#selector(EditorTextView.makeTodo(_:))) }
            Divider()
            Button("Toggle Checkbox (⌘↩)") { sendEditorAction(#selector(EditorTextView.toggleCheckbox(_:))) }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "list.bullet")
                    .font(.system(size: 12.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .opacity(0.75)
            }
            .foregroundStyle(primaryControlColor)
            .padding(.horizontal, 7)
            .frame(height: 26)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("List Style")
    }

    private var tableMenuButton: some View {
        Menu {
            Button("Insert 3×3 Table") { sendEditorAction(#selector(EditorTextView.insertTable(_:))) }
            Button("Insert 2×2 Table") { sendEditorAction(#selector(EditorTextView.insertTable2x2(_:))) }
            Button("Insert 4×4 Table") { sendEditorAction(#selector(EditorTextView.insertTable4x4(_:))) }
            Divider()
            Button("Insert Horizontal Divider (---)") { sendEditorAction(#selector(EditorTextView.insertDivider(_:))) }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "tablecells")
                    .font(.system(size: 12.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .opacity(0.75)
            }
            .foregroundStyle(primaryControlColor)
            .padding(.horizontal, 7)
            .frame(height: 26)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Insert Table")
    }

    // MARK: - Right Writing & Text Tools Dropdown (🪄 ⌄)

    private var writingToolsMenuButton: some View {
        Menu {
            Button("Sort Lines (A → Z)") { sendEditorAction(#selector(EditorTextView.sortLinesAscending(_:))) }
            Button("Remove Duplicate Lines") { sendEditorAction(#selector(EditorTextView.deduplicateSelectedLines(_:))) }
            Button("Trim Trailing Whitespace") { sendEditorAction(#selector(EditorTextView.trimWhitespace(_:))) }
            Divider()
            Button("UPPERCASE") { sendEditorAction(#selector(EditorTextView.uppercaseSelected(_:))) }
            Button("lowercase") { sendEditorAction(#selector(EditorTextView.lowercaseSelected(_:))) }
            Button("Title Case") { sendEditorAction(#selector(EditorTextView.titleCaseSelected(_:))) }
            Divider()
            Button("Highlight Selection (==)") { sendEditorAction(#selector(EditorTextView.toggleHighlight(_:))) }
            Button("Inline Code (`)") { sendEditorAction(#selector(EditorTextView.toggleInlineCode(_:))) }
            Button("Clear Formatting") { sendEditorAction(#selector(EditorTextView.clearFormatting(_:))) }
            Divider()
            Button("Insert Today's Date") { sendEditorAction(#selector(EditorTextView.insertDate(_:))) }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 12.5, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .opacity(0.75)
            }
            .foregroundStyle(primaryControlColor)
            .padding(.horizontal, 7)
            .frame(height: 26)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Writing & Developer Text Tools")
    }
}

/// Authentic Windows 11 Notepad teal ruled-pad icon with coral top spiral bindings.
struct WindowsNotepadAppIcon: View {
    var body: some View {
        ZStack(alignment: .top) {
            // Teal notepad page body
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.12, green: 0.65, blue: 0.88),
                            Color(red: 0.04, green: 0.45, blue: 0.72)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .padding(.top, 2)

            // Coral / dark-red top binding strip & rings
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Color(red: 0.78, green: 0.24, blue: 0.20))
                        .frame(width: 2.5, height: 4)
                }
            }

            // White ruled lines inside the pad
            VStack(spacing: 2.5) {
                ForEach(0..<3, id: \.self) { _ in
                    Capsule()
                        .fill(Color.white.opacity(0.92))
                        .frame(width: 10, height: 1.5)
                }
            }
            .padding(.top, 6)
        }
    }
}

/// Subtle hover button style for toolbar formatting icons.
struct NotepadToolbarButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(
                        configuration.isPressed
                            ? Color.primary.opacity(0.14)
                            : (isHovered ? Color.primary.opacity(0.07) : Color.clear)
                    )
            )
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

// MARK: - Find & Replace Bar View

struct NotepadFindBarView: View {
    @ObservedObject var store: WorkspaceStore
    let matchCount: Int

    @FocusState private var findFocused: Bool
    @State private var replaceFocused: Bool = false

    private var matchCountLabel: String {
        if matchCount > 0 {
            return "\(store.currentMatchIndex + 1) of \(matchCount)"
        } else {
            return "No matches"
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    TextField("Find…", text: $store.searchOptions.query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .focused($findFocused)
                        .onSubmit { nextMatch() }

                    if !store.searchOptions.query.isEmpty {
                        Text(matchCountLabel)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(matchCount > 0 ? Color.secondary : Color.red)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(NSColor.textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))

                HStack(spacing: 2) {
                    Button(action: prevMatch) {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .disabled(matchCount == 0)
                    .help("Previous Match (⇧⌘G)")

                    Button(action: nextMatch) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .disabled(matchCount == 0)
                    .help("Next Match (⌘G)")
                }

                HStack(spacing: 3) {
                    toggleOption("Aa", isOn: $store.searchOptions.matchCase, help: "Match Case")
                    toggleOption("W", isOn: $store.searchOptions.wholeWord, help: "Match Whole Word")
                    toggleOption(".*", isOn: $store.searchOptions.useRegex, help: "Regular Expression")
                }

                Button {
                    withAnimation { store.showFindBar = false }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Close Find Bar (Esc)")
            }

            // Replace row
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    TextField("Replace with…", text: $store.searchOptions.replacement)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .onSubmit { replaceCurrent() }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(NSColor.textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))

                Button("Replace") {
                    replaceCurrent()
                }
                .controlSize(.small)
                .disabled(matchCount == 0)

                Button("Replace All") {
                    replaceAll()
                }
                .controlSize(.small)
                .disabled(matchCount == 0)
            }
        }
        .padding(10)
        .frame(width: 440)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                findFocused = true
            }
        }
        .onExitCommand {
            withAnimation { store.showFindBar = false }
            EditorTextView.focusInMainWindow()
        }
    }

    private func toggleOption(_ title: String, isOn: Binding<Bool>, help: String) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(isOn.wrappedValue ? Color.accentColor : Color.secondary)
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isOn.wrappedValue ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04))
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func nextMatch() {
        guard matchCount > 0 else { return }
        store.currentMatchIndex = (store.currentMatchIndex + 1) % matchCount
    }

    private func prevMatch() {
        guard matchCount > 0 else { return }
        store.currentMatchIndex = (store.currentMatchIndex - 1 + matchCount) % matchCount
    }

    private func replaceCurrent() {
        guard let idx = store.activeTabIndex, matchCount > 0 else { return }
        let matches = SearchEngine.findMatches(in: store.tabs[idx].content, options: store.searchOptions)
        guard store.currentMatchIndex < matches.count else { return }
        let target = matches[store.currentMatchIndex]
        let replaced = SearchEngine.replace(in: store.tabs[idx].content, targetRange: target.range, with: store.searchOptions.replacement)
        store.tabs[idx].content = replaced
        store.tabs[idx].isDirty = true
    }

    private func replaceAll() {
        guard let idx = store.activeTabIndex, matchCount > 0 else { return }
        let result = SearchEngine.replaceAll(in: store.tabs[idx].content, options: store.searchOptions)
        store.tabs[idx].content = result.updatedText
        store.tabs[idx].isDirty = true
        store.flashStatus("Replaced \(result.replacementsCount) occurrences")
    }
}

// MARK: - Status Bar View

struct NotepadStatusBarView: View {
    @ObservedObject var store: WorkspaceStore

    var body: some View {
        let tab = store.activeTab
        HStack(spacing: 16) {
            if let msg = store.statusBannerMessage {
                Text(msg)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
            } else {
                Button {
                    sendEditorAction(#selector(EditorTextView.goToLine(_:)))
                } label: {
                    Text("Ln \(tab?.cursorLine ?? 1), Col \(tab?.cursorColumn ?? 1)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Go to Line (⌘L)")
            }

            Spacer()

            if let tab {
                if tab.selectedCharacterCount > 0 {
                    Text("\(tab.selectedCharacterCount) of \(tab.characterCount) characters")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(tab.characterCount) characters")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Menu {
                    ForEach([50, 75, 90, 100, 110, 125, 150, 175, 200], id: \.self) { pct in
                        Button("\(pct)%") { store.preferences.zoomPercentage = pct }
                    }
                } label: {
                    Text("\(store.preferences.zoomPercentage)%")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Zoom Level")

                Menu {
                    Button("Windows (CRLF)") { toggleLineEnding(for: tab, to: .crlf) }
                    Button("Unix (LF)") { toggleLineEnding(for: tab, to: .lf) }
                } label: {
                    Text(tab.lineEnding == .crlf ? "Windows (CRLF)" : "Unix (LF)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Menu {
                    ForEach(DocumentEncoding.allCases) { enc in
                        Button(enc.rawValue) { store.reopenActiveTab(with: enc) }
                    }
                } label: {
                    Text(tab.encoding.rawValue)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button {
                    store.preferences.liveMarkdownStyling.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(store.preferences.liveMarkdownStyling ? Color.accentColor : Color.secondary.opacity(0.4))
                            .frame(width: 6, height: 6)
                        Text("Markdown")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(store.preferences.liveMarkdownStyling ? .primary : .secondary)
                }
                .buttonStyle(.plain)
                .help("Toggle Markdown Styling")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color(NSColor.windowBackgroundColor).opacity(0.4))
        .overlay(Rectangle().frame(height: 0.5).foregroundStyle(Color.primary.opacity(0.08)), alignment: .top)
    }

    private func toggleLineEnding(for tab: DocumentTab, to ending: LineEnding) {
        guard let idx = store.activeTabIndex else { return }
        store.tabs[idx].lineEnding = ending
        store.tabs[idx].isDirty = true
    }
}

// MARK: - Settings Sheet

struct NotepadSettingsSheet: View {
    @ObservedObject var store: WorkspaceStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Notepad Settings")
                    .font(.system(size: 18, weight: .bold))
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    GroupBox("Appearance") {
                        VStack(alignment: .leading, spacing: 12) {
                            Picker("Theme", selection: $store.preferences.theme) {
                                ForEach(AppTheme.allCases) { theme in
                                    Text(theme.rawValue).tag(theme)
                                }
                            }
                            .pickerStyle(.segmented)

                            HStack {
                                Text("Font")
                                Spacer()
                                Picker("", selection: $store.preferences.fontFamily) {
                                    Text("SF Mono").tag("SF Mono")
                                    Text("Menlo").tag("Menlo")
                                    Text("Courier New").tag("Courier New")
                                    Text("System Font").tag(".AppleSystemUIFont")
                                }
                                .frame(width: 160)

                                Stepper("\(Int(store.preferences.fontSize)) pt", value: $store.preferences.fontSize, in: 9...36, step: 1)
                                    .frame(width: 110)
                            }
                        }
                        .padding(8)
                    }

                    GroupBox("Editor Behavior") {
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle("Word Wrap", isOn: $store.preferences.wordWrap)
                            Toggle("Show Line Numbers", isOn: $store.preferences.showLineNumbers)
                            Toggle("Continuous Spell Checking", isOn: $store.preferences.spellCheckEnabled)
                            Toggle("Auto-close Brackets and Quotes", isOn: $store.preferences.autoCloseBrackets)
                            Toggle("Lightweight Markdown Formatting", isOn: $store.preferences.liveMarkdownStyling)
                        }
                        .padding(8)
                    }

                    GroupBox("Session Restore") {
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle("Keep unsaved tabs and scratch notes open on restart (Hot Exit)", isOn: $store.preferences.persistentUnsavedTabs)
                            Text("When enabled, tabs and unsaved changes are preserved across app quits without prompting.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(8)
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 480, height: 420)
    }
}
#endif
