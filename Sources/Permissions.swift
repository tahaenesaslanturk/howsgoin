import ApplicationServices
import CoreGraphics

/// Öğe bazlı bulanıklık için gereken izinler.
/// - Erişilebilirlik: WhatsApp'taki mesaj balonlarının, isimlerin, fotoğrafların konumunu okumak.
/// - Ekran Kaydı: WhatsApp penceresinin görüntüsünü alıp gerçek Gauss bulanıklığı uygulamak.
enum Permissions {
    static var accessibility: Bool { AXIsProcessTrusted() }

    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static var screenRecording: Bool { CGPreflightScreenCaptureAccess() }

    static func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
    }
}
