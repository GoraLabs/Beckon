// Draws the Beckon app icon and writes every size the asset catalog needs.
//
//   swift scripts/make-icon.swift
//
// The icon is drawn with plain paths, not SF Symbols: Apple's licence does not
// allow symbols in app icons. Run it again only when the design changes, then
// commit the PNGs it writes.
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first
    ?? "Sources/Beckon/Assets.xcassets/AppIcon.appiconset")

func drawIcon(in ctx: CGContext) {
    // macOS icon grid: an 824 pt rounded square centred on a 1024 pt canvas.
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Soft drop shadow under the body.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28,
                  color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(shape)
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Body: a vertical blue to indigo gradient.
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let colours = [
        CGColor(srgbRed: 0.25, green: 0.62, blue: 1.00, alpha: 1),
        CGColor(srgbRed: 0.27, green: 0.30, blue: 0.86, alpha: 1),
    ] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: colours, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924),
                           end: CGPoint(x: 512, y: 100), options: [])
    ctx.restoreGState()

    let white = CGColor(gray: 1, alpha: 1)

    // Headband: an arc over the top.
    ctx.saveGState()
    ctx.setStrokeColor(white)
    ctx.setLineWidth(58)
    ctx.setLineCap(.round)
    ctx.addArc(center: CGPoint(x: 512, y: 470), radius: 236,
               startAngle: .pi * 0.98, endAngle: .pi * 0.02, clockwise: true)
    ctx.strokePath()
    ctx.restoreGState()

    // Ear cups.
    ctx.setFillColor(white)
    for x in [236.0, 680.0] {
        let cup = CGRect(x: x, y: 272, width: 108, height: 236)
        ctx.addPath(CGPath(roundedRect: cup, cornerWidth: 54, cornerHeight: 54, transform: nil))
        ctx.fillPath()
    }

    // The call-back: an arrow curving down into the space between the cups.
    ctx.saveGState()
    ctx.setStrokeColor(white)
    ctx.setLineWidth(34)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let arrow = CGMutablePath()
    arrow.move(to: CGPoint(x: 588, y: 540))
    arrow.addQuadCurve(to: CGPoint(x: 512, y: 352), control: CGPoint(x: 512, y: 520))
    ctx.addPath(arrow)
    ctx.strokePath()
    let head = CGMutablePath()
    head.move(to: CGPoint(x: 452, y: 410))
    head.addLine(to: CGPoint(x: 512, y: 344))
    head.addLine(to: CGPoint(x: 572, y: 410))
    ctx.addPath(head)
    ctx.strokePath()
    ctx.restoreGState()
}

func png(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    drawIcon(in: ctx)
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try png(size: points * scale).write(to: output.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: output.appendingPathComponent("Contents.json"))
print("Wrote \(images.count) icons to \(output.path)")
