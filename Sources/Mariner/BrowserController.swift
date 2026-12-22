import AppKit // Supplies windows and views.
import Combine // Follows changes of the settings.
import MarinerCore // Supplies the message types.
import SwiftUI // Draws the interface.

/// Puts the Swift interface into a Gecko window and connects the two.
final class BrowserController: NSObject {
    let window: NSWindow // Made and owned by Gecko.
    let model: BrowserModel // What the window shows.
    private let top: ChromeView // The strip and the toolbars.
    private let bottom: ChromeView // The status bar.
    private let findBar: ChromeView // Floats over the page.
    private var isFullscreen = false // Whether a page fills the screen.
    private var subscriptions: Set<AnyCancellable> = [] // Ends with this object.
    private var observers: [NSObjectProtocol] = [] // Removed in close().
    private var sheets: [String: NSAlert] = [:] // Questions on the screen.
    private var waiting: [Question] = [] // Questions that wait their turn.
    weak var locationField: NSTextField? // Set by the location field itself.
    lazy var suggestionPanel = SuggestionPanel(controller: self) // Made when first needed.

    /// Builds the interface for a window.
    init(window: NSWindow) {
        self.window = window // Remember it.
        model = BrowserModel() // Starts empty.
        top = ChromeView(rootView: AnyView(EmptyView())) // Filled in below, when self exists.
        bottom = ChromeView(rootView: AnyView(EmptyView())) // The same.
        findBar = ChromeView(rootView: AnyView(EmptyView())) // The same.
        super.init() // From here on, self can be used.
        top.rootView = AnyView(TopBars(controller: self).environmentObject(model).environmentObject(Preferences.shared)) // Everything above the page.
        bottom.rootView = AnyView(StatusBar().environmentObject(model)) // Everything below the page.
        findBar.rootView = AnyView(FindBar().environmentObject(model)) // The find bar.
        PageView.teach(window) // Must happen before the next line, which breaks Gecko's own way of finding its view.
        for view in [top, bottom, findBar] { window.contentView?.addSubview(view) } // Above Gecko's own view.
        window.titleVisibility = .hidden // The strip shows the titles.
        window.minSize = NSSize(width: 560, height: 380) // Smaller would cut off the buttons.
        observe() // Follow changes.
        layout() // Place the views.
        AppMenu.install() // Gecko's own menu would be nearly empty.
    }

