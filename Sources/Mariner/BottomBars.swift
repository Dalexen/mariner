import SwiftUI // Draws the interface.

/// The status bar with the padlock, the progress, the message and the component bar.
struct StatusBar: View {
    @EnvironmentObject private var model: BrowserModel // Knows the page.

    /// The same order as in Communicator.
    var body: some View {
        HStack(spacing: 6) { // Side by side.
            Image(systemName: model.page.security == "secure" ? "lock.fill" : "lock.open").font(.system(size: 10)) // Closed or open.
                .foregroundStyle(model.page.security == "secure" ? Palette.teal : Palette.faint).frame(width: 22) // Quiet when it is open.
                .accessibilityLabel(model.page.security == "secure" ? "Secure connection" : "Connection not secure") // For VoiceOver.
            Well { // The sunken progress bar.
                GeometryReader { area in // Its full width.
                    Palette.teal.frame(width: area.size.width * (model.page.loading ? model.page.progress : 0)) // Grows from the left.
                        .animation(.easeOut(duration: 0.25), value: model.page.progress) // Smoothly.
                }
            }
            .frame(width: 120, height: 12).accessibilityHidden(true) // The text says the same.
            Well { // The sunken message field.
                Text(model.statusText).font(.system(size: 11)).lineLimit(1).truncationMode(.middle) // Long addresses are cut in the middle.
                    .padding(.horizontal, 6).frame(maxWidth: .infinity, alignment: .leading) // At the left.
            }
            .frame(height: 18) // Room for one line.
            HStack(spacing: 0) { // The component bar.
                component("macwindow.badge.plus", "New Window") { model.send("newWindow", ["isPrivate": false, "url": ""]) } // Navigator.
                component("bookmark.fill", "Bookmarks") { LibraryWindow.show(.bookmarks) } // Bookmarks.
                component("clock.fill", "History") { LibraryWindow.show(.history) } // History.
                component("arrow.down.circle.fill", "Downloads") { LibraryWindow.show(.downloads) } // Downloads.
            }
        }
        .padding(.horizontal, 6).frame(maxWidth: .infinity, maxHeight: .infinity) // The whole width.
        .foregroundStyle(Palette.ink) // The usual text color.
        .background(BarBackground(isPrivate: model.isPrivate)) // The raised look.
    }

    /// Makes one button of the component bar.
    private func component(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(Palette.teal).frame(width: 28, height: 20) } // Small, but easy to hit.
            .buttonStyle(BevelButtonStyle()).help(name).accessibilityLabel(name) // Says what it is.
    }
}

/// A sunken area.
private struct Well<Content: View>: View {
    @ViewBuilder let content: Content // What lies in it.

    /// The content with a dark edge above and a bright one below.
    var body: some View {
        content // The content.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading) // Fills the area.
            .background(Palette.field.opacity(0.45)) // Slightly brighter than the bar.
            .clipShape(RoundedRectangle(cornerRadius: 3)) // Soft corners.
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(LinearGradient(colors: [Palette.shadow, Palette.highlight], startPoint: .top, endPoint: .bottom))) // Sunken.
    }
}

/// The bar for searching inside a page.
struct FindBar: View {
    @EnvironmentObject private var model: BrowserModel // Knows the search.
    @FocusState private var isFocused: Bool // Whether typing goes here.

    /// The field, the count and the buttons.
    var body: some View {
        HStack(spacing: 6) { // Side by side.
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.teal) // Says what it is for.
            TextField("Find in page", text: $model.findText) // The words.
                .textFieldStyle(.plain).focused($isFocused).foregroundStyle(model.findMissing ? Palette.alarm : Palette.ink) // Red when there is no match.
                .onSubmit { model.find(again: true, backwards: NSEvent.modifierFlags.contains(.shift)); isFocused = true } // Return goes on, Shift-Return goes back.
                .onExitCommand { model.endFind() } // Escape closes the bar.
            Text(model.findMissing ? "Not found" : model.findCount).font(.system(size: 11)).foregroundStyle(Palette.faint).fixedSize() // For example "3 of 12".
            Button { model.find(again: true, backwards: true) } label: { Image(systemName: "chevron.up").frame(width: 22, height: 22) }.accessibilityLabel("Previous match") // Upwards.
            Button { model.find(again: true) } label: { Image(systemName: "chevron.down").frame(width: 22, height: 22) }.accessibilityLabel("Next match") // Downwards.
            Button { model.endFind() } label: { Image(systemName: "xmark").frame(width: 22, height: 22) }.accessibilityLabel("Close find bar") // Done.
        }
        .buttonStyle(BevelButtonStyle()) // For all three.
        .padding(.horizontal, 10).frame(height: 38) // Room around the text.
        .background(RoundedRectangle(cornerRadius: 7).fill(Palette.barTop).shadow(radius: 4, y: 2)) // Floats over the page.
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.shadow)) // A fine edge.
        .padding(4) // Room for the shadow.
        .onChange(of: model.findText) { _ in model.find() } // Searches while the user types.
        .onChange(of: model.isFinding) { if $0 { DispatchQueue.main.async { isFocused = true } } } // Typing goes here as soon as it opens.
    }
}
