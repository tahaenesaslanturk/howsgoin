import AppKit

/// Kilit açıkken bir WhatsApp penceresinin üstündeki gizlilik katmanı.
/// Görünmez, tıklamaları geçiren bir "taşıyıcı" panel ve ona bağlı (child) küçük bulanıklık pencerelerinden oluşur;
/// alt pencereler z-sırasında taşıyıcıyla birlikte hareket eder.
@MainActor
final class PrivacyHost {
    let panel: NSPanel
    private var pool: [BlurWindow] = []

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    }

    /// - Parameter rects: ekran (Cocoa) koordinatlarında bulanıklaşacak alanlar.
    /// Taşıyıcı panelin seviyesi (LockController atar; okumak pencere sunucusuna gitmesin diye burada tutulur).
    var level: NSWindow.Level = .normal

    func update(_ rects: [NSRect]) {
        let radius = Prefs.blurRadius
        while pool.count < rects.count { pool.append(BlurWindow()) }
        for (i, w) in pool.enumerated() {
            if i < rects.count {
                let r = rects[i].integral
                if w.frame != r { w.setFrame(r, display: false) }
                if w.cachedLevel != level { w.level = level; w.cachedLevel = level }
                w.applyBlur(radius: radius) // ekrana gelmeden önce: içerik bir kare bile açıkta kalmasın
                if w.parent == nil { panel.addChildWindow(w, ordered: .above) }
            } else if w.parent != nil {
                panel.removeChildWindow(w)
                w.orderOut(nil)
            }
        }
    }

    func close() {
        for w in pool {
            panel.removeChildWindow(w)
            w.orderOut(nil)
            w.close()
        }
        pool.removeAll()
        panel.orderOut(nil)
        panel.close()
    }
}
