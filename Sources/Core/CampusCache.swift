import CryptoKit
import Foundation

/// Última consulta de cada cuenta en disco, para mostrarla al abrir mientras
/// llega la nueva. El archivo se nombra con un hash de la cuenta y queda
/// cifrado por iOS hasta el primer desbloqueo.
struct CampusCache {
    private static let io = DispatchQueue(label: "mx.hiram.EminusGlass.cache", qos: .utility)
    struct Snapshot: Codable {
        var courses: [Course]
        var activities: [Activity]
        var ready: Set<String>
        var archived: Set<String>
        var updated: Date?
        var profile: EminusProfile? = nil
        var photo: Data? = nil
        /// Última consulta de las actividades de cursos anteriores.
        var pastUpdated: Date? = nil
    }

    var directory: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("campus", isDirectory: true)

    func load(account: String) -> Snapshot? {
        guard let url = url(for: account) else { return nil }
        return Self.io.sync {
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(Snapshot.self, from: data)
        }
    }

    func save(_ snapshot: Snapshot, account: String) {
        guard let url = url(for: account) else { return }
        Self.io.async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    func removeAll() {
        guard let directory else { return }
        // Espera las escrituras anteriores antes de borrar la cuenta.
        Self.io.sync { try? FileManager.default.removeItem(at: directory) }
    }

    private func url(for account: String) -> URL? {
        guard !account.isEmpty else { return nil }
        let name = SHA256.hash(data: Data(account.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        return directory?.appendingPathComponent(name + ".json")
    }
}
