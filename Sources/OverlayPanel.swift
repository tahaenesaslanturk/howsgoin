import AppKit

/// WhatsApp penceresinin tam üstüne oturan bulanık kilit paneli.
/// `.nonactivatingPanel`: tıklanınca WhatsApp'ın aktifliğini bozmadan klavye odağını alabilir.
@MainActor
final class OverlayPanel: NSPanel {
    let unlockView: UnlockView
    private let dimView = NSView()
    private var card: NSView?
    private var appliedDim: Double = -1
    private var backdropApplied = false
    private static let lockRadius = 48

    init(controller: LockController) {
        unlockView = UnlockView(controller: controller)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false
        isFloatingPanel = false
        level = .normal
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        appearance = NSAppearance(named: .darkAqua)

        let root = NSView()
        root.wantsLayer = true
        root.layer?.cornerRadius = 12
        root.layer?.masksToBounds = true

        let blur = NSVisualEffectView()
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.autoresizingMask = [.width, .height]

        dimView.wantsLayer = true
        dimView.autoresizingMask = [.width, .height]

        if Backdrop.available {
            backgroundColor = NSColor(white: 0.5, alpha: 0.04) // bulanıklık pencere sunucusundan gelir
        } else {
            root.addSubview(blur)
        }
        root.addSubview(dimView)

        // Formun arkasında okunaklılık için koyu, yuvarlak köşeli kart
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
        root.addSubview(card)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: root.centerYAnchor),
            unlockView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            unlockView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            unlockView.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
            unlockView.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24),
        ])
        self.card = card
        contentView = root
        blur.frame = root.bounds
        dimView.frame = root.bounds
        applyAppearance()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func applyAppearance() {
        if !backdropApplied, Backdrop.available {
            backdropApplied = Backdrop.apply(to: self, radius: Self.lockRadius)
        }
        card?.isHidden = unlockView.isCompact
        let dim = Prefs.dimAmount
        guard dim != appliedDim else { return }
        appliedDim = dim
        dimView.layer?.backgroundColor = NSColor.black.withAlphaComponent(dim).cgColor
    }

    func focusField() {
        makeKeyAndOrderFront(nil)
        unlockView.focus(in: self)
    }
}

