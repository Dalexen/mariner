import CoreGraphics // Supplies CGFloat.
import Foundation // Supplies UserDefaults.
import MarinerCore // Supplies SearchEngine.

/// The user's settings, shared by all windows and kept by macOS.
final class Preferences: ObservableObject {
    /// The only instance.
    static let shared = Preferences()
    /// Where macOS keeps the values.
    private let store = UserDefaults.standard

    /// The search service.
    @Published var engine: SearchEngine { didSet { store.set(engine.rawValue, forKey: "engine") } }
    /// The Home page; empty means the bundled start page.
    @Published var homePage: String { didSet { store.set(homePage, forKey: "homePage") } }
    /// Whether the last session's tabs come back at launch.
    @Published var restoresTabs: Bool { didSet { store.set(restoresTabs, forKey: "restoresTabs") } }
    /// Whether known trackers are blocked.
    @Published var blocksTrackers: Bool { didSet { store.set(blocksTrackers, forKey: "blocksTrackers"); applyToGecko() } }
    /// Whether insecure pages need the user's consent.
    @Published var httpsOnly: Bool { didSet { store.set(httpsOnly, forKey: "httpsOnly"); applyToGecko() } }
    /// Whether the Navigation Toolbar is folded away.
    @Published var hidesNavigation: Bool { didSet { store.set(hidesNavigation, forKey: "hidesNavigation") } }
    /// Whether the Personal Toolbar is folded away.
    @Published var hidesPersonal: Bool { didSet { store.set(hidesPersonal, forKey: "hidesPersonal") } }

    /// Reads the saved values.
    private init() {
        store.register(defaults: ["restoresTabs": true, "blocksTrackers": true]) // What a new user gets.
        engine = SearchEngine(rawValue: store.string(forKey: "engine") ?? "") ?? .duckDuckGo // An unknown name falls back.
        homePage = store.string(forKey: "homePage") ?? "" // The bundled start page.
        restoresTabs = store.bool(forKey: "restoresTabs") // On at first.
        blocksTrackers = store.bool(forKey: "blocksTrackers") // On at first.
        httpsOnly = store.bool(forKey: "httpsOnly") // Off at first, because some old sites need it off.
        hidesNavigation = store.bool(forKey: "hidesNavigation") // Visible at first.
        hidesPersonal = store.bool(forKey: "hidesPersonal") // Visible at first.
    }

    /// The Home page as an address; empty means the bundled start page.
    var homeAddress: String { AddressParser.address(for: homePage, engine: engine) ?? "" }

    /// Hands the engine's part of the settings to Gecko.
    func applyToGecko() {
        let front = Bridge.front?.model // Any window will do, because these settings are global.
        front?.send("setPreference", ["name": "privacy.trackingprotection.enabled", "value": blocksTrackers]) // Tracker lists.
        front?.send("setPreference", ["name": "dom.security.https_only_mode", "value": httpsOnly]) // Secure pages only.
    }

    /// The tabs that were open last time.
    var session: [String] {
        get { store.stringArray(forKey: "session") ?? [] } // Empty at the first launch.
        set { store.set(newValue, forKey: "session") } // Written whenever the tabs change.
    }

    /// Which of those tabs was in front.
    var sessionSelection: Int {
        get { store.integer(forKey: "sessionSelection") } // Zero at the first launch.
        set { store.set(newValue, forKey: "sessionSelection") } // Written together with the list.
    }
}

/// The part of the sizes that depends on the settings.
extension Metrics {
    /// The height of everything above the page.
    static func topHeight(_ preferences: Preferences) -> CGFloat {
        tabs + location // These two are always there.
            + (preferences.hidesNavigation ? folded : navigation) // This one can be folded.
            + (preferences.hidesPersonal ? folded : personal) // So can this one.
    }
}
