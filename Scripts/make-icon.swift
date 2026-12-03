// Renders the Ventoy Updater app icon as a macOS iconset directory.
//
// Usage: swift Scripts/make-icon.swift <ventoy-logo-512.png> <iconset-dir>
// Design: Ventoy's own logo (fetched at build time by make-bundle.sh, pinned + hashed)
// on a light rounded-square plate, with a green download badge — arrow over a tray — at the bottom right. Generated at
// build time; no binary assets live in the repo.

import AppKit
import CoreGraphics

let args = CommandLine.arguments
guard args.count == 3, let logo = NSImage(contentsOfFile: args[1])?
        .cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <logo.png> <iconset-dir>\n".utf8))
    exit(1)
}
let outDir = args[2]
let base: CGFloat = 1024

func draw(_ s: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(s) / base, y: CGFloat(s) / base)
    func color(_ c: [CGFloat]) -> CGColor { CGColor(colorSpace: space, components: c)! }

    // Our own rounded-square plate on Apple's icon grid: macOS 26+ shrinks any icon that
    // isn't this shape onto a grey tile ("icon jail"), which washed the round logo out.
    let plate = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                       cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 36, color: color([0, 0, 0, 0.28]))
    ctx.setFillColor(color([1, 1, 1, 1]))
    ctx.addPath(plate)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(plate)
    ctx.clip()
    let wash = CGGradient(colorsSpace: space, colors: [color([0.97, 0.98, 1.00, 1]), color([0.84, 0.89, 0.95, 1])] as CFArray,
                          locations: [0, 1])!
    ctx.drawLinearGradient(wash, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])

    // The Ventoy logo (its PNG already carries padding and a floor shadow).
    ctx.draw(logo, in: CGRect(x: 118, y: 136, width: 788, height: 788))
    ctx.restoreGState()

    // Download badge, bottom right of the plate (CG origin is bottom-left).
    let center = CGPoint(x: 724, y: 284)
    let ring: CGFloat = 150, disc: CGFloat = 128
    let k = disc / 170   // arrow geometry below is drawn for a 170 disc
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: color([0, 0, 0, 0.35]))
    ctx.setFillColor(color([1, 1, 1, 1]))
    ctx.fillEllipse(in: CGRect(x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2))
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: center.x - disc, y: center.y - disc, width: disc * 2, height: disc * 2))
    ctx.clip()
    let green = CGGradient(colorsSpace: space, colors: [color([0.36, 0.84, 0.42, 1]), color([0.13, 0.62, 0.25, 1])] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(green, start: CGPoint(x: 0, y: center.y + disc), end: CGPoint(x: 0, y: center.y - disc), options: [])
    ctx.restoreGState()

    // Arrow (shaft + head) above a tray bar, in white.
    ctx.setFillColor(color([1, 1, 1, 1]))
    ctx.addPath(CGPath(roundedRect: CGRect(x: center.x - 26 * k, y: center.y - 10 * k, width: 52 * k, height: 120 * k),
                       cornerWidth: 14 * k, cornerHeight: 14 * k, transform: nil))
    ctx.fillPath()
    ctx.move(to: CGPoint(x: center.x - 88 * k, y: center.y + 8 * k))
    ctx.addLine(to: CGPoint(x: center.x + 88 * k, y: center.y + 8 * k))
    ctx.addLine(to: CGPoint(x: center.x, y: center.y - 82 * k))
    ctx.closePath()
    ctx.fillPath()
    ctx.addPath(CGPath(roundedRect: CGRect(x: center.x - 96 * k, y: center.y - 122 * k, width: 192 * k, height: 30 * k),
                       cornerWidth: 15 * k, cornerHeight: 15 * k, transform: nil))
    ctx.fillPath()

    return ctx.makeImage()!
}

try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
for (name, s) in [("icon_512x512@2x.png", 1024), ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32), ("icon_32x32.png", 32),
                  ("icon_32x32@2x.png", 64), ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
                  ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512), ("icon_512x512.png", 512)] {
    let rep = NSBitmapImageRep(cgImage: draw(s))
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(outDir)/\(name)"))
}
print("iconset written: \(outDir)")
