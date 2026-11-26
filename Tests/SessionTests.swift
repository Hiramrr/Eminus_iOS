import XCTest
@testable import Eminus

private final class SessionHTTP: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    private static var reply = (status: 200, body: "[]", delay: UInt64(0))
    private static var authRequests = 0
    private var responseTask: Task<Void, Never>?

    static func respond(status: Int = 200, token: String = "", delay: UInt64 = 0) {
        lock.lock(); defer { lock.unlock() }
        reply = (status, "[{\"accessToken\":\"\(token)\",\"esEstudiante\":\"STUDENT\"}]", delay)
        authRequests = 0
    }
    static var count: Int { lock.lock(); defer { lock.unlock() }; return authRequests }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock()
        let reply = Self.reply
        let isAuth = request.url == EminusAuth.endpoint
        if isAuth { Self.authRequests += 1 }
        Self.lock.unlock()
        assert(isAuth, "La sesión solo usa el endpoint de autenticación")
        let body = reply.body
        responseTask = Task {
            do { try await Task.sleep(nanoseconds: isAuth ? reply.delay : 0) } catch { return }
            guard !Task.isCancelled else { return }
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: isAuth ? reply.status : 200,
                                                                httpVersion: nil, headerFields: [:])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { responseTask?.cancel() }
}

@MainActor
final class SessionTests: XCTestCase {
    private var vault: SessionVault!
    private var http: URLSession!
    private var previousMarker = false

    override func setUp() async throws {
        vault = SessionVault(service: "mx.hiram.EminusGlass.tests.\(UUID().uuidString)")
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SessionHTTP.self]
        http = URLSession(configuration: config)
        previousMarker = UserDefaults.standard.bool(forKey: "sessionVaultInstalled")
        UserDefaults.standard.set(true, forKey: "sessionVaultInstalled")
    }

    override func tearDown() async throws {
        vault.clear()
        vault.clearCredentials()
        http.invalidateAndCancel()
        UserDefaults.standard.set(previousMarker, forKey: "sessionVaultInstalled")
    }

    private func token(account: String = "one", lifetime: TimeInterval = 7200) -> String {
        let data = try! JSONSerialization.data(withJSONObject: ["sub": account, "exp": Date().addingTimeInterval(lifetime).timeIntervalSince1970])
        let body = data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "header.\(body).signature"
    }

    private func session(saved: String, credentials: Bool = true) -> EminusSession {
        vault.save(.init(token: saved, name: "Cuenta de prueba", email: "one@example.org"))
        if credentials { vault.saveCredentials(.init(user: "one", password: "fixture-password")) }
        return EminusSession(ephemeral: true, auth: EminusAuth(session: http), vault: vault)
    }

    func testRenewalsShareRequestAndPersistNewToken() async {
        let original = token(lifetime: 3600), replacement = token()
        SessionHTTP.respond(token: replacement, delay: 60_000_000)
        let session = session(saved: original)
        async let first = session.renew()
        async let second = session.renew()
        let result = await (first, second)
        XCTAssertTrue(result.0 && result.1)
        XCTAssertEqual(SessionHTTP.count, 1)
        XCTAssertEqual(session.token, replacement)
        XCTAssertEqual(vault.load()?.token, replacement)
        XCTAssertFalse(session.isRenewing)
        await session.logout()
        XCTAssertNil(vault.load())
        XCTAssertNil(vault.credentials())
    }

    func testRestoresExpiredAccountWhileRenewing() async {
        let expired = token(lifetime: -100), replacement = token()
        SessionHTTP.respond(token: replacement)
        let session = session(saved: expired)
        XCTAssertNil(session.token)
        XCTAssertEqual(session.restoringToken, expired)
        let renewed = await session.renew()
        XCTAssertTrue(renewed)
        XCTAssertEqual(session.token, replacement)
        XCTAssertNil(session.restoringToken)
        await session.logout()
    }

    func testInvalidCredentialsClearSavedPassword() async {
        SessionHTTP.respond(status: 401)
        let session = session(saved: token())
        let renewed = await session.renew()
        XCTAssertFalse(renewed)
        XCTAssertNil(session.token)
        XCTAssertFalse(session.keepsSession)
        XCTAssertNil(vault.credentials())
        XCTAssertNotNil(session.notice)
    }

    func testTransientFailureKeepsValidSession() async {
        let original = token()
        SessionHTTP.respond(status: 503)
        let session = session(saved: original)
        let renewed = await session.renew()
        XCTAssertFalse(renewed)
        XCTAssertEqual(session.token, original)
        XCTAssertTrue(session.keepsSession)
        XCTAssertNotNil(vault.credentials())
        await session.logout()
    }

    func testOfflineExpiryKeepsSavedAccount() async throws {
        // Vence sin conexión: la cuenta y los datos guardados siguen a la vista.
        let original = token(lifetime: EminusJWT.margin + 1.5)
        SessionHTTP.respond(status: 503)
        let session = session(saved: original)
        XCTAssertEqual(session.token, original)
        for _ in 0..<80 where session.restoringToken == nil { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertNil(session.token)
        XCTAssertEqual(session.restoringToken, original)
        XCTAssertFalse(session.isLoginMode)
        XCTAssertTrue(session.keepsSession)
        XCTAssertEqual(vault.load()?.token, original)
        XCTAssertNotNil(session.notice)
        SessionHTTP.respond(token: token())
        let renewed = await session.renew()
        XCTAssertTrue(renewed)
        XCTAssertNotNil(session.token)
        XCTAssertNil(session.restoringToken)
        await session.logout()
    }

    func testRejectedTokenRenewsOnce() async {
        let original = token(lifetime: 7000), replacement = token()
        SessionHTTP.respond(token: replacement)
        let session = session(saved: original)
        let first = await session.refreshedToken(rejectedToken: original)
        let second = await session.refreshedToken(rejectedToken: original)
        XCTAssertEqual(first, replacement)
        XCTAssertEqual(second, replacement)
        XCTAssertEqual(SessionHTTP.count, 1, "Dos consultas rechazadas comparten la renovación")
        await session.logout()
    }

    func testRenewalCannotSwitchAccounts() async {
        SessionHTTP.respond(token: token(account: "other"))
        let session = session(saved: token())
        let renewed = await session.renew()
        XCTAssertFalse(renewed)
        XCTAssertNil(session.token)
        XCTAssertNil(vault.credentials())
        XCTAssertFalse(session.keepsSession)
    }

    func testLogoutCancelsRenewal() async throws {
        SessionHTTP.respond(token: token(), delay: 200_000_000)
        let session = session(saved: token(lifetime: 3600))
        let renewal = Task { await session.renew() }
        for _ in 0..<100 {
            if SessionHTTP.count > 0 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(SessionHTTP.count, 1)
        await session.logout()
        let renewed = await renewal.value
        XCTAssertFalse(renewed)
        XCTAssertNil(session.token)
        XCTAssertNil(vault.credentials())
        XCTAssertFalse(session.isRenewing)
        XCTAssertTrue(session.isLoginMode)
    }

    func testReinstallClearsCredentialsAlongWithToken() {
        UserDefaults.standard.set(false, forKey: "sessionVaultInstalled")
        let session = session(saved: token())
        XCTAssertNil(session.token)
        XCTAssertNil(vault.load())
        XCTAssertNil(vault.credentials())
        XCTAssertFalse(session.keepsSession)
    }
}
