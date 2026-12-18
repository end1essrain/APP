import AppKit
import CoreGraphics
import Foundation

let output = CommandLine.arguments.dropFirst().first ?? "APP/Resources/Assets.xcassets/AppIcon.appiconset/1024.png"
let size = 1024
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("Unable to create icon context")
}
context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)

func path(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}
func gradient(_ colors: [CGColor], _ locations: [CGFloat], from start: CGPoint, to end: CGPoint, in rect: CGRect) {
    let g = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: locations)!
    context.saveGState()
    context.clip(to: rect)
    context.drawLinearGradient(g, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    context.restoreGState()
}
func stroke(_ points: [CGPoint], width: CGFloat, color: CGColor) {
    let p = CGMutablePath()
    guard let first = points.first else { return }
    p.move(to: first)
    for point in points.dropFirst() { p.addLine(to: point) }
    context.addPath(p)
    context.setStrokeColor(color)
    context.setLineWidth(width)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.strokePath()
}
let white = CGColor(red: 0.96, green: 0.99, blue: 1, alpha: 1)
let cyan = CGColor(red: 0.30, green: 0.94, blue: 1, alpha: 1)
let blue = CGColor(red: 0.10, green: 0.48, blue: 1, alpha: 1)

// Deep, luminous blue base with a soft cyan horizon.
gradient([
    CGColor(red: 0.018, green: 0.055, blue: 0.22, alpha: 1),
    CGColor(red: 0.025, green: 0.24, blue: 0.62, alpha: 1),
    CGColor(red: 0.02, green: 0.68, blue: 0.88, alpha: 1)
], [0, 0.55, 1], from: CGPoint(x: 100, y: 0), to: CGPoint(x: 900, y: 1024), in: CGRect(x: 0, y: 0, width: 1024, height: 1024))

// Atmospheric halo behind the glass interface.
context.saveGState()
let halo = CGGradient(colorsSpace: colorSpace, colors: [
    CGColor(red: 0.35, green: 0.94, blue: 1, alpha: 0.48),
    CGColor(red: 0.20, green: 0.60, blue: 1, alpha: 0.12),
    CGColor(red: 0.10, green: 0.40, blue: 1, alpha: 0)
] as CFArray, locations: [0, 0.48, 1])!
context.drawRadialGradient(halo, startCenter: CGPoint(x: 520, y: 540), startRadius: 30, endCenter: CGPoint(x: 520, y: 540), endRadius: 620, options: [])
context.restoreGState()

// Floating glass app window.
let outer = path(CGRect(x: 126, y: 150, width: 772, height: 724), radius: 150)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: 28), blur: 54, color: CGColor(red: 0, green: 0.025, blue: 0.12, alpha: 0.52))
context.addPath(outer)
context.setFillColor(CGColor(red: 0.82, green: 0.96, blue: 1, alpha: 0.17))
context.fillPath()
context.restoreGState()
context.saveGState()
context.addPath(outer)
context.clip()
gradient([
    CGColor(red: 0.96, green: 1, blue: 1, alpha: 0.42),
    CGColor(red: 0.48, green: 0.82, blue: 1, alpha: 0.13),
    CGColor(red: 0.05, green: 0.24, blue: 0.66, alpha: 0.25)
], [0, 0.38, 1], from: CGPoint(x: 300, y: 900), to: CGPoint(x: 720, y: 120), in: CGRect(x: 126, y: 150, width: 772, height: 724))
context.setStrokeColor(CGColor(red: 0.92, green: 0.99, blue: 1, alpha: 0.72))
context.setLineWidth(7)
context.addPath(outer)
context.strokePath()

// Glossy upper reflection.
gradient([
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.34),
    CGColor(red: 1, green: 1, blue: 1, alpha: 0.02)
], [0, 1], from: CGPoint(x: 500, y: 870), to: CGPoint(x: 500, y: 620), in: CGRect(x: 130, y: 650, width: 764, height: 220))
context.restoreGState()

// Inner translucent terminal pane.
let pane = path(CGRect(x: 202, y: 245, width: 620, height: 530), radius: 92)
context.saveGState()
context.addPath(pane)
context.clip()
gradient([
    CGColor(red: 0.015, green: 0.10, blue: 0.36, alpha: 0.68),
    CGColor(red: 0.02, green: 0.30, blue: 0.66, alpha: 0.48),
    CGColor(red: 0.08, green: 0.72, blue: 0.88, alpha: 0.26)
], [0, 0.58, 1], from: CGPoint(x: 300, y: 780), to: CGPoint(x: 760, y: 240), in: CGRect(x: 202, y: 245, width: 620, height: 530))
context.restoreGState()
context.addPath(pane)
context.setStrokeColor(CGColor(red: 0.84, green: 0.97, blue: 1, alpha: 0.42))
context.setLineWidth(5)
context.strokePath()

// Terminal header and three luminous status lights.
context.setFillColor(CGColor(red: 0.90, green: 0.98, blue: 1, alpha: 0.22))
context.fill(CGRect(x: 250, y: 680, width: 524, height: 3))
for (x, color) in [(270.0, cyan), (312.0, blue), (354.0, white)] {
    context.setFillColor(color.copy(alpha: 0.94)!)
    context.fillEllipse(in: CGRect(x: x, y: 713, width: 17, height: 17))
}

// Developer code glyph, with a soft luminous edge.
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: 0), blur: 28, color: CGColor(red: 0.34, green: 0.91, blue: 1, alpha: 0.72))
stroke([CGPoint(x: 435, y: 590), CGPoint(x: 330, y: 500), CGPoint(x: 435, y: 410)], width: 62, color: white)
stroke([CGPoint(x: 590, y: 590), CGPoint(x: 695, y: 500), CGPoint(x: 590, y: 410)], width: 62, color: white)
stroke([CGPoint(x: 548, y: 620), CGPoint(x: 477, y: 380)], width: 58, color: cyan)
context.restoreGState()

// Small glass cursor/spark accent to suggest an active development workspace.
let spark = CGMutablePath()
spark.move(to: CGPoint(x: 742, y: 350))
spark.addLine(to: CGPoint(x: 770, y: 414))
spark.addLine(to: CGPoint(x: 834, y: 442))
spark.addLine(to: CGPoint(x: 770, y: 470))
spark.addLine(to: CGPoint(x: 742, y: 534))
spark.addLine(to: CGPoint(x: 714, y: 470))
spark.addLine(to: CGPoint(x: 650, y: 442))
spark.addLine(to: CGPoint(x: 714, y: 414))
spark.closeSubpath()
context.addPath(spark)
context.setFillColor(CGColor(red: 0.78, green: 0.98, blue: 1, alpha: 0.94))
context.fillPath()

guard let image = context.makeImage() else { fatalError("Unable to render app icon") }
let bitmap = NSBitmapImageRep(cgImage: image)
guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Unable to encode app icon") }
let url = URL(fileURLWithPath: output)
try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
try png.write(to: url, options: .atomic)
print("Generated liquid-glass developer AppIcon at \(url.path)")
