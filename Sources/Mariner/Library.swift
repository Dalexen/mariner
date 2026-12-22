import AppKit // Supplies windows and Finder access.
import MarinerCore // Supplies the message types.
import SwiftUI // Draws the interface.
import UniformTypeIdentifiers // Knows the kinds of files.

/// What the Library shows, shared by all windows.
final class Library: ObservableObject {
    static let shared = Library() // The only instance.
    @Published var section = Section.bookmarks // The page that is open.
    @Published var bookmarks: [Bookmark] = [] // Sent by Gecko after each change.
    @Published var visits: [Visit] = [] // Sent by Gecko on request.
    @Published var downloads: [DownloadInfo] = [] // Newest first.

    /// The pages of the Library.
    enum Section: String, CaseIterable, Identifiable {
        case bookmarks = "Bookmarks" // Pages to keep.
        case history = "History" // Pages that were visited.
        case downloads = "Downloads" // Files from the Web.
        var id: String { rawValue } // The name is unique.
        /// The picture beside the name.
        var symbol: String {
            switch self { // One for each.
            case .bookmarks: return "bookmark.fill" // The same as in the location bar.
            case .history: return "clock.fill" // The same as in the component bar.
            case .downloads: return "arrow.down.circle.fill" // The same as in the component bar.
            }
        }
    }

    /// Takes note of a download's state.
    func update(_ download: DownloadInfo) {
        if let index = downloads.firstIndex(where: { $0.id == download.id }) { // Known already.
            downloads[index] = download // Replace it.
        } else { // A new one.
            downloads.append(download) // Add it.
            downloads.sort { $0.started > $1.started } // Newest first.
        }
    }
}

/// The Library's own window.
enum LibraryWindow {
    private static var window: NSWindow? // Made when first needed.

    /// Opens the Library at a certain page.
    static func show(_ section: Library.Section) {
        Library.shared.section = section // Turn to it.
        if window == nil { // The first time.
            let new = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 460), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false) // An ordinary window.
            new.title = "Library" // Its name.
            new.isReleasedWhenClosed = false // It will be used again.
            new.contentView = NSHostingView(rootView: LibraryView().environmentObject(Library.shared)) // Drawn by SwiftUI.
            new.center() // In the middle of the screen.
            window = new // Remember it.
        }
        window?.makeKeyAndOrderFront(nil) // Bring it forward.
    }
}

/// The Library's content.
private struct LibraryView: View {
    @EnvironmentObject private var library: Library // What to show.
    @State private var search = "" // The words in the search field.
    @State private var renamed: Bookmark? // The bookmark that is being renamed.
    @State private var newName = "" // Its new name.

    /// The list of pages at the left, the open page at the right.
    var body: some View {
        HStack(spacing: 0) { // Side by side.
            VStack(alignment: .leading, spacing: 2) { // The list of pages.
                ForEach(Library.Section.allCases) { section in // One button for each.
                    Button { library.section = section } label: { // Turns to it.
                        Label(section.rawValue, systemImage: section.symbol).frame(maxWidth: .infinity, alignment: .leading).padding(7) // The picture and the name.
                            .background(RoundedRectangle(cornerRadius: 5).fill(library.section == section ? Palette.teal.opacity(0.2) : .clear)) // Marks the open one.
                            .contentShape(Rectangle()) // The whole line can be clicked.
                    }
                    .buttonStyle(.plain) // It draws itself.
                }
                Spacer() // Everything at the top.
            }
            .padding(8).frame(width: 160).background(BarBackground()) // The raised look.
            VStack(spacing: 0) { // The open page.
                TextField("Search \(library.section.rawValue)", text: $search).textFieldStyle(.roundedBorder).padding(10) // The search field.
                switch library.section { // One view for each page.
                case .bookmarks: bookmarks // Pages to keep.
                case .history: history // Pages that were visited.
                case .downloads: downloads // Files from the Web.
                }
            }
        }
        .foregroundStyle(Palette.ink) // The usual text color.
        .frame(minWidth: 560, minHeight: 320) // Smaller would cut off the text.
        .onAppear(perform: loadHistory) // The first list.
        .onChange(of: library.section) { _ in search = ""; loadHistory() } // A new page starts without a search.
        .onChange(of: search) { _ in loadHistory() } // Searches while the user types.
        .sheet(item: $renamed) { bookmark in // The dialog for a new name.
            VStack(alignment: .leading, spacing: 12) { // One below the other.
                Text("Rename Bookmark").font(.headline) // What it does.
                TextField("Name", text: $newName).frame(width: 300) // The new name.
                HStack { // The buttons.
                    Spacer() // At the right.
                    Button("Cancel") { renamed = nil }.keyboardShortcut(.cancelAction) // Escape.
                    Button("Rename") { Bridge.front?.model.send("renameBookmark", ["id": bookmark.id, "title": newName]); renamed = nil }.keyboardShortcut(.defaultAction).disabled(newName.isEmpty) // Return.
                }
            }
            .padding(20) // Away from the edge.
        }
    }

    /// Asks Gecko for the history.
    private func loadHistory() {
        guard library.section == .history else { return } // Only when it is visible.
        Bridge.front?.model.send("history", ["text": search]) // The answer comes as a message.
    }

    /// Opens a page in the browser window.
    private func open(_ url: String) {
        Bridge.front?.model.send("newTab", ["url": url, "background": false]) // In a tab of its own.
        Bridge.front?.window.makeKeyAndOrderFront(nil) // And bring it forward.
    }

