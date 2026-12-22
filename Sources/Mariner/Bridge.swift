import AppKit // Supplies NSWindow.

/// Keeps one controller for each Gecko window.
enum Bridge {
    /// The controllers, by the address of their window.
    private(set) static var controllers: [String: BrowserController] = [:]

    /// The controller of the window in front, or any other one.
    static var front: BrowserController? {
        let all = controllers.values // Every open browser window.
        return all.first { $0.window.isKeyWindow } ?? all.first { $0.window.isMainWindow } ?? all.first // The best match first.
    }

    /// Finds the native window behind an address such as "0x7f8a1c0".
    fileprivate static func window(at handle: String) -> NSWindow? {
        guard let number = UInt(handle.replacingOccurrences(of: "0x", with: ""), radix: 16), // Read the hexadecimal number.
              let pointer = UnsafeRawPointer(bitPattern: number) else { return nil } // Zero is no address.
        return Unmanaged<NSObject>.fromOpaque(pointer).takeUnretainedValue() as? NSWindow // Gecko still owns the window.
    }

    /// The order queues, which are needed on other threads as well.
    private static var queues: [String: OrderQueue] = [:]
    /// Guards the list above.
    private static let lock = NSLock()

    /// Finds a window's order queue. Can be called on any thread.
    fileprivate static func queue(for handle: String) -> OrderQueue? {
        lock.lock() // One thread at a time.
        defer { lock.unlock() } // In every case.
        return queues[handle] // Missing once the window is gone.
    }

    /// Starts to look after a window.
    fileprivate static func attach(_ handle: String) {
        guard let window = window(at: handle) else { return } // It should always be there.
        let controller = BrowserController(window: window) // Builds the native interface.
        controllers[handle] = controller // Keeps it alive.
        lock.lock() // One thread at a time.
        queues[handle] = controller.model.orders // The worker will ask for it.
        lock.unlock() // Done with the list.
    }

    /// Stops looking after a window.
    fileprivate static func detach(_ handle: String) {
        lock.lock() // One thread at a time.
        queues[handle] = nil // Another window may get the same address later.
        lock.unlock() // Done with the list.
        controllers.removeValue(forKey: handle)?.close() // Removes the native interface.
    }
}

/// Called from navigator.js when a window opens. Gecko calls it on the main thread.
@_cdecl("mariner_attach")
public func marinerAttach(_ handle: UnsafePointer<CChar>) { // Takes the window's number.
    Bridge.attach(String(cString: handle)) // Copies the text, because Gecko frees it.
}

/// Called from navigator.js for each message. Gecko calls it on the main thread.
@_cdecl("mariner_post")
public func marinerPost(_ handle: UnsafePointer<CChar>, _ json: UnsafePointer<CChar>) { // Takes the window's number and a message.
    Bridge.controllers[String(cString: handle)]?.receive(String(cString: json)) // Copies both texts.
}

/// Called from navigator.js when a window closes. Gecko calls it on the main thread.
@_cdecl("mariner_detach")
public func marinerDetach(_ handle: UnsafePointer<CChar>) { // Takes the window's number.
    Bridge.detach(String(cString: handle)) // The worker ends as well.
}

/// Called from orders.js, over and over. Gecko calls it on a worker thread, and it waits for the next order.
@_cdecl("mariner_next_order")
public func marinerNextOrder(_ handle: UnsafePointer<CChar>) -> UnsafePointer<CChar>? { // Takes the window's number, returns an order.
    Bridge.queue(for: String(cString: handle))?.next() // Nil tells the worker to stop.
}
