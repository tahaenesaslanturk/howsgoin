import AppKit
import CoreGraphics

enum LockReason: String {
    case startup, manual, focusLoss, idle, sleep, screenLock, whatsappLaunch, whatsappQuit
}

enum UnlockResult {
    case success
    case wrong(remaining: Int)
    case lockedOut(TimeInterval)
    case noPassword
}

/// Kilit durumu, WhatsApp pencere takibi ve tüm otomatik kilit tetikleyicileri.
@MainActor
final class LockController {
    static let shared = LockController()

    private(set) var isLocked = false
    var onStateChange: (() -> Void)?
    var onNeedsPasswordWindow: ((PasswordView.Mode) -> Void)?

    private var overlays: [CGWindowID: OverlayPanel] = [:]
    private var privacyOverlays: [CGWindowID: PrivacyHost] = [:]
    private let scanner = ElementScanner()
    private var scannerRunning = false
    private var axTrusted = false
    private var axCheckedAt = Date.distantPast
    private var monitors: [Any] = []
    /// Kaydırma / sohbet değiştirme sırasında öğe konumları güncellenene kadar ilgili alanın tamamı bulanık tutulur.
    private var guardUntil = Date.distantPast
    private var guardPoint = NSPoint.zero
    private var guardIsClick = false
    private var idleTicks = 0
    private var lastMouse = NSPoint(x: -1, y: -1)
    private var lastFlags: NSEvent.ModifierFlags = []
    private var lastScanTime: Date?
    /// Son bilinen WhatsApp pencere çerçeveleri (fare/kaydırma olaylarını süzmek için)
    private var waFrames: [NSRect] = []


    /// Önbelleğe alınmış WhatsApp süreci (başlatma/kapanma bildirimleriyle güncellenir).
    private var cachedWhatsApp: NSRunningApplication?
    private var whatsApp: NSRunningApplication? {
        if let a = cachedWhatsApp, !a.isTerminated { return a }
        cachedWhatsApp = nil
        return nil
    }
    private var trackTimer: Timer?
    private var idleTimer: Timer?
    private var focusLossWork: DispatchWorkItem?
    private var wantsFocus = false

    private var failedAttempts = 0
    private var lockoutUntil: Date?
    private let freeAttempts = 5

    private var touchIDInFlight = false
    private var lastAutoTouchID = Date.distantPast

    private var observers: [NSObjectProtocol] = []

    // MARK: - Başlatma

