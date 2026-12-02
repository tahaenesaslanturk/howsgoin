// WhatsLock uygulama simgesini çizer: `swift tools/make-icon.swift <çıktı-klasörü>`
// Futuretea mavisi zemin, beyaz çerçeveli konuşma balonu ve içinde Futuretea'nin low-poly "F"si.
// Çıktı: AppIcon.icns + icon-1024.png
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources"

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

/// Futuretea "F" işareti — low-poly üçgenler (futuretea.ltd components/Logo.tsx ile aynı koordinatlar, SVG y aşağı)
let facets: [([CGPoint], CGFloat)] = [
    ("665,437 868,644 628,681", 0.92), ("665,437 905,400 868,644", 1.0), ("905,400 868,644 1110,607", 0.88),
    ("905,400 1148,362 1110,607", 0.95), ("1148,362 1110,607 1350,570", 1.0), ("1148,362 1387,325 1350,570", 0.9),
    ("628,681 868,644 831,888", 1.0), ("628,681 593,926 831,888", 0.92), ("593,926 831,888 794,1131", 0.86),
    ("593,926 555,1167 794,1131", 0.94), ("555,1167 794,1131 758,1368", 0.84), ("555,1167 520,1414 758,1368", 0.92),
    ("520,1414 758,1368 723,1615", 0.84), ("831,888 794,1131 1037,1094", 0.9), ("831,888 1073,851 1037,1094", 0.97),
    ("1083,786 1409,936 1055,976", 1.0), ("1055,976 1409,936 1025,1166", 0.9),
].map { pts, a in
    (pts.split(separator: " ").map { pair -> CGPoint in
        let v = pair.split(separator: ",").map { CGFloat(Double($0)!) }
        return CGPoint(x: v[0], y: v[1])
    }, a)
}

func draw(size: CGFloat) -> NSBitmapImageRep {
    let px = Int(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: size / 1024, y: size / 1024) // 1024'lük ızgarada tasarlandı (y yukarı)

    // 1) macOS simge ızgarası: 824×824 yuvarlatılmış kare, Futuretea mavisi
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 186, yRadius: 186)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: color(0x000000, 0.3).cgColor)
    color(0x2468A6).setFill()
    tilePath.fill()
    ctx.restoreGState()
    ctx.saveGState()
    tilePath.addClip()
    NSGradient(colors: [color(0x4BBCDB), color(0x11A9DE), color(0x2468A6), color(0x254F90)],
               atLocations: [0, 0.3, 0.72, 1], colorSpace: .sRGB)!.draw(in: tile, angle: -65)
    NSGradient(colors: [color(0xFFFFFF, 0.18), color(0xFFFFFF, 0)])!
        .draw(in: CGRect(x: 100, y: 600, width: 824, height: 324), angle: -90)
    ctx.restoreGState()

    // 2) Konuşma balonu: beyaz çerçeveli daire, kuyruk sol altta
    let c = CGPoint(x: 512, y: 528), r: CGFloat = 262
    func pt(_ deg: CGFloat) -> CGPoint {
        CGPoint(x: c.x + r * cos(deg * .pi / 180), y: c.y + r * sin(deg * .pi / 180))
    }
    let bubble = NSBezierPath()
    // Kuyruk: daire 218°–236° arasında açılır, uç 226° yönünde dairenin biraz dışında
    bubble.move(to: pt(236))
    bubble.appendArc(withCenter: c, radius: r, startAngle: 236, endAngle: 218 + 360, clockwise: false)
    let tipAngle: CGFloat = 226 * .pi / 180, tipDist = r * 1.3
    bubble.line(to: CGPoint(x: c.x + tipDist * cos(tipAngle), y: c.y + tipDist * sin(tipAngle)))
    bubble.close()
    bubble.lineWidth = 50
    bubble.lineJoinStyle = .miter
    bubble.miterLimit = 6
    bubble.lineCapStyle = .round
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 22, color: color(0x0B2D5C, 0.35).cgColor)
    color(0xFFFFFF).setStroke()
    bubble.stroke()
    ctx.restoreGState()

    // 3) Futuretea F'si (telefonun yerinde): beyaz, üçgen tonlarıyla low-poly dokusu korunur
    let minX: CGFloat = 520, maxX: CGFloat = 1409, minY: CGFloat = 325, maxY: CGFloat = 1615
    let h: CGFloat = 300
    let k = h / (maxY - minY)
    let w = (maxX - minX) * k
    let origin = CGPoint(x: c.x - w / 2 - 4, y: c.y - h / 2)
    func map(_ p: CGPoint) -> CGPoint { CGPoint(x: origin.x + (p.x - minX) * k, y: origin.y + (maxY - p.y) * k) }
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: color(0x0B2D5C, 0.25).cgColor)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    for (pts, a) in facets {
        let path = NSBezierPath()
        path.move(to: map(pts[0]))
        for p in pts.dropFirst() { path.line(to: map(p)) }
        path.close()
        path.lineWidth = 1.2
        path.lineJoinStyle = .round
        color(0xFFFFFF, a).setFill()
        color(0xFFFFFF, a).setStroke()
        path.fill()
        path.stroke()
    }
    ctx.endTransparencyLayer()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: outDir).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let rep = draw(size: CGFloat(base * scale))
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        try! rep.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
    }
}
try! draw(size: 1024).representation(using: .png, properties: [:])!
    .write(to: URL(fileURLWithPath: outDir).appendingPathComponent("icon-1024.png"))

let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", URL(fileURLWithPath: outDir).appendingPathComponent("AppIcon.icns").path]
try! p.run()
p.waitUntilExit()
try? fm.removeItem(at: iconset)
print(p.terminationStatus == 0 ? "✓ \(outDir)/AppIcon.icns" : "iconutil hata: \(p.terminationStatus)")
