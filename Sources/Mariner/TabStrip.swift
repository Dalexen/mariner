import AppKit // Supplies window dragging.
import MarinerCore // Supplies TabInfo.
import SwiftUI // Draws the interface.

/// The tabs, in the window's title bar.
struct TabStrip: View {
    @EnvironmentObject private var model: BrowserModel // Knows the tabs.

    /// The tabs, the plus button, and room to drag the window.
    var body: some View {
        GeometryReader { area in // The tabs share the width.
            let room = area.size.width - 80 - 44 - 30 // Without the window's buttons, the plus button and a place to drag.
            let width = min(220, max(44, room / CGFloat(max(model.tabs.count, 1)))) // Not too wide and not too narrow.
            HStack(alignment: .bottom, spacing: 0) { // They stand on the toolbar.
                ScrollViewReader { scroller in // Brings the front tab into view.
                    ScrollView(.horizontal, showsIndicators: false) { // For very many tabs.
                        HStack(alignment: .bottom, spacing: 0) { // Side by side.
                            ForEach(model.tabs) { tab in // One for each page.
                                TabButton(tab: tab, isSelected: tab.id == model.selectedTab, width: width) // Draws itself.
                                    .id(tab.id) // So that it can be scrolled to.
                            }
                        }
                    }
                    .frame(width: min(room, width * CGFloat(model.tabs.count))) // No wider than the tabs.
                    .onChange(of: model.selectedTab) { scroller.scrollTo($0) } // Follow the front tab.
                }
                Button { model.newTab() } label: { // A new tab.
                    Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 28) // A simple plus.
                }
                .buttonStyle(BevelButtonStyle()) // Raised under the pointer.
                .help("New Tab (\u{2318}T)") // With its shortcut.
                .accessibilityLabel("New Tab") // For VoiceOver.
                .padding(.leading, 5).padding(.bottom, 4) // In line with the tabs.
                Spacer(minLength: 0) // The rest is for dragging.
                if model.isPrivate { // Only in private windows.
                    Label("Private", systemImage: "eye.slash.fill").font(.system(size: 11, weight: .semibold)).padding(.trailing, 12).padding(.bottom, 12) // Says so.
                }
            }
            .padding(.leading, 80) // Room for the window's three buttons.
            .frame(width: area.size.width, height: Metrics.tabs, alignment: .bottomLeading) // Stands on the toolbar.
        }
        .frame(height: Metrics.tabs) // As high as a title bar.
        .background(WindowDragArea()) // The empty parts move the window.
        .background(Palette.strip) // Darker than the toolbars.
    }
}

/// One tab, shaped like the tab of a folder.
private struct TabButton: View {
    let tab: TabInfo // What it shows.
    let isSelected: Bool // Whether it is in front.
    let width: CGFloat // Its share of the strip.
    @EnvironmentObject private var model: BrowserModel // Takes the orders.
    @State private var isHovered = false // Whether the pointer is over it.
    @State private var drag: CGFloat = 0 // How far it has been pulled.