    /// Follows everything that can change the layout.
    private func observe() {
        let center = NotificationCenter.default // Announces window events.
        observers.append(center.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: nil) { [weak self] _ in // The window changed its size.
            self?.layout() // The bars are as wide as the window.
        })
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification] { // A window comes forward in two steps.
            observers.append(center.addObserver(forName: name, object: window, queue: .main) { _ in // Both can bring up Gecko's menu.
                AppMenu.install() // Put Mariner's menu back.
            })
        }
        observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: nil) { [weak self] _ in // Another window came forward.
            self?.suggestionPanel.hide() // Suggestions belong to the window in front.
        })
        Preferences.shared.objectWillChange // A toolbar may be folded away.
            .merge(with: model.$isFinding.removeDuplicates().map { _ in }.eraseToAnyPublisher()) // Or the find bar opened.
            .receive(on: DispatchQueue.main) // After the change, not before it.
            .sink { [weak self] in self?.layout() } // Place the views anew.
            .store(in: &subscriptions) // Keeps it going.
    }

    /// Places the bars and tells Gecko how much room is left.
    private func layout() {
        guard let content = window.contentView else { return } // A closing window has none.
        let size = content.bounds.size // The room there is.
        let topHeight = isFullscreen ? 0 : Metrics.topHeight(Preferences.shared) // Depends on the folded toolbars.
        let bottomHeight = isFullscreen ? 0 : Metrics.status // Always the same.
        /// Turns a distance from the top edge into a frame.
        func frame(x: CGFloat = 0, y: CGFloat, width: CGFloat, height: CGFloat) -> NSRect {
            NSRect(x: x, y: content.isFlipped ? y : size.height - y - height, width: width, height: height) // AppKit may count from below.
        }
        top.frame = frame(y: 0, width: size.width, height: topHeight) // Along the upper edge.
        bottom.frame = frame(y: size.height - bottomHeight, width: size.width, height: bottomHeight) // Along the lower edge.
        findBar.frame = frame(x: max(0, size.width - 380), y: topHeight, width: min(364, size.width), height: 46) // Below the toolbars, at the right.
        top.isHidden = isFullscreen // A film should not have toolbars.
        bottom.isHidden = isFullscreen // Nor a status bar.
        findBar.isHidden = !model.isFinding || isFullscreen // Only when it is needed.
        model.send("insets", ["top": topHeight, "bottom": bottomHeight]) // The page moves out of the way.
    }

    /// Removes the interface when Gecko closes the window.
    func close() {
        observers.forEach(NotificationCenter.default.removeObserver) // No more news.
        subscriptions.removeAll() // The same for the settings.
        suggestionPanel.hide() // It is a window of its own.
        for alert in sheets.values { window.endSheet(alert.window) } // Nobody waits for the answers.
        for view in [top, bottom, findBar] { view.removeFromSuperview() } // Breaks the link to this object.
        model.orders.close() // Orders would lead nowhere.
    }

    // MARK: Messages from JavaScript

    /// Takes a message and hands it to the right place.
    func receive(_ text: String) {
        guard let type = MessageDecoder.decode(Envelope.self, from: text)?.type else { return } // Its kind comes first.
        switch type { // One case for each kind.
        case "ready": // The window is up.
            MessageDecoder.decode(ReadyMessage.self, from: text).map(begin) // Decide what to show.
        case "tabs": // The strip changed.
            MessageDecoder.decode(TabsMessage.self, from: text).map(update) // Redraw it.
        case "page": // The page in front changed.
            MessageDecoder.decode(PageInfo.self, from: text).map { model.page = $0 } // Redraw the toolbars.
        case "bookmarks": // The bookmarks changed.
            MessageDecoder.decode(ItemsMessage<Bookmark>.self, from: text).map { message in // Unpack them.
                model.bookmarks = message.items // For the Personal Toolbar.
                Library.shared.bookmarks = message.items // For the Library window.
            }
        case "history": // The Library asked for the history.
            MessageDecoder.decode(ItemsMessage<Visit>.self, from: text).map { Library.shared.visits = $0.items } // Show it there.
        case "suggestions": // Pages that match the typed text.
            MessageDecoder.decode(ItemsMessage<Visit>.self, from: text).map(suggest) // Show them below the field.
        case "download": // A download moved on.
            MessageDecoder.decode(DownloadInfo.self, from: text).map(Library.shared.update) // Show it in the Library.
        case "contextMenu": // The user right-clicked in the page.
            MessageDecoder.decode(ContextInfo.self, from: text).map { info in // Unpack what was clicked.
                DispatchQueue.main.async { [weak self] in self.map { PageMenu.show(info, for: $0) } } // A menu blocks, so leave Gecko's call first.
            }
        case "question": // Somebody asks something.
            MessageDecoder.decode(Question.self, from: text).map { question in // Unpack the question.
                DispatchQueue.main.async { [weak self] in self?.enqueue(question) } // A sheet should not open inside Gecko's call.
            }
        default: // The small ones.
            receiveSmall(type, text) // Handled below.
        }
    }

    /// Handles messages with only a value or two.
    private func receiveSmall(_ type: String, _ text: String) {
        let values = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? [:] // Not worth a type each.
        switch type { // One case for each kind.
        case "hover": // The pointer moved onto a link, or off it.
            model.hoveredLink = values["link"] as? String ?? "" // The status bar shows it.
        case "fullscreen": // A page fills the screen, or stopped to.
            isFullscreen = values["on"] as? Bool ?? false // Remember it.
            layout() // Hide or show the bars.
        case "found": // The search has a result.
            model.findMissing = values["missing"] as? Bool ?? false // Turns the text red.
        case "matches": // The matches were counted.
            let total = values["total"] as? Int ?? 0 // How many there are.
            model.findCount = total > 0 ? "\(values["current"] as? Int ?? 0) of \(total)" : "" // Zero says nothing new.
        case "downloadRemoved": // A download left the list.
            Library.shared.downloads.removeAll { $0.id == values["id"] as? String } // It leaves the Library too.
        case "dataCleared": // The data is gone.
            Library.shared.visits = [] // Nothing old may stay on the screen.
        case "cancelQuestion": // The page that asked is gone.
            let id = values["id"] as? String ?? "" // Which question.
            DispatchQueue.main.async { [weak self] in self?.cancel(id) } // Waits its turn, so it can never overtake the question itself.
        default: // Both sides ship together, so this is a bug.
            NSLog("Mariner: unknown message \(type)") // Leave a trace.
        }
    }

    /// Opens the first pages of a new window.
    private func begin(_ message: ReadyMessage) {
        model.isPrivate = message.isPrivate // Changes the colors.
        Preferences.shared.applyToGecko() // The engine may not know them yet.
        let saved = Preferences.shared.session // The tabs of last time.
        let isFirst = Bridge.controllers.count == 1 // Later windows start fresh.
        if !message.addresses.isEmpty { // Another app or the user asked for something.
            model.send("openTabs", ["urls": message.addresses, "selected": 0]) // Show that.
        } else if isFirst, !message.isPrivate, Preferences.shared.restoresTabs, !saved.isEmpty { // Continue where the user left off.
            model.send("openTabs", ["urls": saved, "selected": Preferences.shared.sessionSelection]) // The same tabs again.
        } else { // A fresh start.
            model.send("newTab", ["url": Preferences.shared.homeAddress, "background": false]) // The Home page.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.focusLocation() } // Ready for typing.
        }
    }

    /// Takes over a new list of tabs.
    private func update(_ message: TabsMessage) {
        let isNewTab = message.selected != model.selectedTab && message.tabs.count > model.tabs.count && !model.tabs.isEmpty // Opened just now.
        if message.selected != model.selectedTab { model.endFind() } // The search belonged to the other page.
        model.tabs = message.tabs // Redraws the strip.
        model.selectedTab = message.selected // Marks the front one.
        if isNewTab, message.tabs.first(where: { $0.id == message.selected })?.url.isEmpty == true { // It is still empty.
            DispatchQueue.main.async { [weak self] in self?.focusLocation() } // So typing an address comes next.
        }
        guard !model.isPrivate, !message.tabs.isEmpty else { return } // Private tabs are never written down.
        Preferences.shared.session = message.tabs.map(\.url) // For the next launch.
        Preferences.shared.sessionSelection = message.tabs.firstIndex { $0.id == message.selected } ?? 0 // And which one was in front.
    }

    /// Shows pages that match the typed text.
    private func suggest(_ message: ItemsMessage<Visit>) {
        guard message.token == model.suggestionToken else { return } // An answer to an older text.
        model.suggestions = message.items // The new list.
        suggestionPanel.update() // Show or hide it.
    }

    /// Puts the keyboard into the location field.
    func focusLocation() {
        guard let field = locationField else { return } // Not drawn yet.
        window.makeFirstResponder(field) // Typing goes there.
        field.currentEditor()?.selectAll(nil) // And replaces the old address.
    }

    /// Gives the keyboard back to the page.
    func focusPage() {
        window.makeFirstResponder(nil) // Leaves the field.
        model.send("focusPage") // Gecko takes over.
    }

    // MARK: Questions

    /// Shows a question now, or after the one on the screen.
    private func enqueue(_ question: Question) {
        waiting.append(question) // At the end of the line.
        showNextQuestion() // It may be the only one.
    }

    /// Shows the next question, if there is one and the screen is free.
    private func showNextQuestion() {
        guard sheets.isEmpty, !waiting.isEmpty else { return } // One at a time.
        let question = waiting.removeFirst() // The oldest one.
        let alert = NSAlert() // The Mac's own dialog.
        alert.messageText = question.title // The heading.
        alert.informativeText = [question.text, question.warning ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n") // The text and the warning.
        question.buttons.forEach { alert.addButton(withTitle: $0) } // The first one is the default.
        if question.cautious == true { alert.buttons.first?.keyEquivalent = "" } // Return should not say yes by accident.
        alert.showsSuppressionButton = !(question.checkLabel ?? "").isEmpty // The tick box, if there is one.
        alert.suppressionButton?.title = question.checkLabel ?? "" // Its text.
        alert.suppressionButton?.state = question.checked == true ? .on : .off // Its first state.
        let inputs = (question.fields ?? []).map(makeInput) // The text fields.
        if !inputs.isEmpty { // Most questions have none.
            let stack = NSStackView(views: inputs.map(\.1)) // One below the other.
            stack.orientation = .vertical // Downwards.
            stack.frame = NSRect(x: 0, y: 0, width: 280, height: CGFloat(inputs.count) * 32) // NSAlert needs a fixed size.
            alert.accessoryView = stack // Below the text.
            alert.window.initialFirstResponder = inputs.first?.1 // Typing starts in the first field.
        }
        sheets[question.id] = alert // Remember it.
        alert.beginSheetModal(for: window) { [weak self] response in // Attached to this window only.
            guard let self else { return } // The window may be gone.
            guard self.sheets.removeValue(forKey: question.id) != nil else { return self.showNextQuestion() } // It was cancelled, and Gecko knows.
            let button = response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue // Zero for the first button.
            self.model.send("answer", [ // Tell Gecko what the user chose.
                "id": question.id, // Which question.
                "button": button >= 0 ? button : -1, // Which button; -1 means none.
                "checked": alert.suppressionButton?.state == .on, // The tick box.
                "values": Dictionary(uniqueKeysWithValues: inputs.map { ($0.0, $0.1.stringValue) }), // The typed texts.
            ])
            self.showNextQuestion() // The next one may be waiting.
        }
    }

    /// Makes a text field for a question.
    private func makeInput(_ field: QuestionField) -> (String, NSTextField) {
        let input = field.secure ? NSSecureTextField() : NSTextField() // Passwords show as dots.
        input.stringValue = field.value // What it contains at first.
        input.placeholderString = field.label // Says what belongs there.
        input.widthAnchor.constraint(equalToConstant: 280).isActive = true // As wide as the sheet's text.
        return (field.name, input) // The name is the key for the answer.
    }

    /// Takes a question down that nobody needs answered any more.
    private func cancel(_ id: String) {
        waiting.removeAll { $0.id == id } // It may not be up yet.
        guard let alert = sheets.removeValue(forKey: id) else { return } // Or it may be.
        window.endSheet(alert.window) // Its handler finds nothing left to answer.
    }
}

