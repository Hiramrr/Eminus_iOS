import CryptoKit
import Foundation
import Observation

/// Horario, credencial y trayectoria escolar de MiUV para la cuenta activa.
/// Entra con el usuario y la contraseña que «Mantener sesión iniciada» guarda en el
/// llavero. Sin ellos, la vista los pide y sólo se conservan en memoria.
@MainActor
@Observable
final class MiUVStore {
    let isSample: Bool
    private(set) var snapshot: MiUVSnapshot?
    private(set) var loading = false
    private(set) var error: String?
    /// No hay contraseña guardada o MiUV rechazó la de Eminus.
    private(set) var needsPassword = false

    @ObservationIgnored private var account = ""
    @ObservationIgnored private var typed: SessionVault.Credentials?
    /// «Usar otra cuenta»: no vuelve a probar la contraseña de Eminus del llavero.
    @ObservationIgnored private var skipsVault = false
    @ObservationIgnored private var generation = 0
    @ObservationIgnored var vault: SessionVault? = SessionVault()
    @ObservationIgnored var makeClient: () -> MiUVClient = { MiUVClient() }
    @ObservationIgnored var directory: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("miuv", isDirectory: true)
    /// MiUV cambia poco durante el día.
    static let staleAfter: TimeInterval = 6 * 3600

    /// `signedOut` muestra la pantalla de bienvenida en el modo de ejemplo.
    init(sample: Bool = false, signedOut: Bool = false) {
        isSample = sample
        if sample { snapshot = signedOut ? nil : .sample }
        needsPassword = sample && signedOut
    }

    func connect(account identity: String) {
        guard !isSample, identity != account else { return }
        generation += 1
        account = identity
        typed = nil
        skipsVault = false
        loading = false
        error = nil
        needsPassword = false
        snapshot = load()
    }

    /// Cierre de sesión: borra la copia en disco.
    func forget() {
        guard !isSample else { return }
        connect(account: "")
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    /// Vuelve a pedir usuario y contraseña. Los datos guardados se siguen mostrando.
    func switchAccount() {
        generation += 1
        typed = nil
        skipsVault = true
        loading = false
        error = nil
        needsPassword = true
    }

    func refreshIfStale() async {
        guard !isSample, !loading, !needsPassword else { return }
        if let updated = snapshot?.updated, updated.timeIntervalSinceNow > -Self.staleAfter { return }
        await refresh()
    }

    func refresh(user: String? = nil, password: String? = nil) async {
        if isSample {
            // En el modo de ejemplo, entrar con cualquier dato muestra el ejemplo.
            if user != nil, password != nil { snapshot = .sample; needsPassword = false }
            return
        }
        guard !account.isEmpty, !loading else { return }
        if let user, let password { typed = .init(user: user, password: password) }
        guard let credentials = typed ?? (skipsVault ? nil : vault?.credentials()) else {
            needsPassword = true
            return
        }
        let current = generation
        loading = true
        error = nil
        defer { if current == generation { loading = false } }
        do {
            let client = makeClient()
            try await client.signIn(user: credentials.user, password: credentials.password)
            let fresh = try await client.load()
            guard current == generation else { return }
            snapshot = fresh
            needsPassword = false
            skipsVault = false
            save(fresh)
        } catch MiUVError.invalidCredentials {
            guard current == generation else { return }
            typed = nil
            needsPassword = true
            error = MiUVError.invalidCredentials.errorDescription
        } catch {
            guard current == generation else { return }
            self.error = (error as? MiUVError)?.errorDescription ?? "No se pudo consultar MiUV. Revisa tu conexión."
        }
    }

    private var file: URL? {
        guard !account.isEmpty else { return nil }
        let name = SHA256.hash(data: Data(account.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        return directory?.appendingPathComponent(name + ".json")
    }

    private func load() -> MiUVSnapshot? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(MiUVSnapshot.self, from: data)
    }

    private func save(_ snapshot: MiUVSnapshot) {
        guard let file, let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

extension MiUVSnapshot {
    static let sample: MiUVSnapshot = {
        let room = { (day: Int, time: String, building: String, room: String) in
            MiUVSession(weekday: day, time: time, building: building, room: room, teacher: "ANA LÓPEZ RUIZ", email: "alopez@uv.mx")
        }
        return MiUVSnapshot(
            card: MiUVCard(name: "Alex Ejemplo Pérez", program: "Ingeniería de Software", campus: "Xalapa",
                           enrollment: "S00000000", validity: "AGO-ENE 2027"),
            classes: [
                MiUVClass(name: "INTERNET DE LAS COSAS", nrc: "10001", credits: "8", modality: "Presencial", situation: "ORDINARIO",
                          sessions: (1...5).map { room($0, "11:00-12:59", "FEI", "F102") }),
                MiUVClass(name: "CIENCIA DE DATOS", nrc: "10002", credits: "6", modality: "Presencial", situation: "ORDINARIO",
                          sessions: (1...5).map { room($0, "09:00-10:59", "ECONEX", "AULA 105") }),
            ],
            progress: MiUVProgress(total: 360, earned: 292, remaining: 68, areas: [
                .init(name: "Área de formación básica general", required: 20, earned: 20, percent: 100),
                .init(name: "Área de formación disciplinaria", required: 213, earned: 197, percent: 92),
                .init(name: "Área de formación terminal", required: 52, earned: 0, percent: 0),
            ]),
            periods: [
                MiUVPeriod(id: "202651", name: "FEBRERO - JULIO 2026", grades: [
                    MiUVGrade(course: "49104-CIBERSEGURIDAD APLICADA", grade: "10", status: "", inKardex: true,
                              date: "22/06/2026", attempt: "PRIMERA", exam: "ORDINARIO", credits: "9"),
                    MiUVGrade(course: "48913-DESARROLLO MOVIL", grade: "9", status: "", inKardex: true,
                              date: "17/06/2026", attempt: "PRIMERA", exam: "ORDINARIO", credits: "8"),
                ]),
            ],
            exams: [MiUVExam(nrc: "10001", course: "INTERNET DE LAS COSAS", teacher: "ANA LÓPEZ RUIZ", ordinary: "11/12/2026",
                             ordinaryTime: "", extraordinary: "", title: "", building: "", room: "")])
    }()
}
