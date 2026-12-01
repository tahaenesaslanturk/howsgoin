import AppKit

/// Kilit açıkken WhatsApp penceresindeki seçili bölgeleri (sohbet listesi, başlık, mesajlar,
/// yazma alanı) bulanık tutan, tıklamaları alttaki WhatsApp'a geçiren katman.
/// Fare imlecinin bulunduğu bölgede imleç çevresi net görünür; ⌃ Control basılıyken tamamı açılır.
@MainActor
final class PrivacyPanel: NSPanel {
    private let root = NSView()
    private let guides = GuideView()
    private var pool: [NSVisualEffectView] = []
    private var lastKey = ""
    private var appliedDim: Double = -1

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false
        ignoresMouseEvents = true
        level = .normal
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        appearance = NSAppearance(named: .darkAqua)

        root.wantsLayer = true
        root.layer?.cornerRadius = 12
        root.layer?.masksToBounds = true
        guides.autoresizingMask = [.width, .height]
        root.addSubview(guides)
        contentView = root
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// - Parameters:
    ///   - mouse: ekran koordinatlarında fare konumu
    ///   - revealAll: ⌃ Control basılı → her şeyi göster
    ///   - showGuides: ayarlar açıkken bölge sınırlarını çiz
    func update(mouse: NSPoint, revealAll: Bool, showGuides: Bool) {
        let size = frame.size
        let bounds = NSRect(origin: .zero, size: size)
        let local = NSPoint(x: mouse.x - frame.minX, y: mouse.y - frame.minY)

        var hole: NSRect? = nil
        if Prefs.revealOnHover, bounds.contains(local),
           let region = Region.allCases.first(where: { $0.rect(in: size).contains(local) }) {
            let s = Prefs.revealSize
            let r = NSRect(x: local.x - s.width / 2, y: local.y - s.height / 2, width: s.width, height: s.height)
            hole = r.intersection(region.rect(in: size)).integral
        }

        let blurred = revealAll ? [] : PrivacyPanel.blurredRects(size: size, hole: hole)
        let dim = Prefs.dimAmount
        let key = "\(blurred)|\(dim)|\(showGuides)|\(Region.allCases.map { $0.enabled })"
        guard key != lastKey else { return }
        lastKey = key

        if dim != appliedDim {
            appliedDim = dim
            for v in pool { v.subviews.first?.layer?.backgroundColor = NSColor.black.withAlphaComponent(dim).cgColor }
        }
        while pool.count < blurred.count { pool.append(makeBlurView()) }
        for (i, v) in pool.enumerated() {
            if i < blurred.count {
                v.frame = blurred[i]
                v.isHidden = false
            } else {
                v.isHidden = true
            }
        }
        guides.isHidden = !showGuides
        if showGuides { guides.needsDisplay = true }
    }

    private func makeBlurView() -> NSVisualEffectView {
        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        let dim = NSView()
        dim.wantsLayer = true
        dim.autoresizingMask = [.width, .height]
        dim.layer?.backgroundColor = NSColor.black.withAlphaComponent(Prefs.dimAmount).cgColor
        blur.addSubview(dim)
        root.addSubview(blur, positioned: .below, relativeTo: guides)
        return blur
    }

    /// Seçili bölgeleri birleştirir (bitişik olanlar tek parça), sonra fare deliğini çıkarır.
    static func blurredRects(size: NSSize, hole: NSRect?) -> [NSRect] {
        var rects: [NSRect] = []
        // Sağ sütun: alttan üste yazma alanı, mesajlar, başlık — bitişik seçililer birleşir.
        var current: NSRect? = nil
        for region in [Region.composer, .messages, .header] {
            let r = region.rect(in: size)
            if region.enabled, r.height > 0, r.width > 0 {
                current = current.map { $0.union(r) } ?? r
            } else if let c = current {
                rects.append(c)
                current = nil
            }
        }
        if let c = current { rects.append(c) }

        let list = Region.chatList.rect(in: size)
        if Region.chatList.enabled, list.width > 0 {
            if rects.count == 1, rects[0].minY <= 0, rects[0].maxY >= size.height {
                rects = [list.union(rects[0])] // tüm pencere
            } else {
                rects.append(list)
            }
        }
        guard let hole, !hole.isEmpty else { return rects }
        return rects.flatMap { subtract(hole, from: $0) }
    }

    private static func subtract(_ h: NSRect, from r: NSRect) -> [NSRect] {
        let i = r.intersection(h)
        guard !i.isNull, !i.isEmpty else { return [r] }
        return [
            NSRect(x: r.minX, y: r.minY, width: r.width, height: i.minY - r.minY),
            NSRect(x: r.minX, y: i.maxY, width: r.width, height: r.maxY - i.maxY),
            NSRect(x: r.minX, y: i.minY, width: i.minX - r.minX, height: i.height),
            NSRect(x: i.maxX, y: i.minY, width: r.maxX - i.maxX, height: i.height),
        ].filter { $0.width > 0 && $0.height > 0 }
    }
}

/// Ayarlar açıkken bölge sınırlarını ve adlarını WhatsApp penceresi üstüne çizer.
private final class GuideView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let accent = NSColor(red: 0.15, green: 0.85, blue: 0.45, alpha: 1)
        for region in Region.allCases {
            let r = region.rect(in: bounds.size).insetBy(dx: 2, dy: 2)
            guard r.width > 4, r.height > 4 else { continue }
            let path = NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6)
            path.lineWidth = 2
            path.setLineDash([6, 4], count: 2, phase: 0)
            accent.withAlphaComponent(region.enabled ? 1 : 0.45).setStroke()
            path.stroke()

            let text = "\(region.title) · \(region.enabled ? "bulanık" : "açık")" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.white,
            ]
            let ts = text.size(withAttributes: attrs)
            let pill = NSRect(x: r.midX - ts.width / 2 - 8, y: r.midY - ts.height / 2 - 3,
                              width: ts.width + 16, height: ts.height + 6)
            guard pill.width < r.width, pill.height < r.height else { continue }
            accent.withAlphaComponent(region.enabled ? 0.85 : 0.4).setFill()
            NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
            text.draw(at: NSPoint(x: pill.minX + 8, y: pill.minY + 3), withAttributes: attrs)
        }
    }
}
