import AppKit // Supplies windows.
import MarinerCore // Supplies SearchEngine.
import SwiftUI // Draws the interface.

/// The Settings window.
enum SettingsWindow {
    private static var window: NSWindow? // Made when first needed.

    /// Opens it.
    static func show() {
        if window == nil { // The first time.
            let new = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 420), styleMask: [.titled, .closable], backing: .buffered, defer: false) // It cannot be resized.
            new.title = "Settings" // Its name.
            new.isReleasedWhenClosed = false // It will be used again.
            new.contentView = NSHostingView(rootView: SettingsView().environmentObject(Preferences.shared)) // Drawn by SwiftUI.
            new.center() // In the middle of the screen.
            window = new // Remember it.
        }
        window?.makeKeyAndOrderFront(nil) // Bring it forward.
    }
}

/// The settings themselves.
private struct SettingsView: View {
    @EnvironmentObject private var preferences: Preferences // Saved at once, so there is no OK button.
    @State private var clearsHistory = true // What to clear: visited pages.
    @State private var clearsCookies = false // What to clear: sign-ins.
    @State private var clearsCache = true // What to clear: stored files.
    @State private var isAsking = false // Whether the question is on the screen.

    /// Three groups, one below the other.
    var body: some View {
        VStack(alignment: .leading, spacing: 16) { // With room between them.
            GroupBox("General") { // Everyday matters.
                VStack(alignment: .leading, spacing: 10) { // One below the other.
                    Picker("Search with", selection: $preferences.engine) { ForEach(SearchEngine.allCases) { Text($0.rawValue).tag($0) } } // The search service.
                    TextField("Home page (empty for the Start Page)", text: $preferences.homePage).textFieldStyle(.roundedBorder) // Any address.
                    Toggle("Reopen my tabs when Mariner starts", isOn: $preferences.restoresTabs) // Continue where you left off.
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading) // Away from the edge.
            }
            GroupBox("Privacy") { // Protection from others.
                VStack(alignment: .leading, spacing: 10) { // One below the other.
                    Toggle("Block known trackers", isOn: $preferences.blocksTrackers) // On at first.
                    Toggle("Ask before opening pages that are not encrypted", isOn: $preferences.httpsOnly) // Off at first.
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading) // Away from the edge.
            }
            GroupBox("Clear Data") { // Traces on this Mac.
                VStack(alignment: .leading, spacing: 10) { // One below the other.
                    Toggle("History", isOn: $clearsHistory) // Visited pages.
                    Toggle("Cookies and site data (signs you out of websites)", isOn: $clearsCookies) // Says what it costs.
                    Toggle("Cached files", isOn: $clearsCache) // Can always be fetched again.
                    Button("Clear\u{2026}") { isAsking = true }.disabled(!clearsHistory && !clearsCookies && !clearsCache) // Asks first.
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading) // Away from the edge.
            }
        }
        .padding(20).frame(width: 480) // Away from the edge.
        .confirmationDialog("Clear the chosen data?", isPresented: $isAsking) { // Because it cannot be undone.
            Button("Clear", role: .destructive) { // The dangerous choice.
                Bridge.front?.model.send("clearData", ["history": clearsHistory, "cookies": clearsCookies, "cache": clearsCache]) // Gecko does it.
            }
        } message: { Text("This cannot be undone.") } // Says so.
    }
}
