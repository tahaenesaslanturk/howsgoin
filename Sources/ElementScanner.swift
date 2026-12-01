import AppKit
import ApplicationServices

/// Bulanıklaştırılabilir tek bir WhatsApp öğesi. Koordinatlar Erişilebilirlik (sol-üst orijinli) ekran koordinatlarıdır.
struct BlurItem: Sendable {
    enum Kind: Sendable { case bubble, photo, name, preview, header, composer }
    let kind: Kind
    let rect: CGRect
    /// Fareyle üzerine gelince birlikte açılan grup (ör. bir sohbet satırının fotoğraf/ad/önizlemesi)
    let group: Int
    /// Grubun tamamının alanı (satırın ya da balonun kendisi)
    let groupRect: CGRect
}

struct ScanResult: Sendable {
    let pid: pid_t
    let window: CGRect
    let items: [BlurItem]
    let list: CGRect?
    let messages: CGRect?
    /// WhatsApp'ın yarı saydam çubuklarındaki kontroller (başlık, arama, düğmeler): her zaman net kalır.
    let controls: [CGRect]
    /// Üst/alt çubukların alanı: fare buradayken altındaki öğe açılmaz.
    let bars: [CGRect]
    let time: Date
    /// Ağaçta beklenen yapı bulundu mu? (Bulunamazsa güvenli tarafta kalıp pencerenin tamamı bulanıklaşır.)
    var recognized: Bool { list != nil || messages != nil }
}