    /// Whether a line matches the search field.
    private func matches(_ texts: String...) -> Bool {
        search.isEmpty || texts.contains { $0.localizedCaseInsensitiveContains(search) } // One hit is enough.
    }

    /// Shows a friendly note when a list is empty.
    @ViewBuilder private func note(_ text: String, when isEmpty: Bool) -> some View {
        if isEmpty { Text(search.isEmpty ? text : "Nothing matches \u{201C}\(search)\u{201D}.").foregroundStyle(Palette.faint).padding(30) } // Says what to do.
    }

    /// The bookmarks.
    private var bookmarks: some View {
        let shown = library.bookmarks.filter { matches($0.title, $0.url) } // Only those that match.
        return List { // The Mac's own list.
            note("Bookmark a page and it appears here and on the Personal Toolbar.", when: shown.isEmpty) // For new users.
            ForEach(shown) { bookmark in // One line for each.
                Line(symbol: "bookmark.fill", title: bookmark.title, detail: bookmark.url) { open(bookmark.url) } // Opens it.
                    .contextMenu { // A right-click offers more.
                        Button("Rename\u{2026}") { newName = bookmark.title; renamed = bookmark } // Opens the dialog.
                        Button("Delete") { Bridge.front?.model.send("removeBookmark", ["id": bookmark.id]) } // For good.
                    }
            }
        }
    }

    /// The history.
    private var history: some View {
        List { // The Mac's own list.
            note("Pages you visit appear here. Private windows leave no trace.", when: library.visits.isEmpty) // For new users.
            ForEach(library.visits) { visit in // One line for each.
                Line(symbol: "clock", title: visit.label, detail: "\(visit.date.formatted(date: .abbreviated, time: .shortened))  \(visit.url)") { open(visit.url) } // Opens it.
                    .contextMenu { Button("Forget This Page") { Bridge.front?.model.send("forgetPage", ["url": visit.url, "text": search]) } } // Removes one.
            }
        }
    }

    /// The downloads.
    private var downloads: some View {
        let shown = library.downloads.filter { matches($0.name, $0.url) } // Only those that match.
        return List { // The Mac's own list.
            note("Files you download appear here and in your Downloads folder.", when: shown.isEmpty) // For new users.
            ForEach(shown) { DownloadLine(download: $0) } // One line for each.
        }
    }
}

/// One line with a picture, a title and a detail.
private struct Line: View {
    let symbol: String // The picture.
    let title: String // The main text.
    let detail: String // The small text.
    let action: () -> Void // What a double click does.

    /// The picture beside both texts.
    var body: some View {
        HStack(spacing: 10) { // Side by side.
            Image(systemName: symbol).foregroundStyle(Palette.teal).frame(width: 18) // The picture.
            VStack(alignment: .leading, spacing: 2) { // One below the other.
                Text(title).lineLimit(1) // The main text.
                Text(detail).font(.caption).foregroundStyle(Palette.faint).lineLimit(1) // The small text.
            }
            Spacer(minLength: 0) // Everything at the left.
        }
        .contentShape(Rectangle()) // The whole line can be clicked.
        .onTapGesture(count: 2, perform: action) // As in the Finder.
        .accessibilityAction(.default, action) // VoiceOver has no double click.
        .help("Double-click to open") // Explains itself.
    }
}

/// One download with its progress and its buttons.
private struct DownloadLine: View {
    let download: DownloadInfo // What to show.

    /// The file, its state and what can be done.
    var body: some View {
        HStack(spacing: 10) { // Side by side.
            Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (download.name as NSString).pathExtension) ?? .data)).resizable().frame(width: 28, height: 28) // The Finder's icon for this kind of file.
            VStack(alignment: .leading, spacing: 3) { // One below the other.
                Text(download.name).lineLimit(1) // The file's name.
                if download.state == "active" { // Still on its way.
                    if download.progress >= 0 { ProgressView(value: download.progress) } else { ProgressView().progressViewStyle(.linear) } // Exact, or just moving.
                }
                Text(status).font(.caption).foregroundStyle(download.state == "failed" ? Palette.alarm : Palette.faint) // Its state in words.
            }
            Spacer(minLength: 0) // The buttons at the right.
            switch download.state { // What can be done now.
            case "active": button("xmark.circle", "Cancel", "cancel") // Stop it.
            case "done": // Finished.
                Button { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: download.path)]) } label: { Image(systemName: "magnifyingglass.circle") }.buttonStyle(.plain).help("Show in Finder").accessibilityLabel("Show in Finder") // Find it.
            default: button("arrow.clockwise.circle", "Try Again", "retry") // Failed or cancelled.
            }
            if download.state != "active" { button("minus.circle", "Remove from List", "remove") } // The file stays.
        }
        .padding(.vertical, 3) // A little air.
    }

    /// The state in words.
    private var status: String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(download.bytes), countStyle: .file) // For example "2 MB".
        switch download.state { // One sentence for each.
        case "active": return "\(size) so far" // It grows.
        case "done": return "\(size) from \(AddressParser.displayHost(download.url))" // Where it came from.
        case "failed": return "The download failed." // Something went wrong.
        default: return "Cancelled" // The user stopped it.
        }
    }

    /// Makes a button that gives Gecko an order about this download.
    private func button(_ symbol: String, _ name: String, _ command: String) -> some View {
        Button { Bridge.front?.model.send("download", ["id": download.id, "command": command]) } label: { Image(systemName: symbol) } // The order.
            .buttonStyle(.plain).help(name).accessibilityLabel(name) // Says what it does.
    }
}
