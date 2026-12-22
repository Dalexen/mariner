import AppKit // Supplies menus.
import MarinerCore // Supplies the message types.

/// The menu bar.
enum AppMenu {
    /// The menu bar, built once.
    private static let menu: NSMenu = build()
    /// Watches the keyboard, because Gecko's view would otherwise see shortcuts first.
    private static var monitor: Any?

    /// The Mariner menu, which Gecko likes to carry off into a menu bar of its own.
    private static let firstItem = menu.items.first

    /// Puts the menu bar back whole, if Gecko has replaced it.
    private static func restore() {
        if let firstItem, firstItem.menu !== menu { // Gecko took the Mariner menu away.
            firstItem.menu?.removeItem(firstItem) // An item can only be in one menu.
            menu.insertItem(firstItem, at: 0) // Back in its old place.
        }
        if NSApp.mainMenu !== menu { NSApp.mainMenu = menu } // And back on the screen.
    }

    /// Puts the menu bar up; calling it again does no harm.
    static func install() {
        restore() // At once, for the first window.
        DispatchQueue.main.async { restore() } // And once more after Gecko had its turn.
        guard monitor == nil else { return } // One watcher is enough.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in // Every key in this app.
            let isShortcut = !event.modifierFlags.intersection([.command, .control]).isEmpty // Plain typing is none of our business.
            guard isShortcut, event.window?.attachedSheet == nil else { return event } // A sheet has the first say.
            restore() // Gecko may have been faster.
            return menu.performKeyEquivalent(with: event) ? nil : event // Swallow it if a menu item took it.
        }
    }

    /// Makes one menu item.
    private static func item(_ title: String, _ action: Selector, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command, tag: Int = 0, target: AnyObject? = MenuActions.shared) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key) // The name, the job and the key.
        item.keyEquivalentModifierMask = modifiers // Usually Command.
        item.target = target // Nil means whoever has the keyboard.
        item.tag = tag // A number for items that share a job.
        return item // Ready to use.
    }

    /// Makes one menu.
    private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let menu = NSMenu(title: title) // Its name.
        items.forEach(menu.addItem) // Its items.
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "") // Its place in the bar.
        holder.submenu = menu // Hang it there.
        return holder // Ready to use.
    }

    /// Makes the whole menu bar.
    private static func build() -> NSMenu {
        let bar = NSMenu(title: "Main Menu") // Holds all the others.
        let services = submenu("Services", []) // Filled in by macOS.
        NSApp.servicesMenu = services.submenu // Tell macOS where.
        bar.addItem(submenu("Mariner", [ // The app's own menu.
            item("About Mariner", #selector(MenuActions.about)), // Version and licenses.
            .separator(), // A line.
            item("Settings\u{2026}", #selector(MenuActions.settings), ","), // The usual key.
            .separator(), // A line.
            services, // Other apps' offers.
            .separator(), // A line.
            item("Hide Mariner", #selector(NSApplication.hide(_:)), "h", target: NSApp), // The usual key.
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option], target: NSApp), // The usual key.
            item("Show All", #selector(NSApplication.unhideAllApplications(_:)), target: NSApp), // Bring them back.
            .separator(), // A line.
            item("Quit Mariner", #selector(MenuActions.quit), "q"), // The usual key.
        ]))
        bar.addItem(submenu("File", [ // Windows, tabs and printing.
            item("New Tab", #selector(MenuActions.newTab), "t"), // The usual key.
            item("New Navigator Window", #selector(MenuActions.newWindow), "n"), // The classic name.
            item("New Private Window", #selector(MenuActions.newPrivateWindow), "n", [.command, .shift]), // Leaves no traces.
            item("Reopen Closed Tab", #selector(MenuActions.reopenTab), "t", [.command, .shift]), // The last one.
            item("Open Location\u{2026}", #selector(MenuActions.openLocation), "l"), // The usual key.
            .separator(), // A line.
            item("Close Tab", #selector(MenuActions.closeTab), "w"), // The usual key.
            item("Close Window", #selector(MenuActions.closeWindow), "w", [.command, .shift]), // With all its tabs.
            .separator(), // A line.
            item("Print\u{2026}", #selector(MenuActions.printPage), "p"), // The usual key.
        ]))
        bar.addItem(submenu("Edit", [ // Working with text.
            item("Undo", #selector(MenuActions.undo), "z"), // In the page or in a field.
            item("Redo", #selector(MenuActions.redo), "z", [.command, .shift]), // The same.
            .separator(), // A line.
            item("Cut", #selector(MenuActions.cut), "x"), // The same.
            item("Copy", #selector(MenuActions.copyText), "c"), // The same.
            item("Paste", #selector(MenuActions.paste), "v"), // The same.
            item("Select All", #selector(MenuActions.selectAllText), "a"), // The same.
            .separator(), // A line.
            item("Find in Page\u{2026}", #selector(MenuActions.find), "f"), // Opens the find bar.
            item("Find Again", #selector(MenuActions.findNext), "g"), // Downwards.
            item("Find Previous", #selector(MenuActions.findPrevious), "g", [.command, .shift]), // Upwards.
        ]))
        bar.addItem(submenu("View", [ // How things look.
            item("Reload", #selector(MenuActions.reload), "r"), // The usual key.
            item("Reload Without Cache", #selector(MenuActions.hardReload), "r", [.command, .shift]), // Fetches everything anew.
            item("Stop", #selector(MenuActions.stop), "."), // The usual key.
            .separator(), // A line.
            item("Zoom In", #selector(MenuActions.zoom(_:)), "+", tag: 1), // One step up.
            item("Zoom Out", #selector(MenuActions.zoom(_:)), "-", tag: -1), // One step down.
            item("Actual Size", #selector(MenuActions.zoom(_:)), "0", tag: 0), // Back to normal.
            .separator(), // A line.
            item("Navigation Toolbar", #selector(MenuActions.toggleNavigation)), // Ticked while it is visible.
            item("Personal Toolbar", #selector(MenuActions.togglePersonal)), // The same.
            .separator(), // A line.
            item("Page Source", #selector(MenuActions.viewSource), "u"), // The classic key.
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control], target: nil), // The front window does it.
        ]))
        bar.addItem(submenu("Go", [ // Moving about.
            item("Back", #selector(MenuActions.goBack), "["), // The usual key.
            item("Forward", #selector(MenuActions.goForward), "]"), // The usual key.
            item("Home", #selector(MenuActions.goHome), "h", [.command, .shift]), // The usual key.
            .separator(), // A line.
            item("History", #selector(MenuActions.showHistory), "y"), // In the Library.
        ]))
        bar.addItem(submenu("Bookmarks", [ // Pages to keep.
            item("Add or Remove Bookmark", #selector(MenuActions.toggleBookmark), "d"), // The usual key.
            item("Edit Bookmarks\u{2026}", #selector(MenuActions.showBookmarks), "b"), // In the Library.
        ]))
        let windows = submenu("Communicator", [ // Communicator's own menu for its windows.
            item("Downloads", #selector(MenuActions.showDownloads), "j"), // In the Library.
            .separator(), // A line.
            item("Next Tab", #selector(MenuActions.switchTab(_:)), "\t", .control, tag: 1), // To the right.
            item("Previous Tab", #selector(MenuActions.switchTab(_:)), "\t", [.control, .shift], tag: -1), // To the left.
            .separator(), // A line.
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m", target: nil), // The front window does it.
            item("Zoom", #selector(NSWindow.performZoom(_:)), target: nil), // The front window does it.
        ])
        bar.addItem(windows) // Before Help, as usual.
        NSApp.windowsMenu = windows.submenu // macOS adds the open windows.
        let help = submenu("Help", [item("Mariner on GitHub", #selector(MenuActions.openProject))]) // Where to ask.
        bar.addItem(help) // The last one.
        NSApp.helpMenu = help.submenu // macOS adds its search field.
        return bar // Ready to use.
    }
}

/// What the menu items do.
final class MenuActions: NSObject, NSMenuItemValidation {
    static let shared = MenuActions() // The only instance.
    private var model: BrowserModel? { Bridge.front?.model } // The front window's model.

    /// Decides which items can be used, and which are ticked.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action { // Only a few depend on something.
        case #selector(goBack): return model?.page.canGoBack ?? false // Needs an earlier page.
        case #selector(goForward): return model?.page.canGoForward ?? false // Needs a later page.
        case #selector(stop): return model?.page.loading ?? false // Needs a page on its way.
        case #selector(toggleNavigation): item.state = Preferences.shared.hidesNavigation ? .off : .on; return true // Ticked while visible.
        case #selector(togglePersonal): item.state = Preferences.shared.hidesPersonal ? .off : .on; return true // Ticked while visible.
        default: return true // Everything else always works.
        }
    }

    /// Shows the version and the licenses.
    @objc func about() {
        let credits = NSAttributedString(string: "Swift on the outside, Firefox\u{2019}s Gecko engine on the inside.\nReleased under the Mozilla Public License 2.0.\n\nMariner is an independent project. It is not affiliated with, or endorsed by, Mozilla, Netscape or Yahoo.", attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor]) // Says what it is, and what it is not.
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits]) // The Mac's own panel.
    }
    /// Opens the Settings window.
    @objc func settings() { SettingsWindow.show() }
    /// Opens a tab.
    @objc func newTab() { model?.newTab() }
    /// Opens a window.
    @objc func newWindow() { model?.send("newWindow", ["isPrivate": false, "url": ""]) }
    /// Opens a private window.
    @objc func newPrivateWindow() { model?.send("newWindow", ["isPrivate": true, "url": ""]) }
    /// Brings back the tab that was closed last.
    @objc func reopenTab() { model?.send("reopenTab") }
    /// Puts the keyboard into the location field.
    @objc func openLocation() { Bridge.front?.focusLocation() }
    /// Closes the front window, or the tab in it.
    @objc func closeTab() {
        if let key = NSApp.keyWindow, key !== Bridge.front?.window { return key.performClose(nil) } // The Library or the Settings.
        if let model { model.send("closeTab", ["id": model.selectedTab]) } // A page.
    }
    /// Closes the front window.
    @objc func closeWindow() {
        if let key = NSApp.keyWindow, key !== Bridge.front?.window { return key.performClose(nil) } // The Library or the Settings.
        model?.send("closeWindow") // A browser window asks its pages first.
    }
    /// Ends Mariner. Gecko empties AppKit's own `terminate`, because it wants to close its databases first.
    @objc func quit() { model?.send("quit") }
    /// Prints the page.
    @objc func printPage() { model?.send("print") }

    /// Sends an editing command to a Swift field or to the page.
    private func edit(_ selector: Selector, _ command: String) {
        if let text = NSApp.keyWindow?.firstResponder as? NSText { // A Swift field has the keyboard.
            NSApp.sendAction(selector, to: text.responds(to: selector) ? text : nil, from: nil) // AppKit does it.
        } else { // The page has the keyboard.
            model?.send("edit", ["command": command]) // Gecko does it.
        }
    }
    /// Takes the last change back.
    @objc func undo() { edit(Selector(("undo:")), "cmd_undo") }
    /// Makes that change again.
    @objc func redo() { edit(Selector(("redo:")), "cmd_redo") }
    /// Moves the marked text to the clipboard.
    @objc func cut() { edit(#selector(NSText.cut(_:)), "cmd_cut") }
    /// Copies the marked text to the clipboard.
    @objc func copyText() { edit(#selector(NSText.copy(_:)), "cmd_copy") }
    /// Inserts the clipboard's text.
    @objc func paste() { edit(#selector(NSText.paste(_:)), "cmd_paste") }
    /// Marks everything.
    @objc func selectAllText() { edit(#selector(NSText.selectAll(_:)), "cmd_selectAll") }

    /// Opens the find bar.
    @objc func find() { model?.isFinding = true }
    /// Goes to the next match.
    @objc func findNext() { model?.isFinding = true; model?.find(again: true) }
    /// Goes to the match before.
    @objc func findPrevious() { model?.isFinding = true; model?.find(again: true, backwards: true) }
    /// Loads the page again.
    @objc func reload() { model?.send("reload", ["hard": false]) }
    /// Loads the page again, without stored files.
    @objc func hardReload() { model?.send("reload", ["hard": true]) }
    /// Stops loading.
    @objc func stop() { model?.send("stop") }
    /// Changes the size of the page; the item's tag says how.
    @objc func zoom(_ item: NSMenuItem) { model?.send("zoom", ["step": item.tag]) }
    /// Folds or unfolds the Navigation Toolbar.
    @objc func toggleNavigation() { Preferences.shared.hidesNavigation.toggle() }
    /// Folds or unfolds the Personal Toolbar.
    @objc func togglePersonal() { Preferences.shared.hidesPersonal.toggle() }
    /// Shows the page's source text.
    @objc func viewSource() { model?.send("viewSource") }
    /// One page back.
    @objc func goBack() { model?.send("back") }
    /// One page forward.
    @objc func goForward() { model?.send("forward") }
    /// Shows the Home page.
    @objc func goHome() { model?.goHome() }
    /// Opens the Library at the history.
    @objc func showHistory() { LibraryWindow.show(.history) }
    /// Opens the Library at the bookmarks.
    @objc func showBookmarks() { LibraryWindow.show(.bookmarks) }
    /// Opens the Library at the downloads.
    @objc func showDownloads() { LibraryWindow.show(.downloads) }
    /// Adds or removes a bookmark for the page.
    @objc func toggleBookmark() { model?.toggleBookmark() }
    /// Goes to the tab beside the front one; the item's tag says on which side.
    @objc func switchTab(_ item: NSMenuItem) {
        guard let model, let index = model.tabs.firstIndex(where: { $0.id == model.selectedTab }) else { return } // Needs a tab.
        let next = (index + item.tag + model.tabs.count) % model.tabs.count // Goes round at the ends.
        model.send("selectTab", ["id": model.tabs[next].id]) // Show it.
    }
    /// Opens the project's page, whose address the build script writes into the app.
    @objc func openProject() {
        guard let url = Bundle.main.object(forInfoDictionaryKey: "MarinerProjectURL") as? String else { return } // Missing in private builds.
        model?.send("newTab", ["url": url, "background": false]) // In a tab of its own.
    }
}

/// The menu for a right-click in a page.
enum PageMenu {
    /// A menu item that carries its own job.
    private final class ClosureItem: NSMenuItem {
        private let job: () -> Void // What it does.
        /// Makes the item.
        init(_ title: String, _ job: @escaping () -> Void) {
            self.job = job // Remember it.
            super.init(title: title, action: #selector(run), keyEquivalent: "") // No key.
            target = self // It does the job itself.
        }
        /// Menus are never read from a file here.
        required init(coder: NSCoder) { fatalError("not used") }
        /// Does the job.
        @objc private func run() { job() }
    }

    /// Builds the menu for what was clicked, and shows it.
    static func show(_ info: ContextInfo, for controller: BrowserController) {
        let model = controller.model // Takes the orders.
        let menu = NSMenu() // Starts empty.
        /// Adds a group of items, with a line before it if needed.
        func group(_ items: [NSMenuItem]) {
            if !menu.items.isEmpty, !items.isEmpty { menu.addItem(.separator()) } // Never two lines in a row.
            items.forEach(menu.addItem) // Add them.
        }
        if !info.link.isEmpty { // A link was clicked.
            group([ // What a link offers.
                ClosureItem("Open Link in New Tab") { model.send("newTab", ["url": info.link, "background": true]) }, // Behind this one.
                ClosureItem("Open Link in New Window") { model.send("newWindow", ["isPrivate": model.isPrivate, "url": info.link]) }, // Of the same kind.
                ClosureItem("Bookmark Link") { model.send("toggleBookmark", ["url": info.link, "title": info.linkText.isEmpty ? info.link : info.linkText]) }, // Keep it.
                ClosureItem("Save Link As a File") { model.send("saveFile", ["url": info.link]) }, // Into the Downloads folder.
                ClosureItem("Copy Link Location") { model.send("copyText", ["text": info.link]) }, // The classic words.
            ].filter { info.link.hasPrefix("http") || $0.title.hasPrefix("Copy") }) // Script and mail links can only be copied.
        }
        for (address, kind) in [(info.image, "Image"), (info.media, "Media")] where address.hasPrefix("http") { // A picture or a film was clicked.
            group([ // What a picture or film offers.
                ClosureItem("View \(kind) in New Tab") { model.send("newTab", ["url": address, "background": false]) }, // On its own.
                ClosureItem("Save \(kind)") { model.send("saveFile", ["url": address]) }, // Into the Downloads folder.
                ClosureItem("Copy \(kind) Location") { model.send("copyText", ["text": address]) }, // Its address.
            ])
        }
        if info.editable { // A text field was clicked.
            group([ // What a text field offers.
                ClosureItem("Cut") { model.send("edit", ["command": "cmd_cut"]) }, // Does nothing without marked text.
                ClosureItem("Copy") { model.send("edit", ["command": "cmd_copy"]) }, // The same.
                ClosureItem("Paste") { model.send("edit", ["command": "cmd_paste"]) }, // From the clipboard.
                ClosureItem("Select All") { model.send("edit", ["command": "cmd_selectAll"]) }, // Everything in the field.
            ])
        } else if !info.selection.isEmpty { // Text is marked.
            let words = info.selection.count > 24 ? info.selection.prefix(24) + "\u{2026}" : info.selection.prefix(24) // Short enough for a menu.
            group([ // What marked text offers.
                ClosureItem("Copy") { model.send("copyText", ["text": info.selection]) }, // To the clipboard.
                ClosureItem("Search \(Preferences.shared.engine.rawValue) for \u{201C}\(words)\u{201D}") { model.send("newTab", ["url": Preferences.shared.engine.address(for: info.selection), "background": false]) }, // In a new tab.
            ])
        }
        if menu.items.isEmpty { // Only the page itself was clicked.
            let back = ClosureItem("Back") { model.send("back") } // One page back.
            let forward = ClosureItem("Forward") { model.send("forward") } // One page forward.
            menu.autoenablesItems = false // The next two lines decide.
            back.isEnabled = model.page.canGoBack // Needs an earlier page.
            forward.isEnabled = model.page.canGoForward // Needs a later page.
            group([back, forward, ClosureItem("Reload") { model.send("reload", ["hard": false]) }]) // Moving about.
            group([ // What the page itself offers.
                ClosureItem("Bookmark This Page") { model.toggleBookmark() }, // Keep it.
                ClosureItem("Print\u{2026}") { model.send("print") }, // On paper.
                ClosureItem("View Page Source") { model.send("viewSource") }, // The text behind it.
            ])
        }
        let height = NSScreen.screens.first?.frame.height ?? 0 // Gecko counts from the top, AppKit from the bottom.
        menu.popUp(positioning: nil, at: NSPoint(x: info.x, y: height - info.y), in: nil) // At the pointer.
    }
}
