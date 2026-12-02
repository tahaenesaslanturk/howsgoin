import AppKit
import WebKit

/// HowsGoin'un kendi WhatsApp Web penceresi. Gizlilik bulanıklığı sayfanın içinde CSS ile öğelerin
/// kendisine uygulanır; kilit ekranı aynı pencerede yerel olarak çizilir.
@MainActor
final class WebWindowController: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    static let home = URL(string: "https://web.whatsapp.com/")!
    /// WhatsApp Web desteklenen bir tarayıcı bekler; WKWebView'e Safari kimliği verilir.
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.1 Safari/605.1.15"

    let window: NSWindow
    let webView: GuardedWebView
    private let lockView: WebLockView
    private var lastState = ""
    private var lastActive: Bool?
    private var revealHeld = false
    private var flagsMonitor: Any?
    private var defaultsObserver: NSObjectProtocol?
    private var captureObservers: [NSKeyValueObservation] = []
    /// Sayfanın kendi bildirdiği arama durumu (mikrofon/kamera ya da WebRTC bağlantısı).
    private var pageInCall = false

    /// Arama sürüyor mu? WebKit'in mikrofon/kamera durumu ya da sayfanın bildirimi.
    /// Aramadayken sayfa "görünür" kalır ve otomatik kilit devreye girmez; yoksa arama düşebilir.
    var inCall: Bool {
        pageInCall || webView.microphoneCaptureState != .none || webView.cameraCaptureState != .none
    }

    init(controller: LockController) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default() // oturum kalıcı: QR bir kez okutulur
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.isElementFullscreenEnabled = true
        let content = WKUserContentController()
        let bridge = MessageBridge()
        content.add(bridge, name: "howsgoin")
        content.addUserScript(WKUserScript(
            source: PrivacyCSS.bootstrap(attributes: WebWindowController.attributes(locked: controller.isLocked, reveal: false),
                                         blur: Prefs.blurRadius, active: false),
            injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController = content

        webView = GuardedWebView(frame: NSRect(x: 0, y: 0, width: 1200, height: 800), configuration: config)
        webView.customUserAgent = Self.userAgent
        webView.allowsMagnification = true
        webView.autoresizingMask = [.width, .height]

        lockView = WebLockView(controller: controller)
        lockView.autoresizingMask = [.width, .height]

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "HowsGoin"
        window.minSize = NSSize(width: 760, height: 520)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = [.fullScreenPrimary]

        let container = NSView(frame: webView.frame)
        container.addSubview(webView)
        lockView.frame = container.bounds
        container.addSubview(lockView)
        window.contentView = container
        if !window.setFrameUsingName("HowsGoinWeb") { window.center() }
        window.setFrameAutosaveName("HowsGoinWeb")

        super.init()
        bridge.owner = self
        window.delegate = self
        captureObservers = [
            webView.observe(\.microphoneCaptureState) { [weak self] _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.callStateChanged() } }
            },
            webView.observe(\.cameraCaptureState) { [weak self] _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.callStateChanged() } }
            },
        ]
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.load(URLRequest(url: Self.home))

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.apply() } }

        // ⌃ Control basılıyken tümünü göster (yalnızca bu pencere öndeyken)
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] e in
            let held = e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .control
            MainActor.assumeIsolated {
                if let self, self.revealHeld != held { self.revealHeld = held; self.apply() }
            }
            return e
        }
        apply()
    }

    // MARK: - Durum

    static func attributes(locked: Bool, reveal: Bool) -> String {
        var a: [String] = []
        if Prefs.privacyBlur { a.append("on") }
        a += Prefs.webCategories
        if Prefs.revealOnHover { a.append("hover") }
        if Prefs.noDelay { a.append("nodelay") }
        if Prefs.revealAllOnAppHover { a.append("apphover") }
        if reveal && Prefs.revealWithControl { a.append("reveal") }
        if locked { a.append("locked") }
        return a.joined(separator: " ")
    }

    /// Ayarları ve kilit durumunu sayfaya uygular (yalnızca değiştiyse).
    func apply() {
        let locked = LockController.shared.isLocked
        lockView.isHidden = !locked
        if locked {
            lockView.refresh()
            if window.isKeyWindow, window.firstResponder === webView || window.firstResponder is WKWebView {
                lockView.focus(in: window)
            }
        }
        let attrs = Self.attributes(locked: locked, reveal: revealHeld && !locked)
        // Pencere öndeyken ve kilit açıkken "aktif"; aksi halde WhatsApp'a görünmez → bildirimler telefona.
        let active = (!locked && NSApp.isActive && window.isKeyWindow && !window.isMiniaturized && window.isVisible) || inCall
        if active != lastActive {
            lastActive = active
            webView.evaluateJavaScript(PrivacyCSS.setActive(active))
        }
        let state = "\(attrs)|\(Prefs.blurRadius)"
        guard state != lastState else { return }
        lastState = state
        webView.evaluateJavaScript(PrivacyCSS.update(attributes: attrs, blur: Prefs.blurRadius))
    }

    private var lastInCall = false

    fileprivate func pageReported(call: Bool) {
        pageInCall = call
        callStateChanged()
    }

    private func callStateChanged() {
        let now = inCall
        guard now != lastInCall else { return }
        lastInCall = now
        NSLog("HowsGoin: arama \(now ? "başladı" : "bitti")")
        LockController.shared.setInCall(now)
        apply()
    }

    func show() {
        apply()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        if LockController.shared.isLocked { lockView.focus(in: window) }
    }

    var isVisible: Bool { window.isVisible && !window.isMiniaturized }

    func reload() { webView.reload() }

    // MARK: - NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        apply()
        if LockController.shared.isLocked { lockView.focus(in: window) }
        LockController.shared.webActivated()
    }

    func windowDidResignKey(_ notification: Notification) {
        revealHeld = false
        apply()
        LockController.shared.webDeactivated()
    }

    func windowDidMiniaturize(_ notification: Notification) { apply() }
    func windowDidDeminiaturize(_ notification: Notification) { apply() }

    func windowWillClose(_ notification: Notification) {
        // Kapanırken "görünmez" gönderilsin (arama sürmüyorsa)
        lastActive = inCall
        webView.evaluateJavaScript(PrivacyCSS.setActive(inCall))
        // Pencere kapanınca Dock'tan çekil; WhatsApp Web arka planda bağlı kalır.
        DispatchQueue.main.async {
            if !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) }) {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    // MARK: - WKNavigationDelegate

    private static func isWhatsAppHost(_ url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return true } // about:blank, blob: vb.
        return host == "web.whatsapp.com" || host.hasSuffix(".whatsapp.com") || host.hasSuffix(".whatsapp.net")
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download); return }
        let url = action.request.url
        if action.targetFrame?.isMainFrame != false, let url, ["http", "https"].contains(url.scheme ?? ""),
           !Self.isWhatsAppHost(url) {
            NSWorkspace.shared.open(url) // mesajlardaki bağlantılar varsayılan tarayıcıda
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(response.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageInCall = false
        callStateChanged()
        lastState = ""
        lastActive = nil
        apply()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    // MARK: - WKDownloadDelegate

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String,
                  completionHandler: @escaping @MainActor (URL?) -> Void) {
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let name = (suggestedFilename as NSString).lastPathComponent
        var url = dir.appendingPathComponent(name.isEmpty ? "WhatsApp" : name)
        var n = 1
        let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        while FileManager.default.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent(ext.isEmpty ? "\(base) (\(n))" : "\(base) (\(n)).\(ext)")
            n += 1
        }
        completionHandler(url)
    }

    func downloadDidFinish(_ download: WKDownload) {
        NSSound(named: "Glass")?.play()
    }

    // MARK: - WKUIDelegate

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url, ["http", "https"].contains(url.scheme ?? "") { NSWorkspace.shared.open(url) }
        return nil
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        panel.beginSheetModal(for: window) { r in
            MainActor.assumeIsolated { completionHandler(r == .OK ? panel.urls : nil) }
        }
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void) {
        // Sesli mesaj / görüntülü arama yalnızca WhatsApp için
        decisionHandler(origin.host.hasSuffix("whatsapp.com") ? .grant : .deny)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void) {
        let a = NSAlert()
        a.messageText = message
        a.beginSheetModal(for: window) { _ in MainActor.assumeIsolated { completionHandler() } }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void) {
        let a = NSAlert()
        a.messageText = message
        a.addButton(withTitle: "Tamam")
        a.addButton(withTitle: "Vazgeç")
        a.beginSheetModal(for: window) { r in MainActor.assumeIsolated { completionHandler(r == .alertFirstButtonReturn) } }
    }
}