/// Helps Gecko to find its own view, the one that draws the pages.
///
/// Gecko takes the last view of the window for its own. Mariner's bars come after it, because they are drawn on
/// top. Without help Gecko would find nothing, and VoiceOver would lose the whole window as soon as Gecko's
/// accessibility service starts.
private enum PageView {
    /// Whether the method was replaced already; all windows share it.
    private static var isTaught = false

    /// Replaces the method that looks for the view with one that skips Mariner's bars.
    static func teach(_ window: NSWindow) {
        guard !isTaught, let method = class_getInstanceMethod(type(of: window), Selector(("mainChildView"))) else { return } // Once is enough.
        isTaught = true // Remember it.
        let find: @convention(block) (NSWindow) -> NSView? = { window in // Has the same shape as Gecko's method.
            window.contentView?.subviews.last { !($0 is ChromeView) && $0.className == "ChildView" } // The last one that is Gecko's.
        }
        method_setImplementation(method, imp_implementationWithBlock(find)) // From now on Gecko uses this one.
    }
}

/// A SwiftUI view that sits inside Gecko's window.
final class ChromeView: NSHostingView<AnyView> {
    /// Gecko's window hides every child from VoiceOver that lacks this method.
    @objc func hasRepresentedView() -> Bool { true } // So this view has it.
    override var mouseDownCanMoveWindow: Bool { false } // Only the empty parts of the strip move the window.
    override var safeAreaInsets: NSEdgeInsets { NSEdgeInsets() } // Uses the title bar's room as well.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } // Buttons work with the first click.
    override func rightMouseDown(with event: NSEvent) { super.rightMouseDown(with: event) } // Never reaches the page behind.
}
