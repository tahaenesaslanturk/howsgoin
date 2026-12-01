import AppKit

/// Pencere sunucusunun gerçek Gauss "arka plan bulanıklığı" (CSS backdrop-filter: blur gibi).
/// macOS'un (iTerm2 gibi uygulamaların da kullandığı) CGSSetWindowBackgroundBlurRadius çağrısı.
/// Bulunamazsa NSVisualEffectView'e düşülür. Ekran Kaydı izni gerektirmez.
enum Backdrop {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias SetBlurRadius = @convention(c) (Int32, Int, Int32) -> Int32

    private static let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
    private static let mainConnection: MainConnection? = {
        dlsym(rtldDefault, "CGSMainConnectionID").map { unsafeBitCast($0, to: MainConnection.self) }
    }()
    private static let setBlurRadius: SetBlurRadius? = {
        dlsym(rtldDefault, "CGSSetWindowBackgroundBlurRadius").map { unsafeBitCast($0, to: SetBlurRadius.self) }
    }()

    static var available: Bool { mainConnection != nil && setBlurRadius != nil }

    @discardableResult
    static func apply(to window: NSWindow, radius: Int) -> Bool {
        guard let mc = mainConnection, let set = setBlurRadius, window.windowNumber > 0 else { return false }
        return set(mc(), window.windowNumber, Int32(radius)) == 0
    }
}

/// Tek bir öğeyi (mesaj balonu, isim, fotoğraf…) bulanıklaştıran, tıklamaları geçiren küçük pencere.
@MainActor
final class BlurWindow: NSWindow {
    private var appliedRadius = -1
    /// `level` okuması pencere sunucusuna gider; atadığımız değeri burada tutarız.
    var cachedLevel: NSWindow.Level = .normal

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
                   styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        if Backdrop.available {
            // Neredeyse saydam zemin: bulanıklık alttaki içerikten gelir, renkler korunur.
            backgroundColor = NSColor(white: 0.5, alpha: 0.04)
        } else {
            backgroundColor = .clear
            let fx = NSVisualEffectView()
            fx.material = .hudWindow
            fx.blendingMode = .behindWindow
            fx.state = .active
            contentView = fx
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func applyBlur(radius: Int) {
        guard radius != appliedRadius, Backdrop.available else { return }
        if Backdrop.apply(to: self, radius: radius) { appliedRadius = radius }
    }
}
