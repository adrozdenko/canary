// Renders the Canary app icon master (1024×1024 PNG) with CoreGraphics.
// Usage: swift scripts/make-icon.swift   → writes docs/icon-1024.png
import AppKit

let size = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

func P(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y) }
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
    NSColor(calibratedRed: r, green: g, blue: b, alpha: 1)
}

// Squircle background (Apple icon grid: 824pt content area, ~185pt corners)
let bg = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                      xRadius: 185, yRadius: 185)
NSGradient(colors: [rgb(0.17, 0.20, 0.27), rgb(0.08, 0.10, 0.14)])!.draw(in: bg, angle: -90)

// Heartbeat line across the lower third — the "monitor" half of the story
let ecg = NSBezierPath()
ecg.lineWidth = 30
ecg.lineCapStyle = .round
ecg.lineJoinStyle = .round
ecg.move(to: P(170, 290))
ecg.line(to: P(360, 290))
ecg.line(to: P(415, 385))
ecg.line(to: P(480, 205))
ecg.line(to: P(535, 290))
ecg.line(to: P(854, 290))
rgb(0.20, 0.83, 0.60).setStroke()
ecg.stroke()

// The canary — tail, body, wing, head, beak, eye
let yellow = rgb(1.00, 0.82, 0.30)
let amber = rgb(0.96, 0.65, 0.14)

let tail = NSBezierPath()
tail.move(to: P(330, 560))
tail.line(to: P(185, 655))
tail.line(to: P(215, 520))
tail.close()
amber.setFill(); tail.fill()

let body = NSBezierPath(ovalIn: NSRect(x: 285, y: 400, width: 380, height: 330))
NSGradient(colors: [yellow, amber])!.draw(in: body, angle: -90)

let wing = NSBezierPath(ovalIn: NSRect(x: 350, y: 470, width: 220, height: 130))
let tilt = NSAffineTransform()
tilt.translateX(by: 460, yBy: 535)
tilt.rotate(byDegrees: -18)
tilt.translateX(by: -460, yBy: -535)
wing.transform(using: tilt as AffineTransform)
rgb(0.93, 0.60, 0.10).setFill(); wing.fill()

let head = NSBezierPath(ovalIn: NSRect(x: 520, y: 560, width: 230, height: 230))
NSGradient(colors: [yellow, rgb(0.99, 0.75, 0.22)])!.draw(in: head, angle: -90)

let beak = NSBezierPath()
beak.move(to: P(735, 690))
beak.line(to: P(815, 655))
beak.line(to: P(730, 625))
beak.close()
rgb(0.91, 0.49, 0.08).setFill(); beak.fill()

let eye = NSBezierPath(ovalIn: NSRect(x: 645, y: 665, width: 44, height: 44))
rgb(0.10, 0.10, 0.12).setFill(); eye.fill()
let glint = NSBezierPath(ovalIn: NSRect(x: 663, y: 686, width: 14, height: 14))
NSColor.white.setFill(); glint.fill()

NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: "docs/icon-1024.png"))
print("wrote docs/icon-1024.png")
