import Foundation

/// Kullanıcı ayarları (UserDefaults). SwiftUI tarafı aynı anahtarları @AppStorage ile kullanır.
enum Prefs {
    enum Key {
        // Kilit
        static let lockOnFocusLoss = "lockOnFocusLoss"
        static let focusLossDelay = "focusLossDelay"
        static let idleMinutes = "idleMinutes"
        static let lockOnSleep = "lockOnSleep"
        static let useTouchID = "useTouchID"
        static let autoTouchID = "autoTouchID"
        static let hideWhenLocked = "hideWhenLocked"
        static let dimAmount = "dimAmount"
        // Sohbet gizliliği (kilit açıkken)
        static let privacyBlur = "privacyBlur"
        static let blurMessages = "blurMessages"
        static let blurPreviews = "blurPreviews"
        static let blurNames = "blurNames"
        static let blurPhotos = "blurPhotos"
        static let blurComposer = "blurComposer"
        static let blurRadius = "blurRadius"
        static let revealOnHover = "revealOnHover"
        static let revealAllOnAppHover = "revealAllOnAppHover"
        static let revealWithControl = "revealWithControl"
    }

    private static var d: UserDefaults { .standard }

    static func register() {
        d.register(defaults: [
            Key.lockOnFocusLoss: true,
            Key.focusLossDelay: 10,
            Key.idleMinutes: 5,
            Key.lockOnSleep: true,
            Key.useTouchID: true,
            Key.autoTouchID: true,
            Key.hideWhenLocked: false,
            Key.dimAmount: 0.25,
            Key.privacyBlur: true,
            Key.blurMessages: true,
            Key.blurPreviews: true,
            Key.blurNames: true,
            Key.blurPhotos: true,
            Key.blurComposer: false,
            Key.blurRadius: 14.0,
            Key.revealOnHover: true,
            Key.revealAllOnAppHover: false,
            Key.revealWithControl: true,
        ])
    }

    static var lockOnFocusLoss: Bool { d.bool(forKey: Key.lockOnFocusLoss) }
    static var focusLossDelay: Int { d.integer(forKey: Key.focusLossDelay) }
    static var idleMinutes: Int { d.integer(forKey: Key.idleMinutes) }
    static var lockOnSleep: Bool { d.bool(forKey: Key.lockOnSleep) }
    static var useTouchID: Bool { d.bool(forKey: Key.useTouchID) }
    static var autoTouchID: Bool { d.bool(forKey: Key.autoTouchID) }
    static var hideWhenLocked: Bool { d.bool(forKey: Key.hideWhenLocked) }
    static var dimAmount: Double { d.double(forKey: Key.dimAmount) }

    static var privacyBlur: Bool {
        get { d.bool(forKey: Key.privacyBlur) }
        set { d.set(newValue, forKey: Key.privacyBlur) }
    }
    static var revealOnHover: Bool { d.bool(forKey: Key.revealOnHover) }
    static var revealAllOnAppHover: Bool { d.bool(forKey: Key.revealAllOnAppHover) }
    static var revealWithControl: Bool { d.bool(forKey: Key.revealWithControl) }
    static var blurRadius: Int { max(2, Int(d.double(forKey: Key.blurRadius).rounded())) }

    static func blurs(_ kind: BlurItem.Kind) -> Bool {
        switch kind {
        case .bubble: d.bool(forKey: Key.blurMessages)
        case .preview: d.bool(forKey: Key.blurPreviews)
        case .name: d.bool(forKey: Key.blurNames)
        case .photo: d.bool(forKey: Key.blurPhotos)
        case .header: d.bool(forKey: Key.blurNames) || d.bool(forKey: Key.blurPhotos)
        case .composer: d.bool(forKey: Key.blurComposer)
        }
    }
}
