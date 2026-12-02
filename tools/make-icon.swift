// WhatsLock uygulama simgesini çizer: `swift tools/make-icon.swift <çıktı-klasörü>`
// Yeşil-turkuaz zemin üzerinde, içinde asma kilit olan bir konuşma balonu. Çıktı: AppIcon.icns + icon-1024.png
import AppKit

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources"

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func draw(size: CGFloat) -> NSBitmapImageRep {
    let px = Int(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    let s = size / 1024 // her şey 1024'lük ızgarada tasarlandı
    ctx.scaleBy(x: s, y: s)

    // 1) macOS simge ızgarası: 824×824 yuvarlatılmış kare, gölgeli
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 186, yRadius: 186)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: color(0x000000, 0.28).cgColor)
    color(0x0E8F78).setFill()
    tilePath.fill()
    ctx.restoreGState()

    // Zemin geçişi: üst-sol nane yeşili → alt-sağ koyu turkuaz
    ctx.saveGState()
    tilePath.addClip()
    NSGradient(colors: [color(0x3DE0A6), color(0x16B38F), color(0x0A6E66)],
               atLocations: [0, 0.55, 1], colorSpace: .sRGB)!.draw(in: tile, angle: -60)
    // Üstte yumuşak parlama
    NSGradient(colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)])!
        .draw(in: CGRect(x: 100, y: 560, width: 824, height: 364), angle: -90)
    // Arkada bulanık "mesaj satırları" — gizlilik fikri
    for (i, w) in [CGFloat(290), 220, 250].enumerated() {
        let y = 170 + CGFloat(i) * 46
        let r = CGRect(x: 830 - w, y: y, width: w, height: 22)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 14, color: color(0xFFFFFF, 0.35).cgColor)
        color(0xFFFFFF, 0.16).setFill()
        NSBezierPath(roundedRect: r, xRadius: 11, yRadius: 11).fill()
        ctx.restoreGState()
    }
    ctx.restoreGState()

    // 2) Konuşma balonu (beyaz, kuyruk sol altta)
    let bubble = NSBezierPath()
    let b = CGRect(x: 232, y: 330, width: 560, height: 440)
    bubble.appendRoundedRect(b, xRadius: 150, yRadius: 150)
    let tail = NSBezierPath()
    tail.move(to: CGPoint(x: 300, y: 400))
    tail.curve(to: CGPoint(x: 228, y: 262), controlPoint1: CGPoint(x: 300, y: 330), controlPoint2: CGPoint(x: 270, y: 285))
    tail.curve(to: CGPoint(x: 420, y: 345), controlPoint1: CGPoint(x: 300, y: 270), controlPoint2: CGPoint(x: 380, y: 300))
    tail.close()
    bubble.append(tail) // tek parça: ek yeri olmasın
    bubble.windingRule = .nonZero
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0x053F3A, 0.35).cgColor)
    color(0xFFFFFF).setFill()
    bubble.fill()
    ctx.restoreGState()
    // Balonda hafif alt gölgelendirme (kuyruk dahil)
    ctx.saveGState()
    bubble.addClip()
    NSGradient(colors: [color(0xFFFFFF, 0), color(0xDDF3EC, 0.9)])!
        .draw(in: CGRect(x: 220, y: 255, width: 580, height: 520), angle: -90)
    ctx.restoreGState()

    // 3) Asma kilit
    let cx: CGFloat = 512
    // Kilit halkası
    let shackle = NSBezierPath()
    shackle.lineWidth = 34
    shackle.lineCapStyle = .round
    shackle.move(to: CGPoint(x: cx - 78, y: 540))
    shackle.line(to: CGPoint(x: cx - 78, y: 590))
    shackle.appendArc(withCenter: CGPoint(x: cx, y: 590), radius: 78, startAngle: 180, endAngle: 0, clockwise: true)
    shackle.line(to: CGPoint(x: cx + 78, y: 540))
    color(0x0C7D6B).setStroke()
    shackle.stroke()
    // Kilit gövdesi
    let body = CGRect(x: cx - 128, y: 400, width: 256, height: 190)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: 44, yRadius: 44)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 12, color: color(0x053F3A, 0.30).cgColor)
    NSGradient(colors: [color(0x22C79A), color(0x0B7A68)])!.draw(in: bodyPath, angle: -90)
    ctx.restoreGState()
    // Anahtar deliği
    color(0xFFFFFF).setFill()
    NSBezierPath(ovalIn: CGRect(x: cx - 26, y: 492, width: 52, height: 52)).fill()
    NSBezierPath(roundedRect: CGRect(x: cx - 13, y: 440, width: 26, height: 72), xRadius: 13, yRadius: 13).fill()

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
