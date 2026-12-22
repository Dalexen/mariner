import SwiftUI // Draws the interface.

/// Mariner's emblem: a guiding star over the sea at night. Comets cross the sky while a page loads.
struct Throbber: View {
    let isActive: Bool // Whether a page is on its way.
    @Environment(\.accessibilityReduceMotion) private var reducesMotion // The user may dislike movement.

    /// One picture, or thirty in a second.
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isActive || reducesMotion)) { timeline in // Costs nothing while it rests.
            Canvas { context, size in // Drawn by hand.
                Self.draw(in: &context, size: size, time: isActive && !reducesMotion ? timeline.date.timeIntervalSinceReferenceDate : nil) // Nil means: at rest.
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)) // Soft corners.
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(LinearGradient(colors: [Palette.shadow, Palette.highlight], startPoint: .top, endPoint: .bottom))) // Sunken into the toolbar.
    }

    /// Paints the scene from back to front.
    static func draw(in context: inout GraphicsContext, size: CGSize, time: Double?) {
        let area = CGRect(origin: .zero, size: size) // The whole picture.
        let night = Gradient(colors: [Color(red: 0.02, green: 0.07, blue: 0.13), Color(red: 0.03, green: 0.24, blue: 0.29), Color(red: 0.12, green: 0.52, blue: 0.51)]) // Darkest at the top.
        context.fill(Path(area), with: .linearGradient(night, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.85))) // The sky.
        for index in 0..<16 { // A few small stars.
            let x = Double(index * 37 % 101) / 101 * size.width // Spread out, but always the same.
            let y = Double(index * 53 % 67) / 67 * size.height * 0.6 // Only in the upper part.
            let glow = 0.35 + 0.3 * sin(Double(index) + (time ?? 0) * 2) // They twinkle while a page loads.
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.2, height: 1.2)), with: .color(.white.opacity(glow))) // A dot.
        }
        if let time { // Only while a page loads.
            for index in 0..<4 { comet(index, time: time, in: &context, size: size) } // Four of them, one after the other.
        }
        var sea = Path() // The curved horizon.
        sea.addEllipse(in: CGRect(x: -size.width * 0.6, y: size.height * 0.74, width: size.width * 2.2, height: size.height * 1.2)) // Part of a big circle.
        context.fill(sea, with: .linearGradient(Gradient(colors: [Color(red: 0.01, green: 0.17, blue: 0.21), Color(red: 0.01, green: 0.06, blue: 0.1)]), startPoint: CGPoint(x: 0, y: size.height * 0.74), endPoint: CGPoint(x: 0, y: size.height))) // Darker towards the viewer.
        context.stroke(sea, with: .color(Color(red: 0.55, green: 0.93, blue: 0.88).opacity(0.75)), lineWidth: max(0.8, size.width / 90)) // The last light on the water.
        let center = CGPoint(x: size.width / 2, y: size.height * 0.42) // Where the guiding star stands.
        let radius = min(size.width, size.height) * 0.31 // How far it shines.
        context.fill(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .radialGradient(Gradient(colors: [.white.opacity(0.35), .clear]), center: center, startRadius: 0, endRadius: radius)) // Its glow.
        context.fill(star(at: center, radius: radius), with: .color(.white)) // The star.
        context.fill(halfStar(at: center, radius: radius), with: .color(Color(red: 0.55, green: 0.8, blue: 0.8))) // Its shaded side, as on a compass.
    }

    /// Paints one comet.
    private static func comet(_ index: Int, time: Double, in context: inout GraphicsContext, size: CGSize) {
        let phase = (time * 0.55 + Double(index) * 0.27).truncatingRemainder(dividingBy: 1) // From 0 to 1, then again.
        let lane = Double(index * 29 % 50) / 50 // Each has a path of its own.
        let head = CGPoint(x: size.width * (1.25 - phase * 1.6 + lane * 0.2), y: size.height * (-0.15 + lane * 0.45 + phase * 0.6)) // From the upper right to the lower left.
        let tail = CGPoint(x: head.x + size.width * 0.3, y: head.y - size.height * 0.12) // The tail points back.
        var line = Path() // The tail.
        line.move(to: tail) // From its end.
        line.addLine(to: head) // To the head.
        context.stroke(line, with: .linearGradient(Gradient(colors: [.clear, Color(red: 1, green: 0.78, blue: 0.4)]), startPoint: tail, endPoint: head), style: StrokeStyle(lineWidth: max(1, size.width / 50), lineCap: .round)) // Fades out.
        context.fill(Path(ellipseIn: CGRect(x: head.x - 1.4, y: head.y - 1.4, width: 2.8, height: 2.8)), with: .color(.white)) // The head.
    }

    /// The outline of the four-pointed star.
    static func star(at center: CGPoint, radius: CGFloat) -> Path {
        var path = Path() // Starts empty.
        for index in 0..<8 { // Four points and four notches.
            let angle = CGFloat(index) * .pi / 4 - .pi / 2 // Starts at the top.
            let distance = index % 2 == 0 ? radius : radius * 0.24 // Far out, then close in.
            let point = CGPoint(x: center.x + cos(angle) * distance, y: center.y + sin(angle) * distance) // Where that is.
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) } // Connect the points.
        }
        path.closeSubpath() // Back to the start.
        return path // Ready to fill.
    }

    /// The shaded half of each point.
    private static func halfStar(at center: CGPoint, radius: CGFloat) -> Path {
        var path = Path() // Starts empty.
        for index in stride(from: 0, to: 8, by: 2) { // Once for each point.
            let tip = CGFloat(index) * .pi / 4 - .pi / 2 // Where the point is.
            let notch = tip + .pi / 4 // And the notch after it.
            path.move(to: center) // From the middle.
            path.addLine(to: CGPoint(x: center.x + cos(tip) * radius, y: center.y + sin(tip) * radius)) // To the tip.
            path.addLine(to: CGPoint(x: center.x + cos(notch) * radius * 0.24, y: center.y + sin(notch) * radius * 0.24)) // To the notch.
            path.closeSubpath() // And back.
        }
        return path // Ready to fill.
    }
}
