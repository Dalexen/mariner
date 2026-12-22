import Foundation // Supplies URL handling.

/// The search services that the user can choose from.
public enum SearchEngine: String, CaseIterable, Identifiable {
    case duckDuckGo = "DuckDuckGo" // The default, because it keeps no profile of its visitors.
    case google = "Google" // The best known.
    case bing = "Bing" // Microsoft's.
    case wikipedia = "Wikipedia" // For looking things up.

    /// SwiftUI needs a stable identity for lists.
    public var id: String { rawValue } // The name is unique.

    /// The address that comes before the words to search for.
    private var prefix: String {
        switch self { // Each service has its own.
        case .duckDuckGo: return "https://duckduckgo.com/?q=" // DuckDuckGo's form.
        case .google: return "https://www.google.com/search?q=" // Google's form.
        case .bing: return "https://www.bing.com/search?q=" // Bing's form.
        case .wikipedia: return "https://en.wikipedia.org/w/index.php?search=" // Wikipedia's form.
        }
    }

    /// Builds the address of a results page.
    public func address(for words: String) -> String {
        var allowed = CharacterSet.alphanumerics // Letters and digits are always safe.
        allowed.insert(charactersIn: "-._~") // So are these four; everything else is encoded.
        return prefix + (words.addingPercentEncoding(withAllowedCharacters: allowed) ?? "") // Put both parts together.
    }
}

/// Decides whether typed text is an address or a search.
public enum AddressParser {
    /// Schemes that may be typed without "//" after them.
    private static let plainSchemes = ["about:", "data:", "view-source:", "mailto:"] // A short list avoids mistakes such as "note: buy milk".

    /// Returns the address to load, or nil when there is nothing to load.
    public static func address(for input: String, engine: SearchEngine) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines) // Pasted text often has spaces around it.
        guard !text.isEmpty else { return nil } // Nothing typed, nothing to do.
        let lower = text.lowercased() // Makes the comparisons below simple.
        if lower.hasPrefix("javascript:") { // Pasting such text is a known trick to attack the open page.
            return engine.address(for: text) // Search for it instead of running it.
        }
        if lower.range(of: "^[a-z][a-z0-9+.-]*://", options: .regularExpression) != nil { // A complete address.
            return text // Take it as it is.
        }
        if plainSchemes.contains(where: lower.hasPrefix) { // One of the schemes listed above.
            return text // Take it as it is.
        }
        if text.hasPrefix("/") || text.hasPrefix("~/") { // A file on this Mac.
            return URL(fileURLWithPath: (text as NSString).expandingTildeInPath).absoluteString // Encodes spaces and the like.
        }
        if looksLikeHost(lower) { // For example "example.com/page".
            return (isLocal(lower) ? "http://" : "https://") + text // Machines at home rarely have certificates.
        }
        return engine.address(for: text) // Everything else is a search.
    }

    /// Takes the part before the first slash, question mark or hash sign.
    private static func hostAndPort(_ text: String) -> Substring {
        text.prefix { !"/?#".contains($0) } // Addresses end their host there.
    }

    /// Tells whether the text begins like the name of a computer.
    static func looksLikeHost(_ text: String) -> Bool {
        guard !text.contains(where: \.isWhitespace) else { return false } // Names have no spaces.
        let start = String(hostAndPort(text)) // Only the beginning matters.
        if start.range(of: "^\\[[0-9a-f:]+\\](:\\d+)?$", options: .regularExpression) != nil { return true } // An IPv6 address.
        let parts = start.split(separator: ":", omittingEmptySubsequences: false) // Separates the port.
        guard parts.count <= 2, let host = parts.first, !host.isEmpty else { return false } // One port at most.
        if parts.count == 2, UInt16(parts[1]) == nil { return false } // A port is a number up to 65535.
        if host == "localhost" { return true } // This Mac.
        let labels = host.split(separator: ".", omittingEmptySubsequences: false) // For example "www", "example", "com".
        guard labels.count > 1, labels.allSatisfy(isLabel), let last = labels.last else { return parts.count == 2 && isLabel(host) } // A bare name needs a port.
        if labels.allSatisfy({ UInt8($0) != nil }) { return labels.count == 4 } // An IPv4 address has four numbers.
        return last.count >= 2 && last.first?.isLetter == true // "3.14" is not an address, but "example.com" is.
    }

    /// Tells whether one part of a name is well formed.
    private static func isLabel(_ label: Substring) -> Bool {
        !label.isEmpty && label.count <= 63 && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" } // The rules of the domain name system, plus underscores.
    }

    /// Tells whether a name belongs to this Mac or its network.
    static func isLocal(_ text: String) -> Bool {
        let start = hostAndPort(text) // Only the beginning matters.
        if start.hasPrefix("[") { return true } // Typed IPv6 addresses are nearly always local.
        let host = String(start.split(separator: ":").first ?? "") // Without the port.
        let numbers = host.split(separator: ".").compactMap { UInt8($0) } // Four numbers for an IPv4 address.
        if numbers.count == 4 { return numbers[0] == 10 || numbers[0] == 127 || (numbers[0] == 192 && numbers[1] == 168) || (numbers[0] == 172 && (16...31).contains(numbers[1])) } // The private ranges.
        return host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".local") || !host.contains(".") // Names without a dot live on the local network.
    }

    /// Shortens an address for places with little room.
    public static func displayHost(_ address: String) -> String {
        guard let host = URL(string: address)?.host else { return address } // Not every address has a host.
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host // "www." says nothing.
    }
}
