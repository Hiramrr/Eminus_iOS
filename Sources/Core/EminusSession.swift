import Foundation
import Observation

/// Sesión nativa. Solo usa la API de autenticación y el llavero del dispositivo.
@MainActor
@Observable
final class EminusSession {
    private(set) var token: String?
    private(set) var restoringToken: String?
    private(set) var displayName = ""
    private(set) var username = ""
    private(set) var email = ""
    private(set) var keepsSession = false
    private(set) var isRenewing = false
    private(set) var isSigningIn = false
    var notice: String?
    var destination: CampusDestination?
    var isPresented: Bool { destination != nil }
    var isLoginMode: Bool { token == nil && restoringToken == nil }

    @ObservationIgnored private let auth: EminusAuth
    @ObservationIgnored private let vault: SessionVault?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var expiryTask: Task<Void, Never>?
    @ObservationIgnored private var renewTask: Task<Bool, Never>?
    @ObservationIgnored private var expires: Date?
    private static let marker = "sessionVaultInstalled"
    static let renewBefore: TimeInterval = 300
    private static let expiredNotice = "Tu sesión venció. Vuelve a entrar a Eminus."
    private static let offlineNotice = "Sin conexión con Eminus. Se muestran los datos guardados."

    init(ephemeral: Bool = false, auth: EminusAuth = EminusAuth(), vault: SessionVault? = nil) {
        self.auth = auth
        self.vault = vault ?? (ephemeral ? nil : SessionVault())
        restore()
    }

    private func restore() {
        guard let vault else { return }
        guard UserDefaults.standard.bool(forKey: Self.marker) else {
            vault.clear()
            vault.clearCredentials()
            return
        }
        keepsSession = vault.credentials() != nil
        guard let saved = vault.load() else { return }
        displayName = saved.name
        email = saved.email
        if let jwt = EminusJWT(saved.token) {
            adopt(jwt)
        } else if keepsSession {
            restoringToken = saved.token
            Task { await renew() }
        } else {
            clearIdentity()
        }
    }

    func signIn(user: String, password: String, keepSession: Bool = true) async throws {
        invalidateTasks()
        let current = generation
        clearIdentity()
        vault?.clearCredentials()
        keepsSession = false
        destination = nil
        isSigningIn = true
        notice = nil
        defer { if current == generation { isSigningIn = false } }
        let grant = try await auth.signIn(user: user, password: password)
        try Task.checkCancellation()
        guard current == generation else { throw CancellationError() }
        if let vault {
            if keepSession { vault.saveCredentials(.init(user: user, password: password)) }
            else { vault.clearCredentials() }
            keepsSession = vault.credentials() != nil
        }
        adopt(grant.jwt)
    }

    func logout() async {
        invalidateTasks()
        clearIdentity()
        destination = nil
        vault?.clearCredentials()
        keepsSession = false
        isSigningIn = false
    }

    func requireLogin() {
        invalidateTasks()
        clearIdentity()
        destination = nil
        notice = Self.expiredNotice
    }

    private func invalidateTasks() {
        generation += 1
        renewTask?.cancel()
        renewTask = nil
        expiryTask?.cancel()
        expiryTask = nil
        isRenewing = false
    }

    private func clearIdentity() {
        expiryTask?.cancel()
        expiryTask = nil
        token = nil
        restoringToken = nil
        expires = nil
        displayName = ""
        email = ""
        username = ""
        vault?.clear()
    }

    private func adopt(_ jwt: EminusJWT) {
        token = jwt.raw
        expires = jwt.expires
        restoringToken = nil
        username = jwt.account
        vault?.save(.init(token: jwt.raw, name: displayName, email: email))
        if vault != nil { UserDefaults.standard.set(true, forKey: Self.marker) }
        scheduleExpiry(jwt)
    }

    @discardableResult
    func renew() async -> Bool {
        if let renewTask { return await renewTask.value }
        let current = generation
        let task = Task { await performRenew() }
        renewTask = task
        defer { if current == generation { renewTask = nil } }
        return await task.value
    }

    private func performRenew() async -> Bool {
        guard let vault, let credentials = vault.credentials() else { return false }
        let current = generation
        let previous = token ?? restoringToken
        isRenewing = true
        defer { if current == generation { isRenewing = false } }
        do {
            let grant = try await auth.signIn(user: credentials.user, password: credentials.password)
            guard current == generation, !Task.isCancelled else { return false }
            if let previous, let before = EminusAPI.account(in: previous), before != grant.jwt.account {
                vault.clearCredentials()
                keepsSession = false
                expire("Eminus devolvió otra cuenta. Vuelve a entrar.")
                return false
            }
            adopt(grant.jwt)
            notice = nil
            return true
        } catch EminusAuthError.invalidCredentials, EminusAuthError.passwordChangeRequired {
            guard current == generation else { return false }
            vault.clearCredentials()
            keepsSession = false
            expire("Tu contraseña de Eminus cambió. Vuelve a entrar.")
            return false
        } catch {
            guard current == generation, !Task.isCancelled else { return false }
            if let token, EminusJWT(token) == nil { suspend(token) }
            return false
        }
    }

    func renewIfNeeded() {
        guard keepsSession, !isSigningIn else { return }
        if restoringToken != nil || (expires.map { $0.timeIntervalSinceNow < Self.renewBefore } ?? false) {
            Task { await renew() }
        }
    }

    func refreshedToken(rejectedToken: String) async -> String? {
        // Otra consulta ya consiguió un token nuevo.
        if let token, token != rejectedToken { return token }
        if keepsSession, await renew(), let token, token != rejectedToken { return token }
        if !keepsSession { expire(Self.expiredNotice) }
        return nil
    }

    private func expire(_ text: String) {
        clearIdentity()
        destination = nil
        notice = text
    }

    /// El token venció y no se pudo pedir otro (sin red o Eminus caído). Con la
    /// contraseña guardada se conservan la cuenta y la caché; se reintenta al volver.
    private func suspend(_ raw: String) {
        expiryTask?.cancel()
        expiryTask = nil
        token = nil
        expires = nil
        restoringToken = raw
        notice = Self.offlineNotice
    }

    private func scheduleExpiry(_ jwt: EminusJWT) {
        expiryTask?.cancel()
        let current = generation
        let early = keepsSession ? Self.renewBefore : EminusJWT.margin
        let delay = max(1, jwt.expires.timeIntervalSinceNow - early)
        expiryTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, current == self.generation, self.token == jwt.raw else { return }
            if self.keepsSession {
                if await self.renew() { return }
                do { try await Task.sleep(for: .seconds(max(1, jwt.expires.timeIntervalSinceNow - EminusJWT.margin))) } catch { return }
                guard current == self.generation, self.token == jwt.raw else { return }
                if await self.renew() { return }
            }
            guard current == self.generation, self.token == jwt.raw else { return }
            if self.keepsSession { self.suspend(jwt.raw) } else { self.expire(Self.expiredNotice) }
        }
    }
}

enum CampusDestination: Identifiable {
    case page(String, CoursePage)
    case delivery(String)
    var id: String {
        switch self {
        case let .page(course, page): return course + ":" + page.rawValue
        case let .delivery(activity): return activity
        }
    }
}
