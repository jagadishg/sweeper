// Renders the Sweeper app icon and writes Resources/AppIcon.icns.
// Usage: swift scripts/make-icon.swift
import AppKit

func render(size: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = size / 1024

    // Squircle-ish tile with the standard macOS icon margin.
    let tile = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 30 * s, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(tilePath)
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        NSColor(red: 0.13, green: 0.16, blue: 0.32, alpha: 1).cgColor,
        NSColor(red: 0.05, green: 0.06, blue: 0.14, alpha: 1).cgColor,
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])

    // Sunburst rings.
    let center = CGPoint(x: 512 * s, y: 512 * s)
    let rings: [[(Double, NSColor)]] = [
        [(0.42, .systemPink), (0.27, .systemBlue), (0.16, .systemTeal), (0.15, .systemPurple)],
        [(0.25, .systemPink), (0.12, .systemPink), (0.18, .systemBlue), (0.06, .systemBlue), (0.12, .systemTeal), (0.10, .systemPurple)],
        [(0.18, .systemPink), (0.03, .clear), (0.08, .systemPink), (0.20, .systemBlue), (0.11, .systemTeal), (0.05, .systemPurple)],
    ]
    let hub: CGFloat = 100 * s, width: CGFloat = 76 * s
    for (depth, ring) in rings.enumerated() {
        var angle = Double.pi / 2
        let inner = hub + CGFloat(depth) * (width + 6 * s)
        let outer = inner + width
        for (fraction, color) in ring {
            let end = angle - fraction * 2 * .pi
            if color != .clear {
                let path = CGMutablePath()
                path.addArc(center: center, radius: outer, startAngle: angle, endAngle: end, clockwise: true)
                path.addArc(center: center, radius: inner, startAngle: end, endAngle: angle, clockwise: false)
                path.closeSubpath()
                ctx.addPath(path)
                ctx.setFillColor(color.blended(withFraction: CGFloat(depth) * 0.22, of: .white)!.cgColor)
                ctx.fillPath()
                ctx.addPath(path)
                ctx.setStrokeColor(NSColor(red: 0.09, green: 0.11, blue: 0.23, alpha: 1).cgColor)
                ctx.setLineWidth(7 * s)
                ctx.strokePath()
            }
            angle = end
        }
    }

    // Sparkle in the hub.
    func sparkle(at p: CGPoint, radius r: CGFloat) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: p.x, y: p.y + r))
        path.addQuadCurve(to: CGPoint(x: p.x + r, y: p.y), control: p)
        path.addQuadCurve(to: CGPoint(x: p.x, y: p.y - r), control: p)
        path.addQuadCurve(to: CGPoint(x: p.x - r, y: p.y), control: p)
        path.addQuadCurve(to: CGPoint(x: p.x, y: p.y + r), control: p)
        ctx.addPath(path)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillPath()
    }
    sparkle(at: center, radius: 66 * s)
    sparkle(at: CGPoint(x: center.x + 50 * s, y: center.y + 52 * s), radius: 22 * s)
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let data = render(size: CGFloat(base * scale)).representation(using: .png, properties: [:])!
        try data.write(to: iconset.appendingPathComponent(name))
    }
}
let resources = root.appendingPathComponent("Resources")
try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
try render(size: 1024).representation(using: .png, properties: [:])!.write(to: resources.appendingPathComponent("AppIcon.png"))
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", resources.appendingPathComponent("AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
print("Wrote Resources/AppIcon.icns")
