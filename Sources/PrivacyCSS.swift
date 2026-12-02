import Foundation

/// WhatsApp Web sayfa betiği ve gizlilik seçicileri. Kaynak `shared/web/` altında (Mac ve Windows ortak);
/// build.sh bunları uygulama paketine kopyalar. Bulanıklık sayfanın içinde öğelerin kendisine
/// (`filter: blur`) uygulanır, bu yüzden kaydırırken içerikle birlikte hareket eder.
enum PrivacyCSS {
    private static func resource(_ name: String, _ ext: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            NSLog("HowsGoin: \(name).\(ext) paket içinde bulunamadı")
            return ""
        }
        return text
    }

    private static let template = resource("bootstrap", "js")
    private static let selectors = resource("selectors", "json")

    /// Belge başında çalışan betik (stil, görünürlük yönetimi, `window.__wl`).
    static func bootstrap(attributes: String, blur: Int, active: Bool) -> String {
        template
            .replacingOccurrences(of: "__WL_SELECTORS__", with: selectors.isEmpty ? "{}" : selectors)
            .replacingOccurrences(of: "__WL_ATTRS__", with: jsonString(attributes))
            .replacingOccurrences(of: "__WL_BLUR__", with: String(blur))
            .replacingOccurrences(of: "__WL_ACTIVE__", with: active ? "true" : "false")
    }

    static func update(attributes: String, blur: Int) -> String {
        "window.__wl && window.__wl.set(\(jsonString(attributes)), \(blur));"
    }

    static func setActive(_ active: Bool) -> String {
        "window.__wl && window.__wl.setActive(\(active ? "true" : "false"));"
    }

    /// Hata ayıklama: her seçicinin kaç öğe yakaladığı (içerik okunmaz).
    static let countScript = "window.__wl ? window.__wl.count() : '{}'"

    private static func jsonString(_ s: String) -> String {
        let data = try! JSONSerialization.data(withJSONObject: [s], options: [])
        let str = String(data: data, encoding: .utf8)!
        return String(str.dropFirst().dropLast())
    }
}
