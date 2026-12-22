import Foundation // Supplies NSCondition and JSON handling.

/// Carries orders from Swift to one Gecko window.
///
/// Gecko's JavaScript can call Swift at any time, but not the other way round: a JavaScript function that is
/// handed to native code only works while other JavaScript is running, and clicks arrive when none is. So Swift
/// puts its orders into this queue. A worker thread in JavaScript (orders.js) waits here for the next one and
/// posts it to the window.
final class OrderQueue {
    private let condition = NSCondition() // Lets one thread wait for the other.
    private var orders: [String] = [] // JSON texts, oldest first.
    private var isClosed = false // Whether the window is gone.
    private var lent: UnsafeMutablePointer<CChar>? // The text that JavaScript is reading right now.

    /// Adds an order. Called on the main thread.
    func send(_ order: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: order), // Both sides speak JSON.
              let text = String(data: data, encoding: .utf8) else { return } // Cannot fail for plain values.
        condition.lock() // One thread at a time.
        orders.append(text) // At the end of the line.
        condition.signal() // Wake the worker.
        condition.unlock() // Let it work.
    }

    /// Waits for the next order; nil means that the window is gone. Called on the worker's thread.
    func next() -> UnsafePointer<CChar>? {
        condition.lock() // One thread at a time.
        defer { condition.unlock() } // In every case.
        while orders.isEmpty && !isClosed { condition.wait() } // Sleeps, and costs nothing.
        free(lent) // JavaScript has copied the last text by now.
        lent = isClosed ? nil : strdup(orders.removeFirst()) // The oldest order, or the end.
        return UnsafePointer(lent) // Valid until the next call.
    }

    /// Ends the queue, which also ends the worker.
    func close() {
        condition.lock() // One thread at a time.
        isClosed = true // There will be no more orders.
        condition.broadcast() // Wake the worker, so that it can leave.
        condition.unlock() // Let it go.
    }

    /// Frees the last text.
    deinit { free(lent) }
}
