import Foundation // Supplies JSON handling.

/// One tab in the strip.
public struct TabInfo: Codable, Identifiable, Equatable {
    public let id: Int // Its number, chosen by the JavaScript side.
    public let title: String // The page's title, which may be empty.
    public let url: String // The page's address, empty for the start page.
    public let icon: String // A "data:" address with a picture, or empty.
    public let loading: Bool // Whether the page is on its way.

    /// The text to show in the strip.
    public var label: String {
        if !title.isEmpty { return title } // The page's own words come first.
        return url.isEmpty ? "Start Page" : AddressParser.displayHost(url) // Otherwise its site.
    }
}

/// All tabs of a window.
public struct TabsMessage: Codable {
    public let selected: Int // The front tab's number.
    public let tabs: [TabInfo] // From left to right.
}

/// The page in front.
public struct PageInfo: Codable, Equatable {
    public var id = 0 // The tab's number.
    public var url = "" // The address for the location field.
    public var canGoBack = false // Whether there is an earlier page.
    public var canGoForward = false // Whether there is a later page.
    public var loading = false // Whether the page is on its way.
    public var progress = 1.0 // From 0 to 1.
    public var security = "none" // "secure", "warning" or "none".
    public var status = "" // Gecko's own words for what it is doing.
    public var zoom = 1.0 // 1 is the normal size.

    /// Makes an empty page, for a window that is still opening.
    public init() {} // The values above will do.
}

/// One bookmark.
public struct Bookmark: Codable, Identifiable, Equatable {
    public let id: String // Gecko's own identifier.
    public let title: String // Its name.
    public let url: String // Its address.
}

/// One page from the history.
public struct Visit: Codable, Identifiable, Equatable {
    public let url: String // Its address.
    public let title: String // Its title, which may be empty.
    public let visited: Double // Milliseconds since 1970, as JavaScript counts.
    public var id: String { url } // The database has each address once.
    public var date: Date { Date(timeIntervalSince1970: visited / 1000) } // The same moment for Swift.
    public var label: String { title.isEmpty ? url : title } // The text to show.
}

/// One download.
public struct DownloadInfo: Codable, Identifiable, Equatable {
    public let id: String // A number that is never used twice.
    public let name: String // The file's name.
    public let path: String // Where the file is.
    public let url: String // Where it came from.
    public let state: String // "active", "done", "failed" or "canceled".
    public let progress: Double // From 0 to 1, or -1 when the size is unknown.
    public let bytes: Double // How much has arrived.
    public let started: Double // Milliseconds since 1970.
}

/// What was under the pointer at a right-click.
public struct ContextInfo: Codable {
    public let x: Double // From the screen's left edge.
    public let y: Double // From the screen's top edge.
    public let link: String // The link's address, or empty.
    public let linkText: String // The link's text, or empty.
    public let image: String // The picture's address, or empty.
    public let media: String // The film's address, or empty.
    public let editable: Bool // Whether the element takes typing.
    public let selection: String // The marked text, or empty.
    public let page: String // The page's address.
}

/// One text field in a question.
public struct QuestionField: Codable {
    public let name: String // The key for the answer.
    public let label: String // The text beside the field, or empty.
    public let value: String // What it contains at first.
    public let secure: Bool // Whether the typing is hidden.
}

/// A question that Gecko or a page asks the user.
public struct Question: Codable {
    public let id: String // Links the answer to the question.
    public let title: String // The sheet's heading.
    public let text: String // The sheet's text.
    public let buttons: [String] // The first one means yes.
    public var fields: [QuestionField]? // Text fields, if any.
    public var checkLabel: String? // A tick box, if any.
    public var checked: Bool? // Whether it starts ticked.
    public var warning: String? // An extra line about a danger.
    public var cautious: Bool? // Whether Return should not say yes.
}

/// A list of anything, as the JavaScript side sends it.
public struct ItemsMessage<Item: Codable>: Codable {
    public let items: [Item] // The list.
    public var token: Int? // Tells which request this answers.
}

/// The first message from a new window.
public struct ReadyMessage: Codable {
    public let isPrivate: Bool // Whether it is a private window.
    public let addresses: [String] // What it was asked to open.
}

/// The kind of a message, which is read before the rest.
public struct Envelope: Codable {
    public let type: String // For example "tabs" or "page".
}

/// Turns messages into Swift values.
public enum MessageDecoder {
    /// Reads a message as the given type; nil means that it does not fit.
    public static func decode<Message: Decodable>(_ type: Message.Type, from text: String) -> Message? {
        do { // A mismatch between both sides is a bug, so it must be seen.
            return try JSONDecoder().decode(type, from: Data(text.utf8)) // The usual case.
        } catch { // The message does not fit.
            NSLog("Mariner could not read a \(type) message: \(error)") // Leaves a trace, without the content.
            return nil // The caller skips it.
        }
    }
}