/// WhatsApp'ın Erişilebilirlik ağacını arka planda ~25 Hz tarar; mesaj balonlarının, sohbet satırlarının,
/// başlığın ve yazma alanının ekrandaki yerlerini çıkarır. Metin içeriği okunmaz, yalnızca konumlar.
final class ElementScanner: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.whatslock.ax", qos: .userInteractive)
    private let mutex = NSLock()
    private var _latest: ScanResult?

    var latest: ScanResult? {
        mutex.lock(); defer { mutex.unlock() }
        return _latest
    }

    // Yalnızca `queue` üzerinde erişilir:
    private var timer: DispatchSourceTimer?
    private var pid: pid_t = 0
    private var app: AXUIElement?
    private var window: AXUIElement?
    private var listTable: AXUIElement?
    private var messagesTable: AXUIElement?
    private var headerBar: AXUIElement?
    private var composer: AXUIElement?
    private var listLeft: CGFloat?
    private var splitterMid: CGFloat?
    /// Sohbet listesinin üst çubuğunun (başlık + arama) alt kenarı; satırlar bunun altına kayar.
    private var staticControls: [CGRect] = []
    private var staticBars: [CGRect] = []
    private var chatBarTopStatic: CGFloat?
    private var hotUntil = Date.distantPast
    private var lastScanAt = Date.distantPast
    #if WHATSLOCK_DEBUG
    var debugScans = 0
    var debugNotes: [String: Int] = [:]
    #endif
    private var lastWalk = Date.distantPast

    func start(pid: pid_t) {
        queue.async {
            if self.pid != pid {
                self.pid = pid
                let app = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(app, 0.25)
                self.app = app
                self.forget()
            }
            guard self.timer == nil else { return }
            let t = DispatchSource.makeTimerSource(queue: self.queue)
            t.schedule(deadline: .now(), repeating: .milliseconds(40), leeway: .milliseconds(5))
            t.setEventHandler { [weak self] in self?.timerFired() }
            t.resume()
            self.timer = t
        }
    }

    /// Bir şey değişiyor (fare hareketi, kaydırma, yeni mesaj): kısa süre tam hızda tara.
    func markHot(immediate: Bool = false) {
        queue.async {
            self.hotUntil = Date().addingTimeInterval(0.8)
            if immediate, Date().timeIntervalSince(self.lastScanAt) > 0.015 { self.scan() }
        }
    }

    /// WhatsApp bir değişiklik bildirdi (yeni mesaj, sohbet değişimi): tek bir ek tarama yap.
    /// Hızlı moda geçmez — taramanın kendisi de bildirim ürettiğinden geri besleme döngüsü oluşmasın.
    func noteChanged(structural: Bool) {
        queue.async {
            if structural, Date().timeIntervalSince(self.lastWalk) > 0.5 { self.lastWalk = .distantPast }
            if Date().timeIntervalSince(self.lastScanAt) > 0.12 { self.scan() }
        }
    }

    private func timerFired() {
        // Sakinken ~1.3 Hz (yeni içerikte WhatsApp zaten bildirim gönderir), kaydırma/tıklama/yeni içerik sonrası kısa süre ~20 Hz — WhatsApp'ı gereksiz yormamak için.
        let since = Date().timeIntervalSince(lastScanAt)
        if (Date() < hotUntil && since >= 0.045) || since >= 0.75 { scan() }
    }

    // MARK: - WhatsApp'ın kendi değişiklik bildirimleri (yeni mesaj, sohbet değişimi…)

    private var observer: AXObserver?
    private var observedPid: pid_t = 0

    /// Ana iş parçacığından çağrılır.
    func observe(pid: pid_t) {
        guard observedPid != pid else { return }
        if let old = observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(old), .defaultMode)
            observer = nil
        }
        observedPid = pid
        var obs: AXObserver?
        let callback: AXObserverCallback = { _, _, note, refcon in
            guard let refcon else { return }
            let me = Unmanaged<ElementScanner>.fromOpaque(refcon).takeUnretainedValue()
            #if WHATSLOCK_DEBUG
            me.debugNotes[note as String, default: 0] += 1
            #endif
            me.noteChanged(structural: note as String == kAXCreatedNotification || note as String == kAXUIElementDestroyedNotification)
        }
        guard AXObserverCreate(pid, callback, &obs) == .success, let obs else { return }
        let app = AXUIElementCreateApplication(pid)
        let ref = Unmanaged.passUnretained(self).toOpaque()
        for n in [kAXCreatedNotification, kAXUIElementDestroyedNotification, kAXValueChangedNotification,
                  kAXLayoutChangedNotification, kAXFocusedUIElementChangedNotification, kAXRowCountChangedNotification,
                  kAXSelectedChildrenChangedNotification, kAXWindowMovedNotification, kAXWindowResizedNotification] {
            AXObserverAddNotification(obs, app, n as CFString, ref)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .defaultMode)
        observer = obs
    }

    func stop() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
            self.publish(nil)
        }
    }

    private func publish(_ r: ScanResult?) {
        mutex.lock(); _latest = r; mutex.unlock()
    }

    private func forget() {
        window = nil; listTable = nil; messagesTable = nil; headerBar = nil; composer = nil
        listLeft = nil; splitterMid = nil; staticControls = []; staticBars = []; chatBarTopStatic = nil; lastWalk = .distantPast
    }

    // MARK: - AX yardımcıları

    private func values(_ e: AXUIElement, _ names: [String]) -> [AnyObject?]? {
        var out: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(e, names as CFArray, [], &out) == .success,
              let arr = out as? [AnyObject], arr.count == names.count else { return nil }
        return arr.map { v in
            if CFGetTypeID(v) == AXValueGetTypeID(), AXValueGetType(v as! AXValue) == .axError { return nil }
            return v
        }
    }

    private func rect(_ pos: AnyObject?, _ size: AnyObject?) -> CGRect? {
        guard let pos, let size, CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        guard AXValueGetValue(pos as! AXValue, .cgPoint, &p), AXValueGetValue(size as! AXValue, .cgSize, &s) else { return nil }
        return CGRect(origin: p, size: s)
    }

    private func frame(_ e: AXUIElement) -> CGRect? {
        guard let v = values(e, [kAXPositionAttribute, kAXSizeAttribute]) else { return nil }
        return rect(v[0], v[1])
    }

    private func children(_ e: AXUIElement) -> [AXUIElement]? {
        var v: AnyObject?
        guard AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v) == .success else { return nil }
        return v as? [AXUIElement]
    }

    private struct Node { let el: AXUIElement; let role: String; let ident: String; let frame: CGRect? }

    private func nodes(_ list: [AXUIElement]) -> [Node] {
        list.compactMap { el in
            guard let v = values(el, [kAXRoleAttribute, kAXIdentifierAttribute, kAXPositionAttribute, kAXSizeAttribute])
            else { return nil }
            return Node(el: el, role: v[0] as? String ?? "", ident: v[1] as? String ?? "", frame: rect(v[2], v[3]))
        }
    }

    // MARK: - Yapıyı bulma (yavaş, ~0.6 sn'de bir)

    private func walk() {
        lastWalk = Date()
        guard let app else { return }
        var win: AnyObject?
        if AXUIElementCopyAttributeValue(app, kAXMainWindowAttribute as CFString, &win) != .success {
            AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &win)
        }
        guard let w = win, CFGetTypeID(w) == AXUIElementGetTypeID() else { forget(); return }
        let wEl = w as! AXUIElement
        window = wEl
        var list: AXUIElement?, messages: AXUIElement?, header: AXUIElement?, comp: AXUIElement?
        var left: CGFloat?, split: CGFloat?
        var ctrls: [CGRect] = [], barsFound: [CGRect] = [], chatTop: CGFloat?

        func visit(_ e: AXUIElement, _ depth: Int) {
            guard depth < 14, let kids = children(e) else { return }
            for n in nodes(kids) {
                switch n.ident {
                case "ChatListView_TableView": list = n.el; continue
                case "ChatMessagesTableView": messages = n.el; continue
                case "ChatBar_ComposerTextView": comp = n.el; continue
                case "TokenizedSearchBar_TextView": if let f = n.frame { left = f.minX - 16 }
                case "WDSNavigationBar":
                    let barKids = children(n.el).map(nodes) ?? []
                    if let bf = n.frame { barsFound.append(bf) }
                    if barKids.contains(where: { $0.ident == "NavigationBar_HeaderViewButton" }) {
                        header = n.el
                        // Sohbet başlığındaki arama/diğer düğmeleri net kalır
                        ctrls += barKids.filter { $0.ident.hasSuffix("CallButton") || $0.ident == "NavigationBar_MoreButton" }
                            .compactMap { $0.frame }
                        continue
                    }
                    // Sohbet listesinin üst çubuğu: başlık, arama kutusu ve düğmeler net kalır
                    if let bf = n.frame { ctrls += barKids.compactMap { $0.frame }.filter { $0.width < bf.width - 4 } }
                default:
                    if n.ident.hasPrefix("ChatBar_"), n.role == kAXButtonRole, let f = n.frame {
                        ctrls.append(f)
                        chatTop = min(chatTop ?? f.minY, f.minY)
                    }
                }
                if n.role == kAXSplitterRole, let f = n.frame { split = f.midX }
                visit(n.el, depth + 1)
            }
        }
        visit(wEl, 0)
        listTable = list; messagesTable = messages; headerBar = header; composer = comp
        listLeft = left; splitterMid = split
        staticControls = ctrls; staticBars = barsFound; chatBarTopStatic = chatTop
    }

    // MARK: - Hızlı tarama (~25 Hz)

    private func scan() {
        lastScanAt = Date()
        #if WHATSLOCK_DEBUG
        debugScans += 1
        #endif
        if Date().timeIntervalSince(lastWalk) > 2 || window == nil { walk() }
        guard let window, let winFrame = frame(window) else { forget(); publish(nil); return }

        var items: [BlurItem] = []
        var controls: [CGRect] = []
        var bars: [CGRect] = []
        var listRect: CGRect?
        var messagesRect: CGRect?
        var stale = false

        // Yarı saydam çubuklardaki kontroller (yapı taramasında bulunur, nadiren değişir)
        controls += staticControls
        bars += staticBars

        // Sohbet listesi: her satır = fotoğraf | ad (üst yarı) + önizleme (alt yarı)
        if let table = listTable, let tf = frame(table), let kids = children(table) {
            let left = max(listLeft ?? tf.minX, tf.minX)
            let right = min(splitterMid ?? tf.maxX, tf.maxX)
            let column = CGRect(x: left, y: tf.minY, width: max(0, right - left), height: tf.height).intersection(winFrame)
            listRect = column.isNull ? nil : column
            for (i, n) in nodes(kids).enumerated() where n.role == kAXButtonRole {
                guard let f = n.frame, let col = listRect else { continue }
                let row = CGRect(x: col.minX, y: f.minY, width: col.width, height: f.height)
                let visible = row.intersection(col)
                guard !visible.isNull, visible.height > 1 else { continue }
                let photoW = min(68, row.width)
                let textX = row.minX + photoW
                let half = row.height / 2
                let g = 1000 + i
                let parts: [(BlurItem.Kind, CGRect)] = [
                    (.photo, CGRect(x: row.minX, y: row.minY, width: photoW, height: row.height)),
                    (.name, CGRect(x: textX, y: row.minY, width: row.maxX - textX, height: half)),
                    (.preview, CGRect(x: textX, y: row.minY + half, width: row.maxX - textX, height: row.height - half)),
                ]
                for (kind, r) in parts {
                    let c = r.intersection(col)
                    if !c.isNull, c.height > 1 { items.append(BlurItem(kind: kind, rect: c, group: g, groupRect: visible)) }
                }
            }
        } else if listTable != nil { stale = true }

        // Sohbet başlığı: kişi/grup fotoğrafı + adı + durum (arama düğmelerine kadar). Düğmeler net kalır.
        if let bar = headerBar, let bf = frame(bar) {
            let limit = staticControls.filter { $0.minY < bf.maxY && $0.maxY > bf.minY && $0.minX > bf.minX }
                .map(\.minX).min() ?? bf.maxX
            let r = CGRect(x: bf.minX, y: bf.minY, width: max(0, limit - 6 - bf.minX), height: bf.height).intersection(winFrame)
            if !r.isNull, r.width > 1 { items.append(BlurItem(kind: .header, rect: r, group: 3000, groupRect: r)) }
        } else if headerBar != nil { stale = true }

        // Yazma çubuğu: düğmeler net; yazma alanı ayara göre
        var chatBarTop = chatBarTopStatic
        if let comp = composer, let f = frame(comp) {
            chatBarTop = min(chatBarTop ?? f.minY, f.minY)
            let r = f.insetBy(dx: -6, dy: -6).intersection(winFrame)
            if !r.isNull { items.append(BlurItem(kind: .composer, rect: r, group: 4000, groupRect: r)) }
        } else if composer != nil { stale = true }

        // Mesajlar: her balon ayrı (tarih ayraçları hariç); yarı saydam çubukların altında da bulanık kalır
        if let table = messagesTable, let tf = frame(table), let kids = children(table) {
            let area = tf.intersection(winFrame)
            messagesRect = area.isNull ? nil : area
            if let top = chatBarTop, let a = messagesRect {
                bars.append(CGRect(x: a.minX, y: top - 8, width: a.width, height: a.maxY - top + 8))
            }
            for (i, n) in nodes(kids).enumerated() where n.role != kAXHeadingRole {
                guard let f = n.frame, let area = messagesRect else { continue }
                let c = f.insetBy(dx: -2, dy: -2).intersection(area)
                if !c.isNull, c.height > 1 { items.append(BlurItem(kind: .bubble, rect: c, group: 2000 + i, groupRect: c)) }
            }
        } else if messagesTable != nil { stale = true }

        if stale { lastWalk = .distantPast } // sohbet değişti → yapıyı hemen yeniden bul
        publish(ScanResult(pid: pid, window: winFrame, items: items, list: listRect, messages: messagesRect,
                           controls: controls, bars: bars, time: Date()))
    }
}
