import MarinerCore // Supplies the message types.
import SwiftUI // Draws the interface.

/// Everything above the page: tabs, navigation, location and bookmarks.
struct TopBars: View {
    unowned let controller: BrowserController // The window's controller, which outlives this view.
    @EnvironmentObject private var model: BrowserModel // What the window shows.
    @EnvironmentObject private var preferences: Preferences // Which toolbars are folded.

    /// The four bars, one below the other.
    var body: some View {
        VStack(spacing: 0) { // Without gaps.
            TabStrip() // In the title bar.
            HStack(spacing: 0) { // The throbber stands beside two bars.
                VStack(spacing: 0) { // Those two bars.
                    Foldable(isFolded: $preferences.hidesNavigation, height: Metrics.navigation, name: "Navigation Toolbar") { NavigationBar() } // The big buttons.
                    LocationBar(controller: controller) // The address.
                }
                Throbber(isActive: model.page.loading) // The night sky with its comets.
                    .frame(width: preferences.hidesNavigation ? 40 : 84) // Square in both cases.
                    .padding(.vertical, preferences.hidesNavigation ? 4 : 6) // A little air.
                    .padding(.trailing, 8) // The same at the side.
                    .background(BarBackground(isPrivate: model.isPrivate)) // The bar goes on behind it.
                    .onTapGesture { model.goHome() } // As in the old days, it leads home.
                    .help("Go to your Home page") // Explains itself.
                    .accessibilityLabel(model.page.loading ? "Loading" : "Idle") // For VoiceOver.
            }
            .frame(height: Metrics.location + (preferences.hidesNavigation ? Metrics.folded : Metrics.navigation)) // Both bars together.
            Foldable(isFolded: $preferences.hidesPersonal, height: Metrics.personal, name: "Personal Toolbar") { PersonalBar() } // The bookmarks.
        }
        .foregroundStyle(Palette.ink) // The usual text color.
        .frame(maxHeight: .infinity, alignment: .top) // Starts at the upper edge.
    }
}

/// A toolbar with a grip that folds it away, as Communicator had.
struct Foldable<Content: View>: View {
    @Binding var isFolded: Bool // Kept in the settings.
    let height: CGFloat // Its height when it is open.
    let name: String // For the help text.
    @ViewBuilder let content: Content // What it contains.
    @EnvironmentObject private var model: BrowserModel // Knows about private windows.

    /// The grip and the content.
    var body: some View {
        HStack(spacing: 0) { // Side by side.
            Button { isFolded.toggle() } label: { // The grip is a button.
                Grip(isFolded: isFolded) // A ribbed handle.
            }
            .buttonStyle(.plain) // It draws itself.
            .help("\(isFolded ? "Show" : "Hide") \(name)") // Says what a click does.
            .accessibilityLabel("\(isFolded ? "Show" : "Hide") \(name)") // For VoiceOver.
            if !isFolded { content } // Nothing else when it is folded.
            Spacer(minLength: 0) // Keeps everything at the left.
        }
        .frame(height: isFolded ? Metrics.folded : height) // Folded bars leave a thin line.
        .background(BarBackground(isPrivate: model.isPrivate)) // The raised look.
    }
}

/// The ribbed handle at the left end of a toolbar.
private struct Grip: View {
    let isFolded: Bool // Lies flat when the toolbar is folded.
    @State private var isHovered = false // Whether the pointer is over it.

    /// Rows of tiny dots, lit from above.
    var body: some View {
        Canvas { context, size in // Drawn by hand, because it is so small.
            for x in stride(from: 3.0, to: size.width - 2, by: 3) { // From left to right.
                for y in stride(from: 3.0, to: size.height - 2, by: 3) { // From top to bottom.
                    context.fill(Path(CGRect(x: x, y: y, width: 1, height: 1)), with: .color(isHovered ? Palette.teal : Palette.shadow)) // The dot.
                    context.fill(Path(CGRect(x: x + 1, y: y + 1, width: 1, height: 1)), with: .color(Palette.highlight)) // Its light.
                }
            }
        }
        .frame(width: isFolded ? 64 : 12) // Easier to hit when it is thin.
        .contentShape(Rectangle()) // The gaps between the dots count too.
        .onHover { isHovered = $0 } // Follows the pointer.
    }
}