@MainActor
final class UnlockView: NSView {
    private weak var controller: LockController?
    private let stack = NSStackView()
    private let icon = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "WhatsApp kilitli")
    private let subtitle = NSTextField(labelWithString: "Devam etmek için şifrenizi girin")
    let field = NSSecureTextField()
    private let unlockButton = NSButton()
    private let touchButton = NSButton()
    private let setupButton = NSButton()
    private let forgotButton = NSButton()
    private let errorLabel = NSTextField(labelWithString: "")
    private var compact = false
    var isCompact: Bool { compact }

    init(controller: LockController) {
        self.controller = controller
        super.init(frame: .zero)

        // Uygulama simgesi (yoksa kilit sembolü)
        if let appIcon = NSImage(named: "AppIcon") {
            icon.image = appIcon
            icon.imageScaling = .scaleProportionallyUpOrDown
            icon.widthAnchor.constraint(equalToConstant: 76).isActive = true
            icon.heightAnchor.constraint(equalToConstant: 76).isActive = true
        } else {
            icon.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: "Kilitli")
            icon.symbolConfiguration = .init(pointSize: 40, weight: .semibold)
            icon.contentTintColor = .white
        }

        titleLabel.font = .systemFont(ofSize: 22, weight: .semibold)
        titleLabel.textColor = .white
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = NSColor.white.withAlphaComponent(0.75)

        field.placeholderString = "Şifre"
        field.bezelStyle = .roundedBezel
        field.target = self
        field.action = #selector(submit)
        field.widthAnchor.constraint(equalToConstant: 240).isActive = true

        unlockButton.title = "Kilidi Aç"
        unlockButton.bezelStyle = .rounded
        unlockButton.target = self
        unlockButton.action = #selector(submit)

        touchButton.title = "Touch ID"
        touchButton.image = NSImage(systemSymbolName: "touchid", accessibilityDescription: nil)
        touchButton.imagePosition = .imageLeading
        touchButton.bezelStyle = .rounded
        touchButton.target = self
        touchButton.action = #selector(useTouchID)

        setupButton.title = "Şifre Belirle…"
        setupButton.bezelStyle = .rounded
        setupButton.target = self
        setupButton.action = #selector(setupPassword)

        forgotButton.title = "Şifremi unuttum"
        forgotButton.isBordered = false
        forgotButton.contentTintColor = NSColor.white.withAlphaComponent(0.6)
        forgotButton.font = .systemFont(ofSize: 11)
        forgotButton.target = self
        forgotButton.action = #selector(forgot)

        errorLabel.textColor = NSColor(red: 1, green: 0.45, blue: 0.45, alpha: 1)
        errorLabel.font = .systemFont(ofSize: 12, weight: .medium)
        errorLabel.isHidden = true

        let buttons = NSStackView(views: [touchButton, unlockButton, setupButton])
        buttons.orientation = .horizontal
        buttons.spacing = 10

        stack.setViews([icon, titleLabel, subtitle, field, buttons, errorLabel, forgotButton], in: .center)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.setCustomSpacing(18, after: icon)
        stack.setCustomSpacing(4, after: titleLabel)
        stack.setCustomSpacing(16, after: subtitle)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.wantsLayer = true
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        refresh()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Küçük pencerelerde yalnızca kilit simgesi gösterilir.
    func setCompact(_ value: Bool) {
        guard value != compact else { return }
        compact = value
        refresh()
    }

    func refresh() {
        let hasPassword = PasswordStore.hasPassword
        let showTouch = hasPassword && Prefs.useTouchID && Biometrics.available
        for v in [titleLabel, subtitle, forgotButton] as [NSView] { v.isHidden = compact }
        field.isHidden = compact || !hasPassword
        unlockButton.isHidden = compact || !hasPassword
        touchButton.isHidden = compact || !showTouch
        setupButton.isHidden = compact || hasPassword
        forgotButton.isHidden = compact || !hasPassword
        if compact { errorLabel.isHidden = true }
        subtitle.stringValue = hasPassword ? "Devam etmek için şifrenizi girin" : "Önce bir WhatsLock şifresi belirleyin"
    }

    func focus(in window: NSWindow) {
        refresh()
        guard !field.isHidden else { return }
        window.makeFirstResponder(field)
    }

    func showError(_ text: String) {
        errorLabel.stringValue = text
        errorLabel.isHidden = compact
        shake()
    }

    @objc private func submit() {
        guard let controller else { return }
        let pw = field.stringValue
        field.stringValue = ""
        guard !pw.isEmpty else { return }
        switch controller.unlock(withPassword: pw) {
        case .success:
            errorLabel.isHidden = true
        case .wrong(let remaining):
            showError(remaining > 0 ? "Hatalı şifre (\(remaining) deneme hakkı kaldı)" : "Hatalı şifre")
        case .lockedOut(let seconds):
            showError("Çok fazla hatalı deneme. \(Int(seconds.rounded(.up))) sn bekleyin.")
        case .noPassword:
            refresh()
        }
    }

    @objc private func useTouchID() { controller?.unlockWithTouchID() }
    @objc private func forgot() { controller?.forgotPassword() }
    @objc private func setupPassword() { controller?.onNeedsPasswordWindow?(.create) }

    private func shake() {
        guard let layer = stack.layer else { return }
        let a = CAKeyframeAnimation(keyPath: "transform.translation.x")
        a.values = [0, -10, 10, -8, 8, -4, 4, 0]
        a.duration = 0.4
        layer.add(a, forKey: "shake")
    }
}
