import CommonCrypto
import Foundation
import Security

/// Şifre asla düz metin saklanmaz: PBKDF2-HMAC-SHA256 (310.000 tur, 16 bayt rastgele tuz)
/// ile türetilen özet, macOS Anahtar Zinciri'nde (yalnızca bu cihaz, kilit açıkken) tutulur.
enum PasswordStore {
    #if WHATSLOCK_TEST
    private static let service = "com.whatslock.test"
    #else
    private static let service = "com.whatslock.app" // eski ad; mevcut şifre kaydı korunsun diye değişmedi
    #endif
    private static let account = "master-password"
    private static let iterations = 310_000

    private struct Record: Codable {
        var v: Int
        var salt: Data
        var iter: Int
        var hash: Data
    }

    enum StoreError: Error { case random, derive, keychain(OSStatus) }

    static var hasPassword: Bool { load() != nil }

    static func set(_ password: String) throws {
        var salt = Data(count: 16)
        let rc = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        guard rc == errSecSuccess else { throw StoreError.random }
        let hash = try derive(password, salt: salt, iter: iterations)
        let data = try JSONEncoder().encode(Record(v: 1, salt: salt, iter: iterations, hash: hash))

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let update: [String: Any] = [kSecValueData as String: data]
        var status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            add[kSecAttrLabel as String] = "HowsGoin şifresi"
            status = SecItemAdd(add as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw StoreError.keychain(status) }
    }

    static func verify(_ password: String) -> Bool {
        guard let rec = load(), let candidate = try? derive(password, salt: rec.salt, iter: rec.iter),
              candidate.count == rec.hash.count else { return false }
        // Sabit zamanlı karşılaştırma
        var diff: UInt8 = 0
        for (a, b) in zip(candidate, rec.hash) { diff |= a ^ b }
        return diff == 0
    }

    private static func load() -> Record? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(Record.self, from: data)
    }

    private static func derive(_ password: String, salt: Data, iter: Int) throws -> Data {
        var key = Data(count: 32)
        let pw = Array(password.utf8)
        let rc = key.withUnsafeMutableBytes { keyPtr in
            salt.withUnsafeBytes { saltPtr in
                pw.withUnsafeBufferPointer { pwPtr in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        UnsafeRawPointer(pwPtr.baseAddress)?.assumingMemoryBound(to: CChar.self), pw.count,
                        saltPtr.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iter),
                        keyPtr.bindMemory(to: UInt8.self).baseAddress, 32)
                }
            }
        }
        guard rc == kCCSuccess else { throw StoreError.derive }
        return key
    }
}
