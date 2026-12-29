import AppKit

// Draw at both Finder scales, keeping the three Finder icon positions clear.
for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600 * scale, pixelsHigh: 490 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    let ink = NSColor(white: 0.13, alpha: 1)
    let muted = NSColor(white: 0.35, alpha: 1)
    let cream = NSColor(srgbRed: 0.88, green: 0.97, blue: 0.97, alpha: 1)
    NSGradient(colors: [cream, .white, .white, cream])!.draw(in: NSMakeRect(0, 0, 600, 490), angle: 90)
    func label(_ string: String, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) {
        let text = NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
        text.draw(at: NSPoint(x: (600 - text.size().width)/2, y: y))
    }
    label("Sesle", 414, 28, .bold, ink)
    label("Drag Sesle into Applications", 386, 15, .regular, muted)
    for i in 0...12 {
        NSColor(srgbRed: 0.05, green: 0.55 + CGFloat(i)/45, blue: 0.62, alpha: 1).setFill()
        for j in (9...11).contains(i) ? [0, i-12, 12-i] : [0] {
            NSBezierPath(ovalIn: NSMakeRect(CGFloat(249 + 8*i), CGFloat(297 + 8*j), 6, 6)).fill()
        }
    }
    // Finder supplies the clickable shortcut and its filename on the left.
    NSColor(white: 0.5, alpha: 0.22).setFill()
    NSRect(x: 38, y: 195, width: 524, height: 1).fill()
    func line(_ string: String, _ y: CGFloat, _ title: Bool = false) {
        let font = NSFont.systemFont(ofSize: title ? 17 : 14, weight: title ? .semibold : .regular)
        NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: title ? ink : muted])
            .draw(at: NSPoint(x: 210, y: y))
    }
    line("Mac blocked Sesle?", 144, true)
    line("1. Click “Done” in the warning.", 112)
    line("2. Double-click Privacy & Security on the left.", 88)
    line("3. Under Security, click “Open Anyway”", 64)
    line("    for Sesle if you trust this download.", 44)
    let name = scale == 1 ? "background" : "background@2x"
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/\(name).png"))
}