/// Sayfadan gelen arama durumu mesajları (yalnızca WhatsApp ana çerçevesinden).
/// WKUserContentController işleyiciyi güçlü tuttuğu için sahip zayıf referansla tutulur.
@MainActor
private final class MessageBridge: NSObject, WKScriptMessageHandler {
    weak var owner: WebWindowController?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, message.frameInfo.securityOrigin.host == "web.whatsapp.com",
              let body = message.body as? [String: Any], let call = body["call"] as? Bool else { return }
        owner?.pageReported(call: call)
    }
}

/// Kilitliyken klavye odağı ve kısayollar WhatsApp sayfasına gitmez.
final class GuardedWebView: WKWebView {
    override var acceptsFirstResponder: Bool {
        MainActor.assumeIsolated { !LockController.shared.isLocked } && super.acceptsFirstResponder
    }
    override func becomeFirstResponder() -> Bool {
        if MainActor.assumeIsolated({ LockController.shared.isLocked }) { return false }
        return super.becomeFirstResponder()
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if MainActor.assumeIsolated({ LockController.shared.isLocked }) { return false }
        return super.performKeyEquivalent(with: event)
    }
}

/// Web penceresinin içindeki kilit ekranı: sayfa CSS ile bulanık, üstte şifre/Touch ID kartı.
@MainActor
final class WebLockView: NSView {
    private let unlockView: UnlockView

    init(controller: LockController) {
        unlockView = UnlockView(controller: controller)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
        appearance = NSAppearance(named: .darkAqua)

        let card = NSVisualEffectView()
        card.material = .hudWindow
        card.blendingMode = .withinWindow
        card.state = .active
        card.wantsLayer = true
        card.layer?.cornerRadius = 18
        card.layer?.masksToBounds = true
        card.translatesAutoresizingMaskIntoConstraints = false
        unlockView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(unlockView)
        addSubview(card)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            unlockView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            unlockView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            unlockView.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
            unlockView.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // Kilitliyken alttaki sayfaya hiçbir tıklama/kaydırma geçmesin.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden else { return nil }
        return super.hitTest(point) ?? self
    }
    override func scrollWheel(with event: NSEvent) {}
    override func mouseDown(with event: NSEvent) {}

    func refresh() { unlockView.refresh() }
    func focus(in window: NSWindow) { unlockView.focus(in: window) }
}
