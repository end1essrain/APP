import AppKit
import CoreGraphics
import Foundation

let output = CommandLine.arguments.dropFirst().first ?? "APP/Resources/Assets.xcassets/AppIcon.appiconset/1024.png"
let n = 1024
let space = CGColorSpaceCreateDeviceRGB()
guard let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("No bitmap context") }
c.setAllowsAntialiasing(true)
c.setShouldAntialias(true)

let colors = [
    CGColor(red: 0.015, green: 0.16, blue: 0.78, alpha: 1),
    CGColor(red: 0.00, green: 0.48, blue: 0.98, alpha: 1),
    CGColor(red: 0.08, green: 0.86, blue: 0.98, alpha: 1)
] as CFArray
let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.52, 1])!
c.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1024, y: 1024), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

// Translucent glass ribbons.
c.saveGState()
c.setLineCap(.round)
c.setLineWidth(100)
c.setStrokeColor(CGColor(red: 0.78, green: 0.98, blue: 1, alpha: 0.22))
let wave = CGMutablePath()
wave.move(to: CGPoint(x: -100, y: 830))
wave.addCurve(to: CGPoint(x: 1120, y: 970), control1: CGPoint(x: 250, y: 1110), control2: CGPoint(x: 780, y: 1080))
c.addPath(wave); c.strokePath()
c.setLineWidth(76)
c.setStrokeColor(CGColor(red: 0.74, green: 0.95, blue: 1, alpha: 0.18))
let wave2 = CGMutablePath()
wave2.move(to: CGPoint(x: -100, y: 100))
wave2.addCurve(to: CGPoint(x: 1120, y: 250), control1: CGPoint(x: 280, y: -40), control2: CGPoint(x: 760, y: 20))
c.addPath(wave2); c.strokePath()
c.restoreGState()

// Subtle translucent center panel.
c.setFillColor(CGColor(red: 0.00, green: 0.12, blue: 0.58, alpha: 0.20))
c.fillEllipse(in: CGRect(x: 90, y: 170, width: 850, height: 690))

// Full developer-code glyph.
c.saveGState()
c.setStrokeColor(CGColor(red: 0.94, green: 0.99, blue: 1, alpha: 0.98))
c.setLineWidth(78)
c.setLineCap(.round)
c.setLineJoin(.round)
let left = CGMutablePath()
left.move(to: CGPoint(x: 390, y: 690)); left.addLine(to: CGPoint(x: 225, y: 550)); left.addLine(to: CGPoint(x: 390, y: 410))
c.addPath(left); c.strokePath()
let right = CGMutablePath()
right.move(to: CGPoint(x: 630, y: 690)); right.addLine(to: CGPoint(x: 795, y: 550)); right.addLine(to: CGPoint(x: 630, y: 410))
c.addPath(right); c.strokePath()
c.setLineWidth(72)
let slash = CGMutablePath()
slash.move(to: CGPoint(x: 555, y: 735)); slash.addLine(to: CGPoint(x: 470, y: 365))
c.addPath(slash); c.strokePath()
c.restoreGState()

// Fountain pen nib and signature line.
let nib = CGMutablePath()
nib.move(to: CGPoint(x: 700, y: 365)); nib.addLine(to: CGPoint(x: 890, y: 560)); nib.addLine(to: CGPoint(x: 760, y: 730)); nib.addLine(to: CGPoint(x: 650, y: 560)); nib.closeSubpath()
c.addPath(nib)
c.setFillColor(CGColor(red: 0.94, green: 0.99, blue: 1, alpha: 0.98)); c.fillPath()
c.setFillColor(CGColor(red: 0.02, green: 0.30, blue: 0.85, alpha: 1))
c.fillEllipse(in: CGRect(x: 740, y: 555, width: 38, height: 38))

c.saveGState()
c.setStrokeColor(CGColor(red: 0.98, green: 1, blue: 1, alpha: 0.98))
c.setLineWidth(34); c.setLineCap(.round); c.setLineJoin(.round)
let signature = CGMutablePath()
signature.move(to: CGPoint(x: 150, y: 260))
signature.addCurve(to: CGPoint(x: 320, y: 300), control1: CGPoint(x: 210, y: 430), control2: CGPoint(x: 360, y: 390))
signature.addCurve(to: CGPoint(x: 410, y: 250), control1: CGPoint(x: 275, y: 200), control2: CGPoint(x: 360, y: 205))
signature.addCurve(to: CGPoint(x: 560, y: 275), control1: CGPoint(x: 455, y: 325), control2: CGPoint(x: 500, y: 230))
signature.addCurve(to: CGPoint(x: 870, y: 305), control1: CGPoint(x: 660, y: 350), control2: CGPoint(x: 770, y: 240))
c.addPath(signature); c.strokePath()
c.restoreGState()

guard let image = c.makeImage() else { fatalError("Could not render icon") }
let bitmap = NSBitmapImageRep(cgImage: image)
guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Could not encode PNG") }
let url = URL(fileURLWithPath: output)
try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
try png.write(to: url, options: .atomic)
print("Generated 1024x1024 AppIcon at \(url.path)")
