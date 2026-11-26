import Foundation
import Security

/// Copia de la sesión en el llavero, para que la app abra con datos sin
/// esperar a que cargue la página de Eminus. Guarda el token y el nombre que
/// devuelve la API. Con «Mantener sesión iniciada»
/// guarda también usuario y contraseña, sólo en este dispositivo, para pedir
/// un token nuevo antes de que venza el actual (Eminus los da por 2 horas).
struct SessionVault {
    struct Saved: Codable, Equatable {
        var token: String
        var name: String
        var email: String
    }

    struct Credentials: Codable, Equatable {
        var user: String
        var password: String
    }

    var service = "mx.hiram.EminusGlass.session"

    func load() -> Saved? { read("eminus") }
    func save(_ saved: Saved) { write(saved, account: "eminus") }
    func clear() { SecItemDelete(query("eminus") as CFDictionary) }

    func credentials() -> Credentials? { read("credentials") }
    func saveCredentials(_ credentials: Credentials) { write(credentials, account: "credentials") }
    func clearCredentials() { SecItemDelete(query("credentials") as CFDictionary) }

    private func read<Value: Decodable>(_ account: String) -> Value? {
        var query = query(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func write<Value: Encodable>(_ value: Value, account: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        // Tras el primer desbloqueo: la renovación puede ocurrir con la pantalla bloqueada.
        let attributes: [String: Any] = [kSecValueData as String: data,
                                         kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let base = query(account)
        if SecItemUpdate(base as CFDictionary, attributes as CFDictionary) == errSecItemNotFound {
            SecItemAdd(base.merging(attributes) { $1 } as CFDictionary, nil)
        }
    }

    private func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}
