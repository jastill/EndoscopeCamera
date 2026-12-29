// Draws the app icon. Run from the project folder: swift Tools/make-icon.swift
import AppKit

let side: CGFloat = 1024
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: rgb, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, a])!
}
func gradient(_ stops: [(Int, CGFloat, CGFloat)]) -> CGGradient {
    CGGradient(colorsSpace: rgb, colors: stops.map { color($0.0, $0.1) } as CFArray, locations: stops.map { $0.2 })!
}

func draw(_ c: CGContext) {
    let lens = CGPoint(x: 590, y: 580)
    // Background: a dark nook lit by the camera.
    c.setFillColor(color(0x071A26)); c.fill(CGRect(x: 0, y: 0, width: side, height: side))
    c.drawRadialGradient(gradient([(0x1FA7A0, 1, 0), (0x0F5A68, 1, 0.45), (0x071A26, 1, 1)]),
                         startCenter: lens, startRadius: 0, endCenter: lens, endRadius: 800, options: [.drawsAfterEndLocation])
    // Cable, curling in from the bottom left.
    let cable = CGMutablePath()
    cable.move(to: CGPoint(x: 150, y: -120))
    cable.addCurve(to: lens, control1: CGPoint(x: 90, y: 420), control2: CGPoint(x: 330, y: 250))
    c.setLineCap(.round)
    for (width, shade, dx) in [(190.0, 0x04111A, 0.0), (160, 0x2B3F4B, 0), (92, 0x486270, -14), (26, 0x86A3B0, -34)] as [(CGFloat, Int, CGFloat)] {
        c.saveGState(); c.translateBy(x: dx, y: -dx)
        c.addPath(cable); c.setLineWidth(width); c.setStrokeColor(color(shade)); c.strokePath()
        c.restoreGState()
    }
    func disc(_ r: CGFloat, _ g: CGGradient) {
        c.saveGState(); c.addEllipse(in: CGRect(x: lens.x - r, y: lens.y - r, width: 2 * r, height: 2 * r)); c.clip()
        c.drawLinearGradient(g, start: CGPoint(x: lens.x - r, y: lens.y + r), end: CGPoint(x: lens.x + r, y: lens.y - r), options: [])
        c.restoreGState()
    }
    // Camera head.
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -18), blur: 60, color: color(0x000000, 0.55))
    c.setFillColor(color(0x2B3F4B)); c.fillEllipse(in: CGRect(x: lens.x - 325, y: lens.y - 325, width: 650, height: 650)); c.restoreGState()
    disc(325, gradient([(0xDCE8EC, 1, 0), (0x7F97A2, 1, 0.5), (0x3A505C, 1, 1)]))
    disc(292, gradient([(0x14242E, 1, 0), (0x1E333F, 1, 1)]))
    // Eight lights, like the real camera.
    for i in 0..<8 {
        let a = CGFloat(i) * .pi / 4 + .pi / 8, p = CGPoint(x: lens.x + cos(a) * 228, y: lens.y + sin(a) * 228)
        c.drawRadialGradient(gradient([(0xFFE9A8, 0.75, 0), (0xFFD36B, 0, 1)]), startCenter: p, startRadius: 0, endCenter: p, endRadius: 82, options: [])
        c.setFillColor(color(0xFFF8E1)); c.fillEllipse(in: CGRect(x: p.x - 33, y: p.y - 33, width: 66, height: 66))
    }
    // Lens.
    disc(152, gradient([(0x5C7682, 1, 0), (0x0A151C, 1, 1)]))
    disc(130, gradient([(0x2FD3C6, 1, 0), (0x0C6E8A, 1, 0.5), (0x06202F, 1, 1)]))
    disc(66, gradient([(0x04121B, 1, 0), (0x0B3C50, 1, 1)]))
    c.setFillColor(color(0xFFFFFF, 0.9)); c.fillEllipse(in: CGRect(x: lens.x - 84, y: lens.y + 30, width: 54, height: 54))
}

/// iPhone icons are full squares. Mac icons are a rounded shape with a margin.
func png(_ pixels: Int, mac: Bool) -> Data {
    let info = mac ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: info.rawValue)!
    c.interpolationQuality = .high
    c.scaleBy(x: CGFloat(pixels) / side, y: CGFloat(pixels) / side)
    if mac {
        c.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)); c.clip()
        c.translateBy(x: 100, y: 100); c.scaleBy(x: 824 / side, y: 824 / side)
    }
    draw(c)
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

let folder = URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset")
var images: [[String: String]] = [["filename": "ios-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]
try png(1024, mac: false).write(to: folder.appendingPathComponent("ios-1024.png"))
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "mac-\(size)@\(scale)x.png"
        try png(size * scale, mac: true).write(to: folder.appendingPathComponent(name))
        images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(size)x\(size)"])
    }
}
let info: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted, .sortedKeys]).write(to: folder.appendingPathComponent("Contents.json"))
