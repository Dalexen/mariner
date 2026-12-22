// swift-tools-version:5.9
// The line above must come first: it names the oldest Swift that can read this file.
import Foundation // Reads the environment.
import PackageDescription // Describes the package.

// Where the Gecko libraries are; scripts/fetch-gecko.sh puts them there.
let gecko = ProcessInfo.processInfo.environment["GECKO_LIB_DIR"] ?? "build/gecko/Firefox.app/Contents/MacOS"

// The package itself.
let package = Package(
    name: "Mariner", // Its name.
    platforms: [.macOS(.v12)], // Monterey is the oldest system that has every SwiftUI part in use.
    targets: [ // The parts of the project.
        // Plain logic without windows or Gecko, so that tests can run it anywhere.
        .target(name: "MarinerCore"),
        // The browser.
        .executableTarget(
            name: "Mariner", // Also the name of the program file.
            dependencies: ["MarinerCore"], // Uses the logic above.
            linkerSettings: [ // How the program is put together.
                .unsafeFlags([ // Options that Swift has no name for.
                    "-L\(gecko)", "-lmozglue", // Gecko's memory allocator has to be there from the first moment.
                    "-Xlinker", "-rpath", "-Xlinker", "@executable_path", // Finds Gecko's libraries beside the program.
                    "-Xlinker", "-export_dynamic", // Lets Gecko's JavaScript find the bridge functions.
                ]),
            ]
        ),
        // The tests for the plain logic.
        .testTarget(name: "MarinerCoreTests", dependencies: ["MarinerCore"]),
    ]
)
