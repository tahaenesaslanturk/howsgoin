#if WHATSLOCK_DEBUG
import AppKit

/// Yalnızca tanılama derlemesinde: WhatsApp Web'de her gizlilik seçicisinin kaç öğe yakaladığını
/// dosyaya yazar. İçerik (mesaj, isim) okunmaz — yalnızca sayılar.
@MainActor
enum DebugDump {
    static var web: (() -> WebWindowController?)?

    static func install() {
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.whatslock.debug.webcount"), object: nil, queue: .main
        ) { n in
            let dir = n.object as? String ?? NSTemporaryDirectory()
            MainActor.assumeIsolated {
                guard let w = web?() else { return }
                w.webView.evaluateJavaScript(PrivacyCSS.countScript) { result, error in
                    let text = (result as? String) ?? "hata: \(String(describing: error))"
                    try? (text + "\nurl=\(w.webView.url?.host ?? "-") locked=\(LockController.shared.isLocked)\n")
                        .write(toFile: dir + "/webcount.txt", atomically: true, encoding: .utf8)
                }
            }
        }
        // Tanılama: verilen dosyadaki betiği çalıştırır, sonucu yanına yazar (yalnızca tanılama derlemesi).
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.whatslock.debug.js"), object: nil, queue: .main
        ) { n in
            guard let path = n.object as? String else { return }
            MainActor.assumeIsolated {
                guard let w = web?(), let js = try? String(contentsOfFile: path, encoding: .utf8) else { return }
                w.webView.evaluateJavaScript(js) { result, error in
                    let text = (result as? String) ?? "hata: \(String(describing: error))"
                    try? text.write(toFile: path + ".out", atomically: true, encoding: .utf8)
                }
            }
        }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.whatslock.debug.unlock"), object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { LockController.shared.unlock() } }
    }
}
#endif
