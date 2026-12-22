import Darwin // Supplies dlopen and dlsym.
import Foundation // Supplies Bundle.

/// Loads Firefox's engine into this process and starts it.
///
/// Gecko's library, XUL, exports a single C function that returns a C++ object with virtual methods.
/// Swift cannot call C++ methods by name here, but on macOS a virtual method is an entry in a table of
/// functions whose first argument is the object. So the table is read by hand. The positions below come
/// from toolkit/xre/Bootstrap.h of Firefox ESR 153, the version that scripts/fetch-gecko.sh pins.
enum GeckoRuntime {
    /// `XRE_GetBootstrap(Bootstrap::UniquePtr&)`: the pointer class is one plain pointer in memory.
    private typealias GetBootstrap = @convention(c) (UnsafeMutablePointer<UnsafeMutableRawPointer?>) -> Void
    /// `Bootstrap::NS_LogInit()`: it takes nothing but the object.
    private typealias LogInit = @convention(c) (UnsafeMutableRawPointer) -> Void
    /// `Bootstrap::XRE_main(int, char**, const BootstrapConfig&)`: it runs until the app quits.
    private typealias Main = @convention(c) (UnsafeMutableRawPointer, Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>, UnsafeRawPointer) -> Int32

    /// Places in the function table; two entries for the destructor and one for Dispose come first.
    private enum Slot {
        static let logInit = 3 // NS_LogInit.
        static let main = 6 // XRE_main, after NS_LogTerm and XRE_StartupTimelineRecord.
    }

    /// Starts Gecko and returns its exit code.
    static func run() -> Int32 {
        guard let folder = Bundle.main.executableURL?.deletingLastPathComponent(), // Contents/MacOS.
              let resources = Bundle.main.resourceURL else { // Contents/Resources.
            return fail("Mariner has to run from inside its app bundle.") // For example from "swift run".
        }
        guard let library = dlopen(folder.appendingPathComponent("XUL").path, RTLD_LAZY | RTLD_GLOBAL) else { // The engine itself.
            return fail(String(cString: dlerror())) // The system says why.
        }
        guard let symbol = dlsym(library, "XRE_GetBootstrap") else { // Its only entrance.
            return fail("This Gecko library has no XRE_GetBootstrap function.") // Not a build that Mariner knows.
        }
        var object: UnsafeMutableRawPointer? // Receives the C++ object.
        unsafeBitCast(symbol, to: GetBootstrap.self)(&object) // Ask for it; this works once per process.
        guard let bootstrap = object else { // It should always be there.
            return fail("Gecko did not start.") // Nothing can be done.
        }
        let table = bootstrap.load(as: UnsafePointer<UnsafeRawPointer>.self) // The object's first word points to its functions.
        unsafeBitCast(table[Slot.logInit], to: LogInit.self)(bootstrap) // Marks this thread as Gecko's main thread.
        let settings = resources.appendingPathComponent("navigator/application.ini").path // Says which app to run.
        guard let path = strdup(settings) else { return fail("Out of memory.") } // Gecko keeps the pointer, so it is never freed.
        let configuration: [UnsafeRawPointer?] = [nil, UnsafeRawPointer(path)] // BootstrapConfig: no built-in app data, so read the file.
        let start = unsafeBitCast(table[Slot.main], to: Main.self) // The function that runs everything.
        return configuration.withUnsafeBytes { bytes in // Gives the array's memory an address.
            start(bootstrap, CommandLine.argc, CommandLine.unsafeArgv, bytes.baseAddress!) // Returns when the user quits.
        }
    }

    /// Reports a problem that stops the launch.
    private static func fail(_ reason: String) -> Int32 {
        FileHandle.standardError.write(Data("Mariner: \(reason)\n".utf8)) // Visible in Terminal and in Console.
        return 1 // Any number but zero means failure.
    }
}