    /// The shape, the icon, the title and the close button.
    var body: some View {
        HStack(spacing: 6) { // Side by side.
            icon.frame(width: 16, height: 16) // The site's icon.
            if width > 80 { // Narrow tabs have room for the icon only.
                Text(tab.label).font(.system(size: 12, weight: isSelected ? .semibold : .regular)).lineLimit(1) // The page's title.
                    .frame(maxWidth: .infinity, alignment: .leading) // Takes the room that is left.
            }
            if isSelected || (isHovered && width > 80) { // Only where it is expected.
                Button { model.send("closeTab", ["id": tab.id]) } label: { // Closes the page.
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 16, height: 16) // A small cross.
                }
                .buttonStyle(BevelButtonStyle()) // Raised under the pointer.
                .accessibilityLabel("Close \(tab.label)") // For VoiceOver.
            }
        }
        .padding(.horizontal, 14) // Away from the slanted edges.
        .frame(width: width, height: isSelected ? 34 : 30) // The front tab is taller.
        .background { // The folder's shape.
            FolderTab() // Slanted at both sides.
                .fill(isSelected ? (model.isPrivate ? Palette.privateTop : Palette.barTop) : Palette.barBottom.opacity(isHovered ? 0.95 : 0.6)) // The front tab matches the toolbar.
                .overlay { FolderTab().stroke(isSelected ? Palette.highlight : Palette.shadow, lineWidth: 1) } // A fine edge.
        }
        .contentShape(FolderTab()) // Clicks beside the slanted edge belong to the neighbour.
        .onTapGesture { model.send("selectTab", ["id": tab.id]) } // Brings it to the front.
        .onHover { isHovered = $0 } // Follows the pointer.
        .offset(x: drag) // Follows the hand.
        .zIndex(drag != 0 ? 2 : isSelected ? 1 : 0) // The one that moves is on top.
        .gesture(reorder) // Can be pulled along the strip.
        .help(tab.label) // The whole title.
        .contextMenu { // A right-click offers more.
            Button("Duplicate Tab") { model.send("newTab", ["url": tab.url, "background": false]) } // The same page again.
            Button("Close Tab") { model.send("closeTab", ["id": tab.id]) } // This one.
            Button("Close Other Tabs") { for other in model.tabs where other.id != tab.id { model.send("closeTab", ["id": other.id]) } } // All but this one.
        }
        .accessibilityElement(children: .combine) // One thing for VoiceOver.
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton) // Which can be pressed.
    }

    /// The site's icon, a spinner, or a plain page.
    @ViewBuilder private var icon: some View {
        if tab.loading { // The page is on its way.
            ProgressView().controlSize(.small).scaleEffect(0.75) // The Mac's own spinner.
        } else if let image = IconCache.image(for: tab.icon) { // The site has an icon.
            Image(nsImage: image).resizable().interpolation(.high) // Scaled to fit.
        } else { // The site has none.
            Image(systemName: tab.url.isEmpty ? "sparkle" : "doc.text").font(.system(size: 12)).foregroundStyle(Palette.teal) // A star for the start page.
        }
    }

    /// Pulls the tab to another place.
    private var reorder: some Gesture {
        DragGesture(minimumDistance: 6) // A shaky click is not a pull.
            .onChanged { drag = $0.translation.width } // Follows the hand.
            .onEnded { value in // Let go.
                let steps = Int((value.translation.width / width).rounded()) // How many places it moved.
                drag = 0 // Snaps back; the new order puts it in place.
                guard steps != 0, let index = model.tabs.firstIndex(where: { $0.id == tab.id }) else { return } // It stayed.
                model.send("moveTab", ["id": tab.id, "index": min(max(index + steps, 0), model.tabs.count - 1)]) // Never beyond the ends.
            }
    }
}

/// The outline of a folder's tab.
private struct FolderTab: Shape {
    /// Slants inwards towards the top and is open at the bottom.
    func path(in rect: CGRect) -> Path {
        let slant: CGFloat = 8 // How far the edges lean.
        var path = Path() // Starts empty.
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY)) // Bottom left.
        path.addCurve(to: CGPoint(x: rect.minX + slant * 1.6, y: rect.minY + 0.5), control1: CGPoint(x: rect.minX + slant * 0.8, y: rect.maxY), control2: CGPoint(x: rect.minX + slant * 0.6, y: rect.minY + 0.5)) // Up the left edge.
        path.addLine(to: CGPoint(x: rect.maxX - slant * 1.6, y: rect.minY + 0.5)) // Along the top.
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control1: CGPoint(x: rect.maxX - slant * 0.6, y: rect.minY + 0.5), control2: CGPoint(x: rect.maxX - slant * 0.8, y: rect.maxY)) // Down the right edge.
        return path // Filling it closes the bottom.
    }
}

/// Keeps decoded icons, because SwiftUI redraws tabs often.
enum IconCache {
    private static let cache = NSCache<NSString, NSImage>() // Empties itself when memory is short.

    /// Turns a "data:" address into a picture.
    static func image(for address: String) -> NSImage? {
        guard !address.isEmpty else { return nil } // Most new tabs have none.
        if let known = cache.object(forKey: address as NSString) { return known } // Decoded before.
        guard let comma = address.firstIndex(of: ","), // The picture starts after the comma.
              let data = Data(base64Encoded: String(address[address.index(after: comma)...])), // Undo the packing.
              let image = NSImage(data: data), image.isValid else { return nil } // Not every file is a picture.
        cache.setObject(image, forKey: address as NSString) // For next time.
        return image // Ready to draw.
    }
}

/// An empty area that moves the window, like a title bar.
struct WindowDragArea: NSViewRepresentable {
    /// Makes the view.
    func makeNSView(context: Context) -> NSView { DragView() }
    /// Nothing about it ever changes.
    func updateNSView(_ view: NSView, context: Context) {}

    /// The view that reacts to the mouse.
    private final class DragView: NSView {
        /// Moves the window, or enlarges it after a double click.
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: event) } // As a title bar does.
        }
    }
}
