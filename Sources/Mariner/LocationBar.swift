import AppKit // Supplies NSTextField.
import MarinerCore // Supplies Visit.
import SwiftUI // Draws the interface.

/// The row with the address.
struct LocationBar: View {
    unowned let controller: BrowserController // Knows the window.
    @EnvironmentObject private var model: BrowserModel // Knows the page.

    /// The bookmark, the label, the field and the zoom.
    var body: some View {
        HStack(spacing: 8) { // Side by side.
            Button { model.toggleBookmark() } label: { // Keeps the page.
                Image(systemName: model.isBookmarked ? "bookmark.fill" : "bookmark") // Filled when it is kept.
                    .font(.system(size: 14)).foregroundStyle(Palette.teal).frame(width: 26, height: 24) // Easy to hit.
            }
            .buttonStyle(BevelButtonStyle()) // Raised under the pointer.
            .disabled(model.page.url.isEmpty) // The start page needs no bookmark.
            .help(model.isBookmarked ? "Remove this bookmark" : "Bookmark this page") // Says what a click does.
            .accessibilityLabel(model.isBookmarked ? "Remove bookmark" : "Add bookmark") // For VoiceOver.
            Text(label).font(.system(size: 12, weight: .medium)).frame(width: 60, alignment: .trailing) // The classic label.
            HStack(spacing: 6) { // The sunken field.
                Image(systemName: lock.0).font(.system(size: 11)).foregroundStyle(lock.1).help(lock.2) // The padlock.
                LocationField(controller: controller, address: model.page.url) // The text itself.
                if abs(model.page.zoom - 1) > 0.01 { // Only when it is not the normal size.
                    Button("\(Int((model.page.zoom * 100).rounded()))%") { model.send("zoom", ["step": 0]) } // A click goes back to normal.
                        .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Palette.teal).help("Back to 100%") // Quietly.
                }
            }
            .padding(.horizontal, 9).frame(height: 26) // Room around the text.
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Palette.field)) // The paper.
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(LinearGradient(colors: [Palette.shadow, Palette.highlight], startPoint: .top, endPoint: .bottom))) // Sunken: dark above, bright below.
        }
        .padding(.leading, 16).padding(.trailing, 10) // In line with the bars around it.
        .frame(height: Metrics.location) // Always the same.
        .background(BarBackground(isPrivate: model.isPrivate)) // The raised look.
    }

    /// "Netsite" was the old name for pages from a known kind of server; here it means a secure one.
    private var label: String { model.page.security == "secure" ? "Netsite:" : "Location:" }

    /// The padlock's picture, color and meaning.
    private var lock: (String, Color, String) {
        switch model.page.security { // Three cases.
        case "secure": return ("lock.fill", Palette.teal, "The connection is encrypted.") // All is well.
        case "warning": return ("exclamationmark.triangle.fill", Palette.amber, "Parts of this page are not encrypted.") // Some care is needed.
        default: return model.page.url.hasPrefix("http") ? ("lock.open.fill", Palette.alarm, "The connection is not encrypted.") : ("globe", Palette.faint, "Type an address or some words to search for.") // Open, or no web page at all.
        }
    }
}

/// The text field, which AppKit handles better than SwiftUI does.
struct LocationField: NSViewRepresentable {
    unowned let controller: BrowserController // Knows the window.
    let address: String // The page's address.

    /// Makes the object that reacts to typing.
    func makeCoordinator() -> Coordinator { Coordinator(controller) }

