import AppKit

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
        static let blurChatList = "blurChatList"
        static let blurHeader = "blurHeader"
        static let blurMessages = "blurMessages"
        static let blurComposer = "blurComposer"
        static let revealOnHover = "revealOnHover"
        static let revealSize = "revealSize"
        static let revealWithControl = "revealWithControl"
        static let splitX = "splitX"
        static let headerHeight = "headerHeight"
        static let composerHeight = "composerHeight"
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
            Key.blurChatList: true,
            Key.blurHeader: true,
            Key.blurMessages: true,
            Key.blurComposer: false,
            Key.revealOnHover: true,
            Key.revealSize: 1,
            Key.revealWithControl: true,
            Key.splitX: 430.0,
            Key.headerHeight: 64.0,
            Key.composerHeight: 64.0,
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
    static var blurChatList: Bool { d.bool(forKey: Key.blurChatList) }
    static var blurHeader: Bool { d.bool(forKey: Key.blurHeader) }
    static var blurMessages: Bool { d.bool(forKey: Key.blurMessages) }
    static var blurComposer: Bool { d.bool(forKey: Key.blurComposer) }
    static var revealOnHover: Bool { d.bool(forKey: Key.revealOnHover) }
    static var revealWithControl: Bool { d.bool(forKey: Key.revealWithControl) }
    static var splitX: CGFloat { CGFloat(d.double(forKey: Key.splitX)) }
    static var headerHeight: CGFloat { CGFloat(d.double(forKey: Key.headerHeight)) }
    static var composerHeight: CGFloat { CGFloat(d.double(forKey: Key.composerHeight)) }

    /// Fareyle açılan alanın boyutu: küçük / orta / büyük
    static var revealSize: NSSize {
        switch d.integer(forKey: Key.revealSize) {
        case 0: NSSize(width: 360, height: 80)
        case 2: NSSize(width: 800, height: 220)
        default: NSSize(width: 560, height: 130)
        }
    }
}

/// WhatsApp penceresinin bulanıklaştırılabilir bölgeleri (pencereye göre yerel koordinatlar).
enum Region: CaseIterable {
    case chatList, header, messages, composer

    var title: String {
        switch self {
        case .chatList: "Sohbet listesi"
        case .header: "Sohbet başlığı"
        case .messages: "Mesajlar"
        case .composer: "Yazma alanı"
        }
    }

    var enabled: Bool {
        switch self {
        case .chatList: Prefs.blurChatList
        case .header: Prefs.blurHeader
        case .messages: Prefs.blurMessages
        case .composer: Prefs.blurComposer
        }
    }

    /// Pencere boyutuna göre bölge dikdörtgeni (sol-alt orijinli).
    func rect(in size: NSSize) -> NSRect {
        let split = min(max(Prefs.splitX, 0), size.width)
        let header = min(Prefs.headerHeight, size.height)
        let composer = min(Prefs.composerHeight, max(0, size.height - header))
        let rightW = size.width - split
        switch self {
        case .chatList: return NSRect(x: 0, y: 0, width: split, height: size.height)
        case .header: return NSRect(x: split, y: size.height - header, width: rightW, height: header)
        case .messages: return NSRect(x: split, y: composer, width: rightW, height: size.height - header - composer)
        case .composer: return NSRect(x: split, y: 0, width: rightW, height: composer)
        }
    }
}
