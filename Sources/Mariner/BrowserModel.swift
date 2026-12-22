import Foundation // Supplies text handling.
import MarinerCore // Supplies the message types.

/// Everything that one window shows. SwiftUI redraws whatever depends on a changed value.
final class BrowserModel: ObservableObject {
    @Published var tabs: [TabInfo] = [] // The strip, from left to right.
    @Published var selectedTab = 0 // The front tab's number.
    @Published var page = PageInfo() // The page in front.
    @Published var hoveredLink = "" // The link under the pointer.
    @Published var bookmarks: [Bookmark] = [] // The Personal Toolbar.
    @Published var suggestions: [Visit] = [] // Pages that match the typed text.
    @Published var isPrivate = false // Whether this window leaves no traces.
    @Published var isFinding = false // Whether the find bar is open.
    @Published var findText = "" // What to look for.
    @Published var findMissing = false // Whether nothing was found.
    @Published var findCount = "" // For example "3 of 12".
    var suggestionToken = 0 // Tells late answers from current ones.
    let orders = OrderQueue() // Carries orders to the JavaScript side.

    /// Gives an order to the JavaScript side.
    func send(_ action: String, _ values: [String: Any] = [:]) {
        var order = values // Orders are flat dictionaries.
        order["action"] = action // The name of the order.
        orders.send(order) // Both sides speak JSON.
    }

    /// Opens what was typed into the location field.
    func open(_ input: String) {
        guard let address = AddressParser.address(for: input, engine: Preferences.shared.engine) else { return } // Nothing typed.
        send("navigate", ["url": address]) // In the front tab.
    }

    /// Asks for pages that match the typed text.
    func suggest(_ text: String) {
        suggestionToken += 1 // Older answers no longer count.
        send("suggest", ["text": text, "token": suggestionToken]) // The answer comes as a message.
    }

    /// Goes to the Home page.
    func goHome() {
        send("home", ["url": Preferences.shared.homeAddress]) // Empty means the bundled start page.
    }

    /// Opens an empty tab.
    func newTab() {
        send("newTab", ["url": "", "background": false]) // Shows the start page.
    }

    /// Whether the page in front has a bookmark.
    var isBookmarked: Bool {
        bookmarks.contains { $0.url == page.url } // The Personal Toolbar holds them all.
    }

    /// Adds a bookmark for the page in front, or removes it.
    func toggleBookmark() {
        guard !page.url.isEmpty else { return } // The start page needs none.
        let title = tabs.first { $0.id == selectedTab }?.label ?? page.url // The page's own title.
        send("toggleBookmark", ["url": page.url, "title": title]) // The list comes back as a message.
    }

    /// What the status bar says.
    var statusText: String {
        if !hoveredLink.isEmpty { return hoveredLink } // A link under the pointer comes first.
        if page.loading { return page.status.isEmpty ? "Contacting host\u{2026}" : page.status } // Then the progress.
        return "Document: Done" // The classic words.
    }

    /// Looks for the typed text in the page.
    func find(again: Bool = false, backwards: Bool = false) {
        if findText.isEmpty { findCount = ""; findMissing = false } // Nothing to look for.
        send("find", ["text": findText, "again": again, "backwards": backwards]) // Results come as messages.
    }

    /// Closes the find bar.
    func endFind() {
        guard isFinding else { return } // It was not open.
        isFinding = false // Hides the bar.
        send("endFind") // Removes the marks from the page.
    }
}
