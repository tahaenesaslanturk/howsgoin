#if WHATSLOCK_DEBUG
import AppKit
import ApplicationServices

/// Yalnızca tanılama derlemesinde: WhatsApp erişilebilirlik ağacının YAPISINI dosyaya yazar.
/// Metin içerikleri (isimler, mesajlar) yazılmaz — yalnızca uzunlukları.
@MainActor
enum DebugDump {
    static func install() {
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.whatslock.debug.dump"), object: nil, queue: .main
        ) { n in
            let dir = n.object as? String ?? NSTemporaryDirectory()
            MainActor.assumeIsolated { dump(to: dir) }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.whatslock.debug.unlock"), object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { LockController.shared.unlock() } }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.whatslock.debug.state"), object: nil, queue: .main
        ) { n in
            let dir = n.object as? String ?? NSTemporaryDirectory()
            MainActor.assumeIsolated {
                try? LockController.shared.debugSummary().write(toFile: dir + "/state.txt", atomically: true, encoding: .utf8)
            }
        }
    }

    static func dump(to dir: String) {
        var out = "ax=\(Permissions.accessibility) screen=\(Permissions.screenRecording)\n"
        guard let wa = WhatsApp.find() else {
            try? (out + "WhatsApp çalışmıyor\n").write(toFile: dir + "/ax.txt", atomically: true, encoding: .utf8)
            return
        }
        let app = AXUIElementCreateApplication(wa.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 1.0)
        var count = 0
        func attr(_ e: AXUIElement, _ a: String) -> AnyObject? {
            var v: AnyObject?
            return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil
        }
        func frame(_ e: AXUIElement) -> CGRect? {
            guard let p = attr(e, kAXPositionAttribute), let s = attr(e, kAXSizeAttribute) else { return nil }
            var pt = CGPoint.zero, sz = CGSize.zero
            AXValueGetValue(p as! AXValue, .cgPoint, &pt)
            AXValueGetValue(s as! AXValue, .cgSize, &sz)
            return CGRect(origin: pt, size: sz)
        }
        func len(_ v: AnyObject?) -> String {
            if let s = v as? String { return s.isEmpty ? "" : "\(s.count)" }
            if let a = v as? NSAttributedString { return "a\(a.length)" }
            return v == nil ? "" : "?"
        }
        func walk(_ e: AXUIElement, _ depth: Int, _ origin: CGPoint) {
            guard depth < 40, count < 6000 else { return }
            count += 1
            let role = attr(e, kAXRoleAttribute) as? String ?? "?"
            let sub = attr(e, kAXSubroleAttribute) as? String ?? ""
            let ident = attr(e, kAXIdentifierAttribute) as? String ?? ""
            let actions: [String] = {
                var names: CFArray?
                AXUIElementCopyActionNames(e, &names)
                return (names as? [String] ?? []).filter { !$0.hasPrefix("AXScroll") }
            }()
            var line = String(repeating: " ", count: depth) + role
            if !sub.isEmpty { line += "/\(sub)" }
            if !ident.isEmpty { line += " id=\(ident)" }
            let d = len(attr(e, kAXDescriptionAttribute)), t = len(attr(e, kAXTitleAttribute)),
                v = len(attr(e, kAXValueAttribute)), h = len(attr(e, kAXHelpAttribute))
            if !d.isEmpty { line += " desc#\(d)" }
            if !t.isEmpty { line += " title#\(t)" }
            if !v.isEmpty { line += " val#\(v)" }
            if !h.isEmpty { line += " help#\(h)" }
            if let f = frame(e) {
                line += " [\(Int(f.minX - origin.x)),\(Int(f.minY - origin.y)) \(Int(f.width))x\(Int(f.height))]"
            }
            if !actions.isEmpty && actions != ["AXShowMenu"] { line += " act=\(actions.joined(separator: ","))" }
            out += line + "\n"
            let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? []
            for c in kids { walk(c, depth + 1, origin) }
        }
        for w in attr(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
            let o = frame(w)?.origin ?? .zero
            walk(w, 0, o)
        }
        out += "nodes=\(count)\n"
        try? out.write(toFile: dir + "/ax.txt", atomically: true, encoding: .utf8)
    }
}
#endif