/// The big buttons with their names.
private struct NavigationBar: View {
    @EnvironmentObject private var model: BrowserModel // Knows which buttons work.

    /// The classic order, from left to right.
    var body: some View {
        HStack(spacing: 2) { // Close together.
            button("Back", "arrowshape.backward.fill", isOn: model.page.canGoBack) { model.send("back") } // One page back.
            button("Forward", "arrowshape.forward.fill", isOn: model.page.canGoForward) { model.send("forward") } // One page forward.
            button("Reload", "arrow.clockwise") { model.send("reload", ["hard": NSEvent.modifierFlags.contains(.shift)]) } // Shift fetches everything anew.
            button("Home", "house.fill") { model.goHome() } // The Home page.
            Divider().frame(height: 34).padding(.horizontal, 4) // Moving about on the left, tools on the right.
            button("Find", "magnifyingglass") { model.isFinding = true } // Opens the find bar.
            button("Library", "books.vertical.fill") { LibraryWindow.show(.bookmarks) } // Bookmarks, history and downloads.
            button("Print", "printer.fill", isOn: !model.page.url.isEmpty) { model.send("print") } // The Mac's own dialog.
            button("Stop", "octagon.fill", isOn: model.page.loading, tint: Palette.alarm) { model.send("stop") } // Lights up while a page loads.
        }
        .padding(.leading, 4) // Away from the grip.
    }

    /// Makes one button.
    private func button(_ name: String, _ symbol: String, isOn: Bool = true, tint: Color = Palette.teal, action: @escaping () -> Void) -> some View {
        Button(action: action) { // What it does.
            VStack(spacing: 3) { // The picture above the name.
                Image(systemName: symbol) // One of the Mac's own symbols.
                    .font(.system(size: 18, weight: .medium)) // Big, as it used to be.
                    .foregroundStyle(isOn ? tint : Palette.faint.opacity(0.5)) // Gray when it cannot be used.
                    .frame(height: 22) // Lines up all the names.
                Text(name).font(.system(size: 11)) // The name.
            }
            .frame(minWidth: 50) // Wide enough to hit.
            .padding(.vertical, 5) // Room for the bevel.
        }
        .buttonStyle(BevelButtonStyle()) // Raised under the pointer.
        .disabled(!isOn) // Cannot be pressed.
    }
}

/// The bookmarks that are always at hand.
private struct PersonalBar: View {
    @EnvironmentObject private var model: BrowserModel // Knows the bookmarks.

    /// All bookmarks in a row, which can be scrolled.
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) { // There may be many.
            HStack(spacing: 2) { // Close together.
                if model.bookmarks.isEmpty { // A new user has none.
                    Text("Click the bookmark in the location bar to keep a page here.") // Says how to get some.
                        .font(.system(size: 11)).foregroundStyle(Palette.faint) // Quietly.
                }
                ForEach(model.bookmarks) { bookmark in // One button for each.
                    Button { open(bookmark) } label: { // Command-click opens a tab.
                        Label(bookmark.title, systemImage: "bookmark.fill") // The picture and the name.
                            .font(.system(size: 11)).lineLimit(1) // On one line.
                            .frame(maxWidth: 170) // Long names are cut.
                            .fixedSize() // Short names take less room.
                            .padding(.horizontal, 7).padding(.vertical, 4) // Room for the bevel.
                    }
                    .buttonStyle(BevelButtonStyle()) // Raised under the pointer.
                    .help(bookmark.url) // Shows where it leads.
                    .contextMenu { // A right-click offers more.
                        Button("Open in New Tab") { model.send("newTab", ["url": bookmark.url, "background": false]) } // Beside the others.
                        Button("Delete Bookmark") { model.send("removeBookmark", ["id": bookmark.id]) } // For good.
                    }
                }
            }
            .padding(.horizontal, 6) // Away from the grip.
        }
    }

    /// Opens a bookmark here, or in a new tab.
    private func open(_ bookmark: Bookmark) {
        let wantsTab = NSEvent.modifierFlags.contains(.command) // The usual sign for a new tab.
        model.send(wantsTab ? "newTab" : "navigate", ["url": bookmark.url, "background": wantsTab]) // Either way.
    }
}
