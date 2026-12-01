import AppKit
import CoreGraphics

struct WAWindow {
    let id: CGWindowID
    /// Cocoa koordinatlarında (sol-alt köşe orijinli) çerçeve
    let frame: NSRect
}

enum WhatsApp {
    /// Yeni yerel uygulama (net.whatsapp.WhatsApp) ve eski Electron sürümü (desktop.WhatsApp)
    static let bundleIDs: Set<String> = ["net.whatsapp.WhatsApp", "desktop.WhatsApp", "net.whatsapp.WhatsApp.beta"]

    static func isWhatsApp(_ app: NSRunningApplication?) -> Bool {
        guard let id = app?.bundleIdentifier else { return false }
        return bundleIDs.contains(id)
    }

    static func find() -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { isWhatsApp($0) && !$0.isTerminated }
    }
}

/// Ekrandaki pencerelerin önden arkaya sıralı anlık görüntüsü.
/// Pencere çerçeveleri için Ekran Kaydı izni gerekmez.
struct WindowSnapshot {
    private struct Entry { let id: CGWindowID; let pid: pid_t; let layer: Int; let alpha: Double; let bounds: CGRect }
    private let entries: [Entry]

    static func take() -> WindowSnapshot {
        let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let entries: [Entry] = raw.compactMap { info in
            guard let id = info[kCGWindowNumber as String] as? CGWindowID,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let bd = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bd as CFDictionary) else { return nil }
            return Entry(id: id, pid: pid,
                         layer: info[kCGWindowLayer as String] as? Int ?? 0,
                         alpha: info[kCGWindowAlpha as String] as? Double ?? 1,
                         bounds: rect)
        }
        return WindowSnapshot(entries: entries)
    }

    func windows(of pid: pid_t) -> [WAWindow] {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return entries.compactMap { e in
            guard e.pid == pid, e.layer == 0, e.alpha > 0.01, e.bounds.width >= 80, e.bounds.height >= 80 else { return nil }
            let f = NSRect(x: e.bounds.minX, y: primaryHeight - e.bounds.maxY, width: e.bounds.width, height: e.bounds.height)
            return WAWindow(id: e.id, frame: f)
        }
    }

    /// `overlay`, `target`'ın hemen önünde mi? (Aralarında başka normal seviye pencere yoksa evet.)
    func isDirectly(_ overlay: Int, above target: CGWindowID) -> Bool {
        guard let io = entries.firstIndex(where: { $0.id == CGWindowID(overlay) }),
              let it = entries.firstIndex(where: { $0.id == target }), io < it else { return false }
        return !entries[(io + 1)..<it].contains { $0.layer == 0 && $0.alpha > 0.01 }
    }
}
