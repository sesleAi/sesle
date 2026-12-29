import AppKit

// Draw at both Finder scales, keeping the two live icon positions clear.
for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600 * scale, pixelsHigh: 360 * scale,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    let ink = NSColor(white: 0.13, alpha: 1)
    let muted = NSColor(white: 0.35, alpha: 1)
    let cream = NSColor(srgbRed: 1, green: 0.955, blue: 0.89, alpha: 1)
    NSGradient(colors: [cream, .white, .white, cream])!.draw(in: NSMakeRect(0, 0, 600, 360), angle: 90)
    func label(_ string: String, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor) {
        let text = NSAttributedString(string: string, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
        text.draw(at: NSPoint(x: (600 - text.size().width)/2, y: y))
    }
    label("Tiny Dictate", 289, 28, .bold, ink)
    label("Drag Tiny Dictate into Applications", 261, 15, .regular, muted)
    for i in 0...12 {
        NSColor(srgbRed: 1, green: 0.35 + CGFloat(i)/30, blue: 0.1, alpha: 1).setFill()
        for j in (9...11).contains(i) ? [0, i-12, 12-i] : [0] {
            NSBezierPath(ovalIn: NSMakeRect(CGFloat(249 + 8*i), CGFloat(167 + 8*j), 6, 6)).fill()
        }
    }
    label("Caliper Dynamics", 24, 12, .semibold, muted)
    let name = scale == 1 ? "background" : "background@2x"
    try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/\(name).png"))
}
