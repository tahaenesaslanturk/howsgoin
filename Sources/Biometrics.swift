import Foundation
import LocalAuthentication

enum Biometrics {
    static var available: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    /// Yalnızca Touch ID (Mac şifresine düşme seçeneği gizli — yedek yol WhatsLock şifresidir).
    static func touchID(reason: String, completion: @escaping @MainActor (Bool) -> Void) {
        let ctx = LAContext()
        ctx.localizedFallbackTitle = ""
        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { ok, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(ok) } }
        }
    }

    /// Mac sahibi doğrulaması: Touch ID veya macOS oturum şifresi.
    /// Şifre ilk kez belirlenirken ve "Şifremi unuttum" akışında kullanılır.
    static func macOwner(reason: String, completion: @escaping @MainActor (Bool) -> Void) {
        let ctx = LAContext()
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(ok) } }
        }
    }
}
