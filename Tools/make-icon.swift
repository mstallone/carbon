// Renders the app icon into an .iconset directory: a white plate, thin graphite viewfinder corners,
// and a sheet with its copy in orange.
// The plate and line weight are shared with the other menu-bar apps, so the icons read as one family.
// Usage: make-icon <output.iconset>
import AppKit

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon <output.iconset>\n".utf8))
    exit(1)
}
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
let ink = rgb(0x26282C)

/// A square with continuous corners, close to the shape macOS gives app icons.
func squircle(_ r: NSRect) -> NSBezierPath {
    let path = NSBezierPath(), n: CGFloat = 5, steps = 240
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi, c = cos(t), s = sin(t)
        let point = NSPoint(x: r.midX + r.width / 2 * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n),
                            y: r.midY + r.height / 2 * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n))
        i == 0 ? path.move(to: point) : path.line(to: point)
    }
    path.close()
    return path
}

/// The plate: white falling to light grey, on Apple's icon grid (80% of the canvas) with a soft shadow.
/// Returns the plate's square, which the glyph is laid out in.
func drawPlate(_ px: CGFloat) -> NSRect {
    let square = NSRect(x: px * 0.10, y: px * 0.10, width: px * 0.80, height: px * 0.80), plate = squircle(square)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowOffset = NSSize(width: 0, height: -px * 0.012)
    shadow.shadowBlurRadius = px * 0.03
    shadow.set()
    rgb(0xE4E6EA).setFill()
    plate.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: .white, ending: rgb(0xE4E6EA))!.draw(in: plate, angle: -90)
    let rim = squircle(square.insetBy(dx: px * 0.004, dy: px * 0.004))
    rim.lineWidth = px * 0.008
    NSColor.white.withAlphaComponent(0.9).setStroke()
    rim.stroke()
    return square
}

/// Glyph strokes are thin at full size and thicken at the smallest sizes so they survive.
func strokeWidth(_ square: NSRect, _ px: CGFloat) -> CGFloat { square.width * (px < 64 ? 0.055 : 0.034) }

func stroke(_ path: NSBezierPath, _ color: NSColor, _ width: CGFloat) {
    path.lineWidth = width
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    color.setStroke()
    path.stroke()
}

let accent = rgb(0xD9772F)

/// Viewfinder corners around a sheet and its copy.
func drawGlyph(in square: NSRect, px: CGFloat) {
    let w = square.width, lw = strokeWidth(square, px)
    let frame = square.insetBy(dx: w * 0.25, dy: w * 0.25), reach = w * 0.105
    let corners = NSBezierPath()
    for (x, dx) in [(frame.minX, 1.0), (frame.maxX, -1.0)] {
        for (y, dy) in [(frame.minY, 1.0), (frame.maxY, -1.0)] {
            corners.move(to: NSPoint(x: x + dx * reach, y: y))
            corners.appendArc(from: NSPoint(x: x, y: y), to: NSPoint(x: x, y: y + dy * reach), radius: w * 0.045)
            corners.line(to: NSPoint(x: x, y: y + dy * reach))
        }
    }
    stroke(corners, ink, lw)
    let side = w * 0.205, offset = w * 0.055, radius = w * 0.04
    let copy = NSRect(x: square.midX - side / 2 + offset / 2, y: square.midY - side / 2 + offset / 2, width: side, height: side)
    accent.withAlphaComponent(0.38).setFill()
    NSBezierPath(roundedRect: copy, xRadius: radius, yRadius: radius).fill()
    accent.setFill()
    NSBezierPath(roundedRect: copy.offsetBy(dx: -offset, dy: -offset), xRadius: radius, yRadius: radius).fill()
}

func render(_ px: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: px, height: px))
    image.lockFocus()
    NSGraphicsContext.current?.imageInterpolation = .high
    drawGlyph(in: drawPlate(px), px: px)
    image.unlockFocus()
    return image
}

/// The image at exactly `px` pixels, whatever the screen's scale.
func png(_ image: NSImage, _ px: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(px), pixelsHigh: Int(px), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = CGFloat(size * scale)
        let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
        try! png(render(px), px).write(to: out.appendingPathComponent(name))
    }
}
