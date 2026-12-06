#!/usr/bin/env zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ROOT_DIR/Resources"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

swift - "$TMP_DIR/purezip_1024.png" << 'EOF'
import AppKit
import CoreGraphics
import Foundation

let outPath = CommandLine.arguments[1]
let size = 1024

guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      ) else {
    fatalError("Failed to create CGContext")
}

// Flip coordinate system so y=0 is top (matching SVG/SwiftUI design coords)
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)

func makeGradient(_ colors: [(CGFloat, CGFloat, CGFloat, CGFloat)]) -> CGGradient {
    let cgColors = colors.map { CGColor(colorSpace: colorSpace, components: [$0.0, $0.1, $0.2, $0.3])! } as CFArray
    return CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: nil)!
}

// 1. macOS Squircle Base (C-3: Apple Minimalist Blue)
let baseRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let basePath = CGPath(roundedRect: baseRect, cornerWidth: 188, cornerHeight: 188, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 36, color: CGColor(gray: 0, alpha: 0.24))
ctx.addPath(basePath)
ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [0.000, 0.361, 0.902, 1.0])!)
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(basePath)
ctx.clip()
let bgGrad = makeGradient([
    (0.133, 0.545, 1.000, 1.0), // #228BFF
    (0.000, 0.361, 0.902, 1.0)  // #005CE6
])
ctx.drawLinearGradient(bgGrad, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 347, y: 924), options: [])
ctx.restoreGState()

// Subtle specular inner border
ctx.saveGState()
let insetRect = baseRect.insetBy(dx: 2, dy: 2)
let insetPath = CGPath(roundedRect: insetRect, cornerWidth: 186, cornerHeight: 186, transform: nil)
ctx.addPath(insetPath)
ctx.setStrokeColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0.22])!)
ctx.setLineWidth(4)
ctx.strokePath()
ctx.restoreGState()

// 2. Crisp inner rounded square with clean Z cutout (even-odd)
let badgePath = CGMutablePath()
badgePath.addRoundedRect(in: CGRect(x: 256, y: 256, width: 512, height: 512), cornerWidth: 70, cornerHeight: 70)

badgePath.move(to: CGPoint(x: 378, y: 364))
badgePath.addCurve(to: CGPoint(x: 336, y: 406), control1: CGPoint(x: 354, y: 364), control2: CGPoint(x: 336, y: 382))
badgePath.addCurve(to: CGPoint(x: 378, y: 448), control1: CGPoint(x: 336, y: 430), control2: CGPoint(x: 354, y: 448))
badgePath.addLine(to: CGPoint(x: 544, y: 448))
badgePath.addLine(to: CGPoint(x: 348, y: 614))
badgePath.addCurve(to: CGPoint(x: 346, y: 668), control1: CGPoint(x: 332, y: 628), control2: CGPoint(x: 332, y: 652))
badgePath.addCurve(to: CGPoint(x: 380, y: 682), control1: CGPoint(x: 355, y: 678), control2: CGPoint(x: 367, y: 682))
badgePath.addLine(to: CGPoint(x: 646, y: 682))
badgePath.addCurve(to: CGPoint(x: 688, y: 640), control1: CGPoint(x: 670, y: 682), control2: CGPoint(x: 688, y: 664))
badgePath.addCurve(to: CGPoint(x: 646, y: 598), control1: CGPoint(x: 688, y: 616), control2: CGPoint(x: 670, y: 598))
badgePath.addLine(to: CGPoint(x: 480, y: 598))
badgePath.addLine(to: CGPoint(x: 676, y: 432))
badgePath.addCurve(to: CGPoint(x: 678, y: 378), control1: CGPoint(x: 692, y: 418), control2: CGPoint(x: 692, y: 394))
badgePath.addCurve(to: CGPoint(x: 644, y: 364), control1: CGPoint(x: 669, y: 368), control2: CGPoint(x: 657, y: 364))
badgePath.closeSubpath()

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: CGColor(colorSpace: colorSpace, components: [0.0, 0.14, 0.45, 0.28])!)
ctx.addPath(badgePath)
ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 1])!)
ctx.fillPath(using: .evenOdd)
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(badgePath)
ctx.clip(using: .evenOdd)
let badgeGrad = makeGradient([
    (1.000, 1.000, 1.000, 1.0), // #FFFFFF
    (0.902, 0.933, 0.980, 1.0)  // #E6EEFA
])
ctx.drawLinearGradient(badgeGrad, start: CGPoint(x: 512, y: 256), end: CGPoint(x: 512, y: 768), options: [])
ctx.restoreGState()

guard let cgImage = ctx.makeImage() else {
    fatalError("Failed to create CGImage")
}
let rep = NSBitmapImageRep(cgImage: cgImage)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}
try pngData.write(to: URL(fileURLWithPath: outPath))
EOF

mkdir -p "$TMP_DIR/AppIcon.iconset"
sips -z 16 16     "$TMP_DIR/purezip_1024.png" --out "$TMP_DIR/AppIcon.iconset/icon_16x16.png" >/dev/null
sips -z 32 32     "$TMP_DIR/purezip_1024.png" --out "$TMP_DIR/AppIcon.iconset/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$TMP_DIR/purezip_1024.png" --out "$TMP_DIR/AppIcon.iconset/icon_32x32.png" >/dev/null
sips -z 64 64     "$TMP_DIR/purezip_1024.png" --out "$TMP_DIR/AppIcon.iconset/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$TMP_DIR/purezip_1024.png" --out "$TMP_DIR/AppIcon.iconset/icon_128x128.png" >/dev/null
sips -z 256 256   "$TMP_DIR/purezip_1024.png" --out "$TMP_DIR/AppIcon.iconset/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$TMP_DIR/purezip_1024.png" --out "$TMP_DIR/AppIcon.iconset/icon_256x256.png" >/dev/null
sips -z 512 512   "$TMP_DIR/purezip_1024.png" --out "$TMP_DIR/AppIcon.iconset/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$TMP_DIR/purezip_1024.png" --out "$TMP_DIR/AppIcon.iconset/icon_512x512.png" >/dev/null
cp "$TMP_DIR/purezip_1024.png" "$TMP_DIR/AppIcon.iconset/icon_512x512@2x.png"

iconutil -c icns "$TMP_DIR/AppIcon.iconset" -o "$ROOT_DIR/Resources/AppIcon.icns"
echo "Generated $ROOT_DIR/Resources/AppIcon.icns"