    /// Makes the field.
    func makeNSView(context: Context) -> NSTextField {
        let field = SelectAllField() // Marks everything at the first click.
        field.isBordered = false // The bar draws the border.
        field.drawsBackground = false // And the paper.
        field.focusRingType = .none // The sunken look is enough.
        field.font = .systemFont(ofSize: 13) // Easy to read.
        field.placeholderString = "Go to a Netsite, or search the Web" // Invites typing.
        field.lineBreakMode = .byTruncatingTail // The site's name stays visible.
        field.cell?.isScrollable = true // Long addresses can be scrolled.
        field.delegate = context.coordinator // Hears about typing.
        field.setAccessibilityLabel("Location") // For VoiceOver.
        field.setContentHuggingPriority(.defaultLow, for: .horizontal) // Takes all the room there is.
        controller.locationField = field // So that Command-L finds it.
        return field // SwiftUI places it.
    }

    /// Shows a new address.
    func updateNSView(_ field: NSTextField, context: Context) {
        guard context.coordinator.shown != address else { return } // Nothing new.
        context.coordinator.shown = address // Remember it.
        if !context.coordinator.isTyping { field.stringValue = address } // Never overwrite what the user types.
    }

    /// Reacts to typing.
    final class Coordinator: NSObject, NSTextFieldDelegate {
        private unowned let controller: BrowserController // Knows the window.
        var shown = "" // The address that the page has.
        var isTyping = false // Whether the text is the user's own.

        /// Remembers the window's controller.
        init(_ controller: BrowserController) { self.controller = controller }

        /// The text changed.
        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTextField else { return } // Always our own field.
            isTyping = true // From now on it is the user's text.
            controller.suggestionPanel.typed = field.stringValue // For going back with the arrow keys.
            controller.model.suggest(field.stringValue) // Look for matching pages.
        }

        /// The keyboard went elsewhere.
        func controlTextDidEndEditing(_ note: Notification) {
            controller.suggestionPanel.hide() // Suggestions make no sense any more.
        }

        /// Special keys.
        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            let panel = controller.suggestionPanel // The list below the field.
            switch command { // Only a few matter.
            case #selector(NSResponder.insertNewline(_:)): // Return.
                let text = panel.chosen?.url ?? control.stringValue // The marked line, or the typed text.
                isTyping = false // The page decides about the text again.
                panel.hide() // Done with it.
                controller.model.open(text) // Off we go.
                control.stringValue = text // Until the page reports its address.
                controller.focusPage() // Keys go to the page.
            case #selector(NSResponder.cancelOperation(_:)): // Escape.
                if panel.isVisible { panel.hide(); return true } // The first one closes the list.
                isTyping = false // The second one gives up.
                control.stringValue = shown // Back to the page's address.
                controller.focusPage() // Keys go to the page.
            case #selector(NSResponder.moveDown(_:)): // Arrow down.
                panel.move(1, in: control) // The next line.
            case #selector(NSResponder.moveUp(_:)): // Arrow up.
                panel.move(-1, in: control) // The line before.
            default: // Everything else.
                return false // AppKit knows what to do.
            }
            return true // Handled here.
        }
    }
}

/// A text field that marks its whole text at the first click.
private final class SelectAllField: NSTextField {
    /// Reacts to a click.
    override func mouseDown(with event: NSEvent) {
        let isFirst = currentEditor() == nil // Later clicks place the cursor.
        super.mouseDown(with: event) // The usual behavior.
        if isFirst, currentEditor()?.selectedRange.length == 0 { currentEditor()?.selectAll(nil) } // Unless the user marked something.
    }
}

