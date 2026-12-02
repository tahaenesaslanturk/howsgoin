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
