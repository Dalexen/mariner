@testable import MarinerCore // The code under test.
import XCTest // Apple's test framework.

/// Checks how typed text becomes an address.
final class AddressParserTests: XCTestCase {
    /// Runs the parser with the default search service.
    private func parse(_ text: String) -> String? {
        AddressParser.address(for: text, engine: .duckDuckGo) // The engine only matters for searches.
    }

    /// Complete addresses stay as they are.
    func testKeepsCompleteAddresses() {
        XCTAssertEqual(parse("https://example.com/a?b=c#d"), "https://example.com/a?b=c#d") // A web page.
        XCTAssertEqual(parse("  about:support \n"), "about:support") // Spaces around it go away.
    }

    /// Names of sites get a scheme.
    func testCompletesHosts() {
        XCTAssertEqual(parse("example.com"), "https://example.com") // The common case.
        XCTAssertEqual(parse("example.com:8443/x"), "https://example.com:8443/x") // With a port and a path.
        XCTAssertEqual(parse("localhost:3000"), "http://localhost:3000") // This Mac.
        XCTAssertEqual(parse("192.168.1.1"), "http://192.168.1.1") // A router at home.
        XCTAssertEqual(parse("8.8.8.8"), "https://8.8.8.8") // A public number.
        XCTAssertEqual(parse("[::1]:8080"), "http://[::1]:8080") // The newer kind of number.
        XCTAssertEqual(parse("münchen.de"), "https://münchen.de") // Letters beyond English.
    }

    /// Everything else is a search.
    func testSearchesForWords() {
        XCTAssertEqual(parse("tide tables"), "https://duckduckgo.com/?q=tide%20tables") // Two words.
        XCTAssertEqual(parse("3.14"), "https://duckduckgo.com/?q=3.14") // A number is not a site.
        XCTAssertEqual(parse("a&b=c"), "https://duckduckgo.com/?q=a%26b%3Dc") // Signs with a meaning are encoded.
        XCTAssertEqual(parse("note: buy milk"), "https://duckduckgo.com/?q=note%3A%20buy%20milk") // A colon is not a scheme.
        XCTAssertEqual(parse("what is example.com"), "https://duckduckgo.com/?q=what%20is%20example.com") // A site inside a question.
    }

    /// Script addresses never run in the open page.
    func testNeverRunsScripts() {
        XCTAssertEqual(parse("JavaScript:alert(1)"), "https://duckduckgo.com/?q=JavaScript%3Aalert%281%29") // Whatever the case.
    }

    /// Paths become file addresses.
    func testOpensFiles() {
        XCTAssertEqual(parse("/tmp/my file.html"), "file:///tmp/my%20file.html") // The space is encoded.
    }

    /// Empty text does nothing.
    func testIgnoresEmptyText() {
        XCTAssertNil(parse("   ")) // Only spaces.
    }

    /// Short names leave out what says nothing.
    func testShortensHosts() {
        XCTAssertEqual(AddressParser.displayHost("https://www.example.com/a"), "example.com") // Without "www.".
        XCTAssertEqual(AddressParser.displayHost("about:support"), "about:support") // Nothing to shorten.
    }

    /// Messages from JavaScript can be read.
    func testDecodesMessages() {
        let text = #"{"type":"tabs","selected":2,"tabs":[{"id":2,"title":"","url":"https://www.example.com/","icon":"","loading":true}]}"# // As navigator.js sends it.
        let message = MessageDecoder.decode(TabsMessage.self, from: text) // Read it.
        XCTAssertEqual(message?.tabs.first?.label, "example.com") // An untitled page shows its site.
        XCTAssertNil(MessageDecoder.decode(TabsMessage.self, from: "{}")) // A message that does not fit is skipped.
    }
}
