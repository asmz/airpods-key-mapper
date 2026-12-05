import AppKit

/// Menu bar icon: a keyboard key seen from the front, with an audio waveform on its top face.
/// The key body is filled and the top face is cut out. As a template image, it adapts to light and dark menu bars.
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            c.setFillColor(NSColor.black.cgColor)
            c.setStrokeColor(NSColor.black.cgColor)

            // Fill the key body and cut out the top face (the thicker bottom part is the front side).
            let outer = CGRect(x: 0.5, y: 0.5, width: 17, height: 17)
            let face = CGRect(x: 2.5, y: 5.5, width: 13, height: 10.4)
            let key = CGMutablePath()
            key.addPath(CGPath(roundedRect: outer, cornerWidth: 3.8, cornerHeight: 3.8, transform: nil))
            key.addPath(facePath(face, topRadius: 1.2, bottomRadius: 2.2))
            c.addPath(key)
            c.fillPath(using: .evenOdd)

            // Audio waveform centered on the top face, tallest in the middle.
            let heights: [CGFloat] = [2.4, 4.8, 7.2, 4.8, 2.4]
            let spacing: CGFloat = 1.8
            c.setLineWidth(1.4)
            c.setLineCap(.round)
            for (i, h) in heights.enumerated() {
                let x = face.midX + (CGFloat(i) - 2) * spacing
                c.move(to: CGPoint(x: x, y: face.midY - h / 2))
                c.addLine(to: CGPoint(x: x, y: face.midY + h / 2))
            }
            c.strokePath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "AirPods Key Mapper"
        return image
    }()

    /// A rectangle with different corner radii at the top and bottom.
    private static func facePath(_ r: CGRect, topRadius: CGFloat, bottomRadius: CGFloat) -> CGPath {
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
}
