// アプリのアイコン（AppIcon）の画像を作る。絵を変えたいときは、ここを直して実行し直す。
//   swift scripts/make-icon.swift
// DisplayWorkspace/Assets.xcassets/AppIcon.appiconset/ に各サイズの PNG を書き出す。
import AppKit

let S: CGFloat = 1024
let cs = CGColorSpaceCreateDeviceRGB()
func col(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xff)/255, green: CGFloat((hex >> 8) & 0xff)/255, blue: CGFloat(hex & 0xff)/255, alpha: a)
}
func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
}
func fill(_ c: CGContext, _ p: CGPath, _ color: CGColor) { c.addPath(p); c.setFillColor(color); c.fillPath() }
func grad(_ c: CGContext, _ p: CGPath, _ a: CGColor, _ b: CGColor, from: CGPoint, to: CGPoint) {
    c.saveGState(); c.addPath(p); c.clip()
    let g = CGGradient(colorsSpace: cs, colors: [a, b] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    c.restoreGState()
}
func shadow(_ c: CGContext, _ p: CGPath, blur: CGFloat, dy: CGFloat, alpha: CGFloat) {
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -dy), blur: blur, color: col(0x000000, alpha))
    fill(c, p, col(0x000000, 1)); c.restoreGState()
}
let tile = rr(100, 100, 824, 824, 185)

func render(_ draw: (CGContext) -> Void) -> CGImage {
    let c = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: S); c.scaleBy(x: 1, y: -1)   // y は下向き
    shadow(c, tile, blur: 24, dy: 10, alpha: 0.30)
    draw(c)
    return c.makeImage()!
}
func monitor(_ c: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, frame: CGColor, bezel: CGFloat, r: CGFloat, screen: (CGPath) -> Void, stand: Bool = true) {
    fill(c, rr(x, y, w, h, r), frame)
    screen(rr(x + bezel, y + bezel, w - bezel*2, h - bezel*2, max(r - bezel, 4)))
    if stand {
        fill(c, rr(x + w/2 - w*0.06, y + h - 2, w*0.12, h*0.20, 0), frame)
        fill(c, rr(x + w/2 - w*0.20, y + h + h*0.18, w*0.40, h*0.075, h*0.0375), frame)
    }
}

// モニターと手前のノート（メニューバーの記号と同じ絵）
let a = render { c in
    grad(c, tile, col(0x2E3F73), col(0x0E1528), from: CGPoint(x: 0, y: 100), to: CGPoint(x: 0, y: 924))
    monitor(c, x: 215, y: 290, w: 500, h: 320, frame: col(0xFFFFFF), bezel: 22, r: 30) { p in
        grad(c, p, col(0x55A3FF), col(0x7A5CFF), from: CGPoint(x: 215, y: 290), to: CGPoint(x: 715, y: 610))
    }
    // ノート
    shadow(c, rr(560, 520, 250, 170, 20), blur: 30, dy: 8, alpha: 0.35)
    fill(c, rr(560, 520, 250, 170, 20), col(0xFFFFFF))
    grad(c, rr(576, 536, 218, 138, 8), col(0x35E0C8), col(0x2F8BFF), from: CGPoint(x: 576, y: 536), to: CGPoint(x: 794, y: 674))
    fill(c, rr(525, 690, 320, 26, 13), col(0xFFFFFF))
}

let dir = "DisplayWorkspace/Assets.xcassets/AppIcon.appiconset/"
for size in [16, 32, 64, 128, 256, 512, 1024] {
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(a, in: CGRect(x: 0, y: 0, width: size, height: size))
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir + "icon_\(size).png"))
}
