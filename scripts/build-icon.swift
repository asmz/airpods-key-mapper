// Generates the glyph layer of the app icon (Resources/AppIcon.icon/Assets/keycap.png):
// the menu bar icon's keycap design in white on a transparent 1024 x 1024 canvas.
//
//   swift scripts/build-icon.swift [output.png]
//
// The background gradient, glass and shadow are defined in Resources/AppIcon.icon/icon.json
// (Icon Composer format), and scripts/build-app.sh compiles the icon with actool.
import AppKit

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon.icon/Assets/keycap.png"

/// Size of one unit of the 18 x 18 menu bar design, in canvas pixels. The canvas is the whole icon shape.
let unit: CGFloat = 36

/// Same shape as MenuBarIcon.facePath: a rectangle with different top and bottom corner radii.
func facePath(_ r: CGRect, topRadius: CGFloat, bottomRadius: CGFloat) -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: r.minX, y: r.maxY - topRadius))
    p.addLine(to: CGPoint(x: r.minX, y: r.minY + bottomRadius))
    p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.minX + bottomRadius, y: r.minY), radius: bottomRadius)
    p.addLine(to: CGPoint(x: r.maxX - bottomRadius, y: r.minY))
    p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + bottomRadius), radius: bottomRadius)
    p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - topRadius))
    p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.maxX - topRadius, y: r.maxY), radius: topRadius)
    p.addLine(to: CGPoint(x: r.minX + topRadius, y: r.maxY))
    p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY - topRadius), radius: topRadius)
    p.closeSubpath()
    return p
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let context = NSGraphicsContext(bitmapImageRep: rep)!
let c = context.cgContext
c.translateBy(x: 512 - 9 * unit, y: 512 - 9 * unit)
c.scaleBy(x: unit, y: unit)
c.setFillColor(.white)
c.setStrokeColor(.white)

// Key body with the top face cut out (the thicker bottom part is the front side).
let face = CGRect(x: 2.5, y: 5.5, width: 13, height: 10.4)
let key = CGMutablePath()
key.addPath(CGPath(roundedRect: CGRect(x: 0.5, y: 0.5, width: 17, height: 17), cornerWidth: 3.8, cornerHeight: 3.8, transform: nil))
key.addPath(facePath(face, topRadius: 1.2, bottomRadius: 2.2))
c.addPath(key)
c.fillPath(using: .evenOdd)

// Audio waveform centered on the top face, tallest in the middle.
let heights: [CGFloat] = [2.4, 4.8, 7.2, 4.8, 2.4]
c.setLineWidth(1.4)
c.setLineCap(.round)
for (i, h) in heights.enumerated() {
    let x = face.midX + (CGFloat(i) - 2) * 1.8
    c.move(to: CGPoint(x: x, y: face.midY - h / 2))
    c.addLine(to: CGPoint(x: x, y: face.midY + h / 2))
}
c.strokePath()
context.flushGraphics()

try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