    func start() {
        let wnc = NSWorkspace.shared.notificationCenter
        func on(_ name: Notification.Name, center: NotificationCenter = wnc, _ body: @escaping @MainActor (Notification) -> Void) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { n in
                MainActor.assumeIsolated { body(n) }
            })
        }
        func app(_ n: Notification) -> NSRunningApplication? {
            n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        }

        on(NSWorkspace.didActivateApplicationNotification) { [weak self] n in self?.appActivated(app(n)) }
        on(NSWorkspace.didLaunchApplicationNotification) { [weak self] n in
            if WhatsApp.isWhatsApp(app(n)) { self?.cachedWhatsApp = app(n); self?.lock(.whatsappLaunch); self?.tick() }
        }
        on(NSWorkspace.didTerminateApplicationNotification) { [weak self] n in
            if WhatsApp.isWhatsApp(app(n)) { self?.cachedWhatsApp = nil; self?.lock(.whatsappQuit); self?.tick() }
        }
        on(NSWorkspace.didUnhideApplicationNotification) { [weak self] n in
            if WhatsApp.isWhatsApp(app(n)) { self?.tick() }
        }
        on(NSWorkspace.didHideApplicationNotification) { [weak self] n in
            if WhatsApp.isWhatsApp(app(n)) { self?.tick() }
        }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            on(name) { [weak self] _ in if Prefs.lockOnSleep { self?.lock(.sleep) } }
        }
        let dnc = DistributedNotificationCenter.default()
        for name in ["com.apple.screenIsLocked", "com.apple.screensaver.didstart"] {
            on(Notification.Name(name), center: dnc) { [weak self] _ in if Prefs.lockOnSleep { self?.lock(.screenLock) } }
        }

        idleTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIdle() }
        }

        cachedWhatsApp = WhatsApp.find()
        startTracking()
        lock(.startup)
    }

    // MARK: - Kilitle / Aç

    func lock(_ reason: LockReason) {
        focusLossWork?.cancel()
        focusLossWork = nil
        guard !isLocked else { return }
        guard PasswordStore.hasPassword else {
            if reason == .manual { onNeedsPasswordWindow?(.create) }
            return
        }
        isLocked = true
        NSLog("WhatsLock: kilitlendi (\(reason.rawValue))")

        if let wa = whatsApp {
            if Prefs.hideWhenLocked && !wa.isActive && reason != .startup { wa.hide() }
            if wa.isActive { wantsFocus = true }
        }
        tick()
        onStateChange?()
    }

    func unlock() {
        guard isLocked else { return }
        isLocked = false
        failedAttempts = 0
        lockoutUntil = nil
        wantsFocus = false
        tick() // gizlilik katmanı kilit katmanının yerini anında alır
        NSLog("WhatsLock: kilit açıldı")
        onStateChange?()

        if let wa = whatsApp {
            wa.unhide()
            wa.activate()
        }
        // WhatsApp öne gelmezse odak kaybı sayacını başlat.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            MainActor.assumeIsolated { self?.evaluateFocus() }
        }
    }

    // MARK: - Doğrulama

    /// Şifreyi denetler; hatalı denemeleri sayar ve 5 hatadan sonra artan bekleme uygular.
    func checkPassword(_ password: String) -> UnlockResult {
        guard PasswordStore.hasPassword else { return .noPassword }
        if let until = lockoutUntil, until > Date() { return .lockedOut(until.timeIntervalSinceNow) }
        if PasswordStore.verify(password) {
            failedAttempts = 0
            lockoutUntil = nil
            return .success
        }
        failedAttempts += 1
        if failedAttempts >= freeAttempts {
            let extra = failedAttempts - freeAttempts
            let wait = min(30 * pow(2, Double(extra)), 15 * 60)
            lockoutUntil = Date().addingTimeInterval(wait)
            return .lockedOut(wait)
        }
        return .wrong(remaining: freeAttempts - failedAttempts)
    }

    func unlock(withPassword password: String) -> UnlockResult {
        let r = checkPassword(password)
        if case .success = r { unlock() }
        return r
    }

    func unlockWithTouchID() {
        guard !touchIDInFlight, Biometrics.available else { return }
        touchIDInFlight = true
        Biometrics.touchID(reason: "WhatsApp kilidini açmak için") { [weak self] ok in
            guard let self else { return }
            self.touchIDInFlight = false
            self.lastAutoTouchID = Date()
            if ok { self.unlock() } else { self.wantsFocus = true; self.tick() }
        }
    }

    func forgotPassword() {
        Biometrics.macOwner(reason: "WhatsLock şifresini sıfırlamak için Mac şifrenizi girin") { [weak self] ok in
            guard ok, let self else { return }
            self.unlock()
            self.onNeedsPasswordWindow?(.reset)
        }
    }

    /// Menü işlemleri (çıkış, kilidi aç, ayarlar) için kimlik doğrulama.
    func requireAuth(reason: String, completion: @escaping @MainActor (Bool) -> Void) {
        guard PasswordStore.hasPassword else { completion(true); return }
        if Prefs.useTouchID && Biometrics.available {
            Biometrics.touchID(reason: reason) { [weak self] ok in
                if ok { completion(true) } else { self?.passwordPrompt(reason, completion) }
            }
        } else {
            passwordPrompt(reason, completion)
        }
    }

    private func passwordPrompt(_ reason: String, _ completion: @MainActor (Bool) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "WhatsLock"
        alert.informativeText = reason.prefix(1).uppercased() + reason.dropFirst() + "."
        alert.addButton(withTitle: "Tamam")
        alert.addButton(withTitle: "Vazgeç")
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "WhatsLock şifresi"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { completion(false); return }

        let message: String
        switch checkPassword(field.stringValue) {
        case .success: completion(true); return
        case .noPassword: completion(true); return
        case .wrong: message = "Hatalı şifre."
        case .lockedOut(let s): message = "Çok fazla hatalı deneme. \(Int(s.rounded(.up))) sn bekleyin."
        }
        let err = NSAlert()
        err.alertStyle = .warning
        err.messageText = message
        err.runModal()
        completion(false)
    }

    // MARK: - Otomatik kilit tetikleyicileri

    private func appActivated(_ app: NSRunningApplication?) {
        guard let app else { return }
        if WhatsApp.isWhatsApp(app) {
            cachedWhatsApp = app
            focusLossWork?.cancel()
            focusLossWork = nil
            if isLocked {
                wantsFocus = true
                tick()
                maybeAutoTouchID()
            }
        } else if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            // Kendi pencerelerimiz (ayarlar vb.) — yok say.
        } else {
            if isLocked { tick() } else { evaluateFocus() }
        }
    }

    private func evaluateFocus() {
        guard !isLocked, Prefs.lockOnFocusLoss, whatsApp != nil else { return }
        let front = NSWorkspace.shared.frontmostApplication
        guard !WhatsApp.isWhatsApp(front), focusLossWork == nil else { return }
        let delay = max(0, Prefs.focusLossDelay)
        if delay == 0 { lock(.focusLoss); return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.focusLossWork = nil
                if !WhatsApp.isWhatsApp(NSWorkspace.shared.frontmostApplication) { self?.lock(.focusLoss) }
            }
        }
        focusLossWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(delay), execute: work)
    }

    private func checkIdle() {
        guard !isLocked, Prefs.idleMinutes > 0, whatsApp != nil,
              let anyInput = CGEventType(rawValue: ~0) else { return }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        if idle >= Double(Prefs.idleMinutes * 60) { lock(.idle) }
    }

    private func maybeAutoTouchID() {
        guard Prefs.useTouchID, Prefs.autoTouchID, Biometrics.available, !touchIDInFlight,
              Date().timeIntervalSince(lastAutoTouchID) > 15 else { return }
        lastAutoTouchID = Date()
        unlockWithTouchID()
    }

    // MARK: - Pencere takibi

    private func startTracking() {
        guard trackTimer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common) // menü/sürükleme sırasında da çalışsın
        trackTimer = t
    }

    func togglePrivacyBlur() {
        Prefs.privacyBlur.toggle()
        tick()
        onStateChange?()
    }

    private func clear<P: NSPanel>(_ dict: inout [CGWindowID: P]) {
        for p in dict.values { panelLevels[ObjectIdentifier(p)] = nil; p.orderOut(nil); p.close() }
        dict.removeAll()
    }

    private func tick() {
        guard let wa = whatsApp else {
            clear(&overlays)
            clearPrivacy()
            setScanner(nil)
            return
        }
        let wantPrivacy = !isLocked && Prefs.privacyBlur
        refreshAccessibility()
        setScanner(wantPrivacy && axTrusted ? wa.processIdentifier : nil)

        // Gizlilik modunda hiçbir şey değişmiyorsa (fare, tarama, tuşlar) her karede pencere listesini sorgulama.
        if !isLocked && overlays.isEmpty {
            idleTicks += 1
            let mouse = NSEvent.mouseLocation
            let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let scanTime = scanner.latest?.time
            // Fare yalnızca WhatsApp üzerindeyse (ya da yeni çıktıysa) önemli: üzerine gelince göster.
            let mouseMatters = mouse != lastMouse &&
                (waFrames.contains { $0.contains(mouse) } || waFrames.contains { $0.contains(lastMouse) })
            let changed = mouseMatters || flags != lastFlags || scanTime != lastScanTime || Date() < guardUntil
            lastMouse = mouse; lastFlags = flags; lastScanTime = scanTime
            if !changed && idleTicks % 4 != 0 { return }
        }
        guard isLocked || wantPrivacy || !privacyOverlays.isEmpty || !overlays.isEmpty else { return }

        let snap = WindowSnapshot.take()
        let wins = wa.isHidden ? [] : snap.windows(of: wa.processIdentifier)
        waFrames = wins.map(\.frame)
        let active = wa.isActive

        // Önce yeni katmanı yerleştir, sonra eskisini kaldır — geçişte içerik bir kare bile açıkta kalmasın.
        if isLocked {
            syncLock(wins, snap: snap, active: active)
            clearPrivacy()
        } else if wantPrivacy {
            syncPrivacy(wins, snap: snap, active: active)
            clear(&overlays)
        } else {
            clear(&overlays)
            clearPrivacy()
        }
    }

    /// Paneli WhatsApp penceresinin tam üstüne yerleştirir.
    /// WhatsApp öndeyken panel "floating" seviyede (aktivasyonda bir kare bile görünmesin);
    /// arkadayken normal seviyede, doğrudan WhatsApp penceresinin üstünde durur.
    private var panelLevels: [ObjectIdentifier: NSWindow.Level] = [:]

    private func place(_ panel: NSPanel, over w: WAWindow, snap: WindowSnapshot, active: Bool) {
        if panel.frame != w.frame { panel.setFrame(w.frame, display: true) }
        let level: NSWindow.Level = active ? .floating : .normal
        let key = ObjectIdentifier(panel)
        if panelLevels[key] != level { panel.level = level; panelLevels[key] = level }
        if active {
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else if !panel.isVisible || !snap.isDirectly(panel.windowNumber, above: w.id) {
            panel.order(.above, relativeTo: Int(w.id))
        }
    }

    private func prune<P: NSPanel>(_ dict: inout [CGWindowID: P], keeping live: Set<CGWindowID>) {
        for (id, p) in dict where !live.contains(id) {
            p.orderOut(nil)
            panelLevels[ObjectIdentifier(p)] = nil
            p.close()
            dict[id] = nil
        }
    }

    private func syncLock(_ wins: [WAWindow], snap: WindowSnapshot, active: Bool) {
        prune(&overlays, keeping: Set(wins.map(\.id)))
        let largest = wins.max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }?.id
        for w in wins {
            let panel = overlays[w.id] ?? OverlayPanel(controller: self)
            overlays[w.id] = panel
            panel.applyAppearance()
            panel.unlockView.setCompact(w.id != largest || w.frame.width < 320 || w.frame.height < 340)
            place(panel, over: w, snap: snap, active: active)
        }
        if wantsFocus, active, let id = largest, let panel = overlays[id] {
            wantsFocus = false
            panel.focusField()
        }
    }

    // MARK: - Sohbet gizliliği (öğe bazlı)

    private func clearPrivacy() {
        for h in privacyOverlays.values { panelLevels[ObjectIdentifier(h.panel)] = nil; h.close() }
        privacyOverlays.removeAll()
    }

    private func setScanner(_ pid: pid_t?) {
        if let pid {
            scanner.observe(pid: pid)
            scanner.start(pid: pid) // aynı pid ile tekrar çağrı zararsız
            scannerRunning = true
        } else if scannerRunning {
            scanner.stop()
            scannerRunning = false
        }
    }

    private func refreshAccessibility() {
        guard Date().timeIntervalSince(axCheckedAt) > 2 else { return }
        axCheckedAt = Date()
        axTrusted = Permissions.accessibility
        if axTrusted && monitors.isEmpty { installMonitors() }
    }

    /// Kaydırma ve tıklamaları izler (Erişilebilirlik izniyle). Kaydırırken öğeler yer değiştirdiğinden,
    /// konumlar yetişene kadar o alanın tamamı bulanık tutulur — tıpkı eklentideki gibi hiçbir şey açığa çıkmaz.
    private func installMonitors() {
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel, handler: { _ in
            let p = NSEvent.mouseLocation
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard self.waFrames.contains(where: { $0.contains(p) }) else { return } // yalnızca WhatsApp üzerinde
                self.guardUntil = Date().addingTimeInterval(0.35)
                self.guardPoint = p
                self.guardIsClick = false
                self.scanner.markHot(immediate: true)
            } }
        }) { monitors.append(m) }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: { _ in
            let p = NSEvent.mouseLocation
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard self.waFrames.contains(where: { $0.contains(p) }) else { return } // yalnızca WhatsApp üzerinde
                self.guardUntil = Date().addingTimeInterval(0.5)
                self.guardPoint = p
                self.guardIsClick = true
                self.scanner.markHot(immediate: true)
            } }
        }) { monitors.append(m) }
    }

    private func syncPrivacy(_ wins: [WAWindow], snap: WindowSnapshot, active: Bool) {
        for (id, h) in privacyOverlays where !wins.contains(where: { $0.id == id }) {
            panelLevels[ObjectIdentifier(h.panel)] = nil
            h.close()
            privacyOverlays[id] = nil
        }
        let mouse = NSEvent.mouseLocation
        let flags = NSEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let revealAll = Prefs.revealWithControl && flags == .control
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        func cocoa(_ r: CGRect) -> NSRect { NSRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height) }
        let scan = axTrusted ? scanner.latest : nil

        for w in wins {
            let host = privacyOverlays[w.id] ?? PrivacyHost()
            privacyOverlays[w.id] = host
            place(host.panel, over: w, snap: snap, active: active)
            host.level = active ? .floating : .normal

            if revealAll || (Prefs.revealAllOnAppHover && w.frame.contains(mouse)) {
                host.update([])
                continue
            }
            guard let scan, scan.recognized, scan.pid == whatsApp?.processIdentifier,
                  Date().timeIntervalSince(scan.time) < 1,
                  abs(cocoa(scan.window).minX - w.frame.minX) < 2, abs(cocoa(scan.window).maxY - w.frame.maxY) < 2,
                  abs(scan.window.width - w.frame.width) < 2, abs(scan.window.height - w.frame.height) < 2
            else {
                if scan != nil { scanner.markHot(immediate: true) } // pencere taşındı/boyutlandı: hemen yeniden tara
                // Öğeler okunamıyor (izin yok / pencere eşleşmedi / WhatsApp yapısı değişti): güvenli tarafta kal.
                host.update([w.frame])
                continue
            }
            host.update(elementRects(scan, window: w.frame, mouse: mouse, cocoa: cocoa))
        }
    }

    private func elementRects(_ scan: ScanResult, window: NSRect, mouse: NSPoint, cocoa: (CGRect) -> NSRect) -> [NSRect] {
        let items = scan.items.filter { Prefs.blurs($0.kind) }

        // Net kalması gerekenler: çubuk kontrolleri + bulanıklaştırılmayan başlık/yazma alanı
        // (balonlar yarı saydam çubukların altından geçtiği için bunları delik olarak bırakırız).
        var holes = scan.controls.map(cocoa)
        holes += scan.items.filter { ($0.kind == .header || $0.kind == .composer) && !Prefs.blurs($0.kind) }.map { cocoa($0.rect) }

        // Fareyle üzerine gelinen öğe (grup) açılır — çubukların üzerindeyken değil.
        var hovered: Int? = nil
        if Prefs.revealOnHover, !scan.bars.map(cocoa).contains(where: { $0.contains(mouse) }) {
            hovered = items.first { cocoa($0.groupRect).contains(mouse) }?.group
        }

        // Bir sohbet satırının 3 parçası (fotoğraf/ad/önizleme) da seçiliyse satırı tek pencere kaplar.
        var rows: [Int: [NSRect]] = [:]
        var rects: [NSRect] = []
        for item in items where item.group != hovered {
            if (1000..<2000).contains(item.group) {
                rows[item.group, default: []].append(cocoa(item.rect))
            } else {
                rects.append(cocoa(item.rect))
            }
        }
        for parts in rows.values {
            if parts.count == 3 { rects.append(parts.dropFirst().reduce(parts[0]) { $0.union($1) }) }
            else { rects += parts }
        }

        // Kaydırma / tıklama koruması: konumlar yetişene kadar alanın tamamı bulanık
        if Date() < guardUntil {
            if let m = scan.messages.map(cocoa), Prefs.blurs(.bubble),
               m.contains(guardPoint) || (guardIsClick && (scan.list.map(cocoa)?.contains(guardPoint) ?? false)) {
                rects.append(m)
            }
            if let l = scan.list.map(cocoa), l.contains(guardPoint), !guardIsClick,
               Prefs.blurs(.name) || Prefs.blurs(.preview) || Prefs.blurs(.photo) {
                rects.append(l)
            }
        }

        var out: [NSRect] = []
        for r in rects {
            var pieces = [r.intersection(window)]
            for h in holes { pieces = pieces.flatMap { subtract(h, from: $0) } }
            out += pieces.filter { !$0.isNull && $0.width >= 1 && $0.height >= 1 }
        }
        return out
    }

    private func subtract(_ h: NSRect, from r: NSRect) -> [NSRect] {
        guard !r.isNull else { return [] }
        let i = r.intersection(h)
        guard !i.isNull, i.width > 0, i.height > 0 else { return [r] }
        return [
            NSRect(x: r.minX, y: r.minY, width: r.width, height: i.minY - r.minY),
            NSRect(x: r.minX, y: i.maxY, width: r.width, height: r.maxY - i.maxY),
            NSRect(x: r.minX, y: i.minY, width: i.minX - r.minX, height: i.height),
            NSRect(x: i.maxX, y: i.minY, width: r.maxX - i.maxX, height: i.height),
        ].filter { $0.width > 0 && $0.height > 0 }
    }

    #if WHATSLOCK_DEBUG
    func debugSummary() -> String {
        var out = "scans=\(scanner.debugScans) notes=\(scanner.debugNotes)\n"
        out += "locked=\(isLocked) ax=\(axTrusted) backdrop=\(Backdrop.available) scanner=\(scannerRunning)\n"
        if let s = scanner.latest {
            var counts: [String: Int] = [:]
            for i in s.items { counts["\(i.kind)", default: 0] += 1 }
            out += "scan recognized=\(s.recognized) age=\(String(format: "%.2f", Date().timeIntervalSince(s.time))) window=\(s.window) list=\(String(describing: s.list)) messages=\(String(describing: s.messages))\n"
            out += "items=\(counts.sorted { $0.key < $1.key })\n"
            for i in s.items.prefix(60) { out += "  \(i.kind) g\(i.group) \(i.rect.integral)\n" }
        } else { out += "scan=nil\n" }
        for (id, h) in privacyOverlays {
            out += "host wa=\(id) panel=\(h.panel.frame) level=\(h.panel.level.rawValue) children=\(h.panel.childWindows?.count ?? 0)\n"
            for c in h.panel.childWindows ?? [] { out += "  child \(c.frame.integral) lvl=\(c.level.rawValue)\n" }
        }
        return out
    }
    #endif
}
