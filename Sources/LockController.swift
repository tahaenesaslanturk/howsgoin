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

    /// HowsGoin'un kendi WhatsApp Web penceresi (AppDelegate bağlar).
    var webIsVisible: () -> Bool = { false }
    var webIsKey: () -> Bool = { false }

    /// Önbelleğe alınmış WhatsApp süreci (başlatma/kapanma bildirimleriyle güncellenir).
    private var cachedWhatsApp: NSRunningApplication?
    /// Yerel WhatsApp uygulaması — yalnızca "Yerel WhatsApp uygulamasını da kilitle" açıksa dikkate alınır.
    private var whatsApp: NSRunningApplication? {
        guard Prefs.lockNativeApp else { return nil }
        if let a = cachedWhatsApp, !a.isTerminated { return a }
        cachedWhatsApp = nil
        return nil
    }
    private var trackTimer: Timer?
    private var idleTimer: Timer?
    private var focusLossWork: DispatchWorkItem?
    private var wantsFocus = false
    /// WhatsApp Web'de arama sürüyor: odak kaybı ve hareketsizlik kilidi beklemede.
    private(set) var inCall = false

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
            if WhatsApp.isWhatsApp(app(n)) {
                self?.cachedWhatsApp = app(n)
                if Prefs.lockNativeApp { self?.lock(.whatsappLaunch); self?.tick() }
            }
        }
        on(NSWorkspace.didTerminateApplicationNotification) { [weak self] n in
            if WhatsApp.isWhatsApp(app(n)) {
                self?.cachedWhatsApp = nil
                if Prefs.lockNativeApp { self?.lock(.whatsappQuit) }
                self?.tick()
            }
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
        NSLog("HowsGoin: kilitlendi (\(reason.rawValue))")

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
        let fromWeb = webIsKey()
        tick()
        NSLog("HowsGoin: kilit açıldı")
        onStateChange?()

        if !fromWeb, let wa = whatsApp {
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
        Biometrics.macOwner(reason: "HowsGoin şifresini sıfırlamak için Mac şifrenizi girin") { [weak self] ok in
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
        alert.messageText = "HowsGoin"
        alert.informativeText = reason.prefix(1).uppercased() + reason.dropFirst() + "."
        alert.addButton(withTitle: "Tamam")
        alert.addButton(withTitle: "Vazgeç")
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "HowsGoin şifresi"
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
        if WhatsApp.isWhatsApp(app) { cachedWhatsApp = app }
        if WhatsApp.isWhatsApp(app) && Prefs.lockNativeApp {
            focusLossWork?.cancel()
            focusLossWork = nil
            if isLocked {
                wantsFocus = true
                tick()
                maybeAutoTouchID()
            }
        } else if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            // HowsGoin öne geldi (Web penceresi ya da ayarlar)
            if webIsKey() { webActivated() }
        } else {
            if isLocked { tick() } else { evaluateFocus() }
        }
    }

    /// WhatsApp (yerel uygulama ya da HowsGoin'un Web penceresi) şu an önde mi?
    private func whatsAppInFront() -> Bool {
        let front = NSWorkspace.shared.frontmostApplication
        if Prefs.lockNativeApp && WhatsApp.isWhatsApp(front) { return true }
        return front?.processIdentifier == ProcessInfo.processInfo.processIdentifier && webIsKey()
    }

    /// Arama başladı/bitti. Arama sürerken otomatik kilit yok; bitince odak yeniden değerlendirilir.
    func setInCall(_ v: Bool) {
        guard v != inCall else { return }
        inCall = v
        if v {
            focusLossWork?.cancel()
            focusLossWork = nil
        } else {
            evaluateFocus()
        }
    }

    /// Web penceresi öne geldi / anahtar pencere oldu.
    func webActivated() {
        focusLossWork?.cancel()
        focusLossWork = nil
        if isLocked { maybeAutoTouchID() }
    }

    /// Web penceresi odağı kaybetti (başka uygulama ya da pencere).
    func webDeactivated() {
        DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.evaluateFocus() } }
    }

    private func evaluateFocus() {
        guard !isLocked, !inCall, Prefs.lockOnFocusLoss, whatsApp != nil || webIsVisible() else { return }
        guard !whatsAppInFront(), focusLossWork == nil else { return }
        let delay = max(0, Prefs.focusLossDelay)
        if delay == 0 { lock(.focusLoss); return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.focusLossWork = nil
                if self?.whatsAppInFront() == false, self?.inCall == false { self?.lock(.focusLoss) }
            }
        }
        focusLossWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(delay), execute: work)
    }

    private func checkIdle() {
        guard !isLocked, !inCall, Prefs.idleMinutes > 0, whatsApp != nil || webIsVisible(),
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
        onStateChange?()
    }

    private func clear<P: NSPanel>(_ dict: inout [CGWindowID: P]) {
        for p in dict.values { panelLevels[ObjectIdentifier(p)] = nil; p.orderOut(nil); p.close() }
        dict.removeAll()
    }

    /// Yerel WhatsApp uygulamasının pencerelerini kilitliyken kaplar.
    private func tick() {
        guard isLocked, let wa = whatsApp else {
            clear(&overlays)
            return
        }
        let snap = WindowSnapshot.take()
        let wins = wa.isHidden ? [] : snap.windows(of: wa.processIdentifier)
        syncLock(wins, snap: snap, active: wa.isActive)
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
}
