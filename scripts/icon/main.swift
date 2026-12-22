import AppKit // Writes the picture.
import SwiftUI // Draws it.

// Draws the app icon with the same code as the throbber. Usage: make-icon <size> <file.png>
/// The emblem on a rounded tile, with a comet passing by.
struct Icon: View {
    /// The scene, framed as macOS icons are.
    var body: some View {
        Canvas { context, size in Throbber.draw(in: &context, size: size, time: 1.32) } // A moment with a good comet.
            .frame(width: 824, height: 824) // Apple's grid leaves a border.
            .clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous)) // Apple's corners.
            .shadow(color: .black.opacity(0.3), radius: 12, y: 10) // Apple's shadow.
            .frame(width: 1024, height: 1024) // The full tile.
    }
}

let size = Double(CommandLine.arguments[1])! // The width in pixels.
let file = URL(fileURLWithPath: CommandLine.arguments[2]) // Where to write it.
MainActor.assumeIsolated { // Scripts run on the main thread.
    let renderer = ImageRenderer(content: Icon()) // Turns the view into pixels.
    renderer.scale = size / 1024 // Smaller sizes are drawn anew, not shrunk.
    let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!) // Takes the pixels.
    try! bitmap.representation(using: .png, properties: [:])!.write(to: file) // Writes them.
}
