import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
let canvas = NSSize(width: 1024, height: 1024)
func color(_ rgb: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}
func rounded(_ rect: NSRect, radius: CGFloat, fill: NSColor, stroke: NSColor? = nil, width: CGFloat = 0) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    fill.setFill(); path.fill()
    if let stroke { stroke.setStroke(); path.lineWidth = width; path.stroke() }
}
let master = NSImage(size: canvas, flipped: false) { _ in
    let bg = NSBezierPath(roundedRect: NSRect(x: 76, y: 76, width: 872, height: 872), xRadius: 206, yRadius: 206)
    NSGradient(starting: color(0x334155), ending: color(0x111827))?.draw(in: bg, angle: -90)
    color(0x536478).setStroke(); bg.lineWidth = 7; bg.stroke()
    // A second offset workstation symbolizes virtualized layers.
    rounded(NSRect(x: 298, y: 410, width: 473, height: 300), radius: 54,
            fill: color(0x263548), stroke: color(0x8494AA), width: 26)
    // Main display and its inset screen.
    rounded(NSRect(x: 239, y: 329, width: 461, height: 310), radius: 53,
            fill: color(0x0C1727), stroke: color(0xE3EAF4), width: 29)
    rounded(NSRect(x: 280, y: 370, width: 379, height: 228), radius: 26,
            fill: color(0x152842))
    // Monitor stand.
    color(0xE3EAF4).setFill()
    NSBezierPath(roundedRect: NSRect(x: 443, y: 259, width: 56, height: 83), xRadius: 14, yRadius: 14).fill()
    NSBezierPath(roundedRect: NSRect(x: 366, y: 249, width: 208, height: 27), xRadius: 13, yRadius: 13).fill()
    // Green health mark: a status signal rather than another letter.
    let line = NSBezierPath()
    line.move(to: NSPoint(x: 322, y: 477)); line.line(to: NSPoint(x: 415, y: 477))
    line.line(to: NSPoint(x: 449, y: 517)); line.line(to: NSPoint(x: 492, y: 434))
    line.line(to: NSPoint(x: 530, y: 477)); line.line(to: NSPoint(x: 603, y: 477))
    line.lineWidth = 20; line.lineCapStyle = .round; line.lineJoinStyle = .round
    color(0x5DE0A0).setStroke(); line.stroke()
    let badge = NSBezierPath(ovalIn: NSRect(x: 638, y: 311, width: 115, height: 115))
    color(0x152238).setFill(); badge.fill()
    let dot = NSBezierPath(ovalIn: NSRect(x: 657, y: 330, width: 77, height: 77))
    color(0x5DE0A0).setFill(); dot.fill()
    return true
}
let sizes: [(String, Int)] = [
    ("icon_16x16.png",16), ("icon_16x16@2x.png",32),
    ("icon_32x32.png",32), ("icon_32x32@2x.png",64),
    ("icon_128x128.png",128), ("icon_128x128@2x.png",256),
    ("icon_256x256.png",256), ("icon_256x256@2x.png",512),
    ("icon_512x512.png",512), ("icon_512x512@2x.png",1024)
]
for (filename, size) in sizes {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0), let context = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("Cannot allocate bitmap")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    master.draw(in: NSRect(x: 0, y: 0, width: size, height: size), from: .zero,
                operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else { fatalError("PNG generation failed") }
    try data.write(to: root.appendingPathComponent(filename))
}