/// The list of matching pages below the location field.
final class SuggestionPanel {
    private unowned let controller: BrowserController // Knows the window.
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true) // Never takes the keyboard.
    private let state = SelectionState() // Which line is marked.
    var typed = "" // The user's own text.

    /// Remembers which line is marked, so that SwiftUI can draw it.
    final class SelectionState: ObservableObject {
        @Published var index = -1 // Minus one means none.
    }

    /// Builds the list.
    init(controller: BrowserController) {
        self.controller = controller // Remember it.
        panel.isOpaque = false // For the rounded corners.
        panel.backgroundColor = .clear // The same.
        panel.hasShadow = true // Lifts it off the page.
        panel.contentView = NSHostingView(rootView: SuggestionList(state: state) { [weak controller] visit in // What a click does.
            controller?.model.open(visit.url) // Off we go.
            controller?.suggestionPanel.hide() // Done with it.
            controller?.focusPage() // Keys go to the page.
        }.environmentObject(controller.model)) // Knows the pages.
    }

    /// Whether the list is on the screen.
    var isVisible: Bool { panel.isVisible }

    /// The marked page, if any.
    var chosen: Visit? {
        let items = controller.model.suggestions // The current list.
        return isVisible && items.indices.contains(state.index) ? items[state.index] : nil // Nothing marked, nothing chosen.
    }

    /// Shows a new list, or hides an empty one.
    func update() {
        state.index = -1 // A new list has no marked line.
        let count = controller.model.suggestions.count // How many lines.
        guard count > 0, let field = controller.locationField, field.currentEditor() != nil else { return hide() } // Only while typing.
        let inWindow = field.convert(field.bounds, to: nil) // Where the field is in the window.
        let onScreen = controller.window.convertToScreen(inWindow) // And on the screen.
        let height = CGFloat(count) * SuggestionList.row + 10 // As high as its lines.
        panel.setFrame(NSRect(x: onScreen.minX - 28, y: onScreen.minY - height - 8, width: onScreen.width + 40, height: height), display: true) // Just below it.
        if !panel.isVisible { controller.window.addChildWindow(panel, ordered: .above) } // Moves with the window.
    }

    /// Hides the list.
    func hide() {
        guard panel.isVisible else { return } // Already hidden.
        controller.window.removeChildWindow(panel) // Lets go of the window.
        panel.orderOut(nil) // Off the screen.
        state.index = -1 // Nothing is marked.
    }

    /// Marks another line.
    func move(_ step: Int, in field: NSControl) {
        guard isVisible else { return } // Nothing to mark.
        let count = controller.model.suggestions.count // How many lines.
        state.index = (state.index + 1 + step + count + 1) % (count + 1) - 1 // Goes round, with the typed text in between.
        field.stringValue = chosen?.url ?? typed // Shows what Return will open.
        field.currentEditor()?.moveToEndOfLine(nil) // The cursor belongs at the end.
    }
}

/// Draws the matching pages.
private struct SuggestionList: View {
    static let row: CGFloat = 30 // The height of one line.
    @ObservedObject var state: SuggestionPanel.SelectionState // Which line is marked.
    let open: (Visit) -> Void // What a click does.
    @EnvironmentObject private var model: BrowserModel // Knows the pages.

    /// One line for each page.
    var body: some View {
        VStack(spacing: 0) { // Without gaps.
            ForEach(Array(model.suggestions.enumerated()), id: \.element.id) { index, visit in // The number is needed for marking.
                HStack(spacing: 8) { // Side by side.
                    Image(systemName: "clock").font(.system(size: 11)).foregroundStyle(Palette.faint) // From the history.
                    Text(visit.label).font(.system(size: 12)).lineLimit(1).layoutPriority(1) // The title matters most.
                    Text(visit.url).font(.system(size: 11)).foregroundStyle(Palette.teal).lineLimit(1) // Then the address.
                    Spacer(minLength: 0) // Everything at the left.
                }
                .padding(.horizontal, 10).frame(height: Self.row) // Room around the text.
                .background(RoundedRectangle(cornerRadius: 4).fill(index == state.index ? Palette.teal.opacity(0.18) : .clear)) // The mark.
                .contentShape(Rectangle()) // The whole line can be clicked.
                .onTapGesture { open(visit) } // Off we go.
                .onHover { if $0 { state.index = index } } // The pointer marks lines too.
            }
        }
        .padding(5) // Away from the edge.
        .foregroundStyle(Palette.ink) // The usual text color.
        .background(RoundedRectangle(cornerRadius: 7).fill(Palette.field)) // The paper.
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.shadow)) // A fine edge.
    }
}
