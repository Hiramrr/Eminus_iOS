// Pruebas del acceso nativo sin red real: un URLProtocol responde por Eminus.
// Las credenciales aquí son inventadas. Compilar y correr en la Mac:
//
//   swiftc -parse-as-library Sources/Core/EminusAuth.swift Sources/Core/NetworkQoS.swift Tests/AuthChecks.swift -o /tmp/eminus-glass-auth && /tmp/eminus-glass-auth

import CommonCrypto
import Foundation

final class MockAuth: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    private static var responder: (URLRequest) -> (Int, String, UInt64) = { _ in (500, "{}", 0) }
    private static var seen: [URLRequest] = []
    private var responseTask: Task<Void, Never>?

    static func respond(_ block: @escaping (URLRequest) -> (Int, String, UInt64)) {
        lock.lock(); defer { lock.unlock() }
        responder = block
        seen = []
    }
    static var requests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return seen }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var request = self.request
        // URLSession entrega el cuerpo como stream a los URLProtocol.
        if request.httpBody == nil, let stream = request.httpBodyStream {
            stream.open()
            var body = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                if read <= 0 { break }
                body.append(buffer, count: read)
            }
            stream.close()
            request.httpBody = body
        }
        Self.lock.lock()
        Self.seen.append(request)
        let reply = Self.responder(request)
        Self.lock.unlock()
        responseTask = Task {
            do { try await Task.sleep(nanoseconds: reply.2) } catch { return }
            guard !Task.isCancelled else { return }
            if reply.0 == 0 {
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
                return
            }
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: reply.0,
                                httpVersion: nil, headerFields: [:])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(reply.1.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { responseTask?.cancel() }
}

func check(_ ok: Bool, _ what: String) {
    if !ok {
        print("FALLA: \(what)")
        exit(1)
    }
}

/// Un JWT de mentiras, sin firma válida: sólo importa el payload.
func jwt(_ payload: [String: Any]) -> String {
    let body = try! JSONSerialization.data(withJSONObject: payload).base64EncodedString()
        .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    return "eyJhbGciOiJIUzI1NiJ9." + body + ".firma"
}

func json(_ value: Any) -> Data { try! JSONSerialization.data(withJSONObject: value) }
func text(_ value: Any) -> String { String(data: json(value), encoding: .utf8)! }

/// Descifra por un camino distinto al de `seal`, para cotejar el roundtrip.
func unseal(_ sealed: String, appKey: String) -> String? {
    guard let raw = Data(base64Encoded: sealed), raw.count >= 48 else { return nil }
    let salt = Data(raw.prefix(16)), iv = Data(raw.dropFirst(16).prefix(16)), cipher = Data(raw.dropFirst(32))
    var key = [UInt8](repeating: 0, count: kCCKeySizeAES256)
    let saltBytes = [UInt8](salt)
    guard CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), appKey, appKey.utf8.count, saltBytes, saltBytes.count,
                               CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), 100, &key, key.count) == kCCSuccess else { return nil }
    var out = [UInt8](repeating: 0, count: cipher.count + kCCBlockSizeAES128)
    var moved = 0
    let ivBytes = [UInt8](iv), cipherBytes = [UInt8](cipher)
    guard CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                  key, key.count, ivBytes, cipherBytes, cipherBytes.count, &out, out.count, &moved) == kCCSuccess else { return nil }
    return String(bytes: out.prefix(moved), encoding: .utf8)
}

func expectError(_ expected: EminusAuthError, _ what: String, _ body: () async throws -> Void) async {
    do {
        try await body()
        check(false, "\(what): debía fallar")
    } catch let error as EminusAuthError {
        check(error == expected, "\(what): se esperaba \(expected), llegó \(error)")
        check(!(error.errorDescription ?? "").isEmpty, "\(what): el error trae mensaje")
    } catch {
        check(false, "\(what): error inesperado \(error)")
    }
}

@main
struct AuthChecks {
    static func main() async throws {
        let fakePassword = "Secreto-123"
        let salt = Data((0..<16).map(UInt8.init)), iv = Data((16..<32).map(UInt8.init))

        // Cifrado: vector conocido calculado con PBKDF2 de Python y AES de OpenSSL.
        check(EminusAuth.seal(password: fakePassword, appKey: "llave-app", salt: salt, iv: iv)
              == "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh9oZfiMRxMgnOyLHb3eoy2D", "vector conocido")
        check(EminusAuth.seal(password: "  \(fakePassword)\n", appKey: "llave-app", salt: salt, iv: iv)
              == EminusAuth.seal(password: fakePassword, appKey: "llave-app", salt: salt, iv: iv), "recorta como el formulario")
        check(EminusAuth.seal(password: "", appKey: "llave-app", salt: salt, iv: iv)
              == "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh9h+dznOHSLqe0f5RqQpMq/", "vacía cifra sólo el relleno, como CryptoJS")
        check(EminusAuth.seal(password: fakePassword, appKey: "llave-app", salt: Data(count: 8), iv: iv) == nil, "sal corta se rechaza")
        check(EminusAuth.seal(password: fakePassword, appKey: "llave-app", salt: salt, iv: Data(count: 8)) == nil, "iv corto se rechaza")
        let random1 = EminusAuth.seal(password: fakePassword, appKey: "llave-app")!
        let random2 = EminusAuth.seal(password: fakePassword, appKey: "llave-app")!
        check(random1 != random2, "sal e iv al azar cambian la salida")
        check(Data(base64Encoded: random1)!.prefix(16) != Data(base64Encoded: random2)!.prefix(16), "la sal cambia")
        check(unseal(random1, appKey: "llave-app") == fakePassword, "lo al azar se descifra")
        check(unseal(random1, appKey: "otra") != fakePassword, "con otra llave no abre")
        check(!random1.contains(fakePassword), "lo cifrado no trae la contraseña")


        // Formas de respuesta.
        check(EminusAuth.accessToken(from: json(["accessToken": "T"])) == "T", "objeto directo")
        check(EminusAuth.accessToken(from: json([["accessToken": "VIEJO"], ["accessToken": "NUEVO"]])) == "NUEVO", "del arreglo el último")
        check(EminusAuth.accessToken(from: json(["contenido": ["accessToken": "C"]])) == "C", "envuelto en contenido")
        check(EminusAuth.accessToken(from: json([])) == nil, "arreglo vacío")
        check(EminusAuth.accessToken(from: json(["accessToken": ""])) == nil, "token vacío")
        check(EminusAuth.accessToken(from: Data("no json".utf8)) == nil, "ilegible")

        // Códigos de /auth.
        check(EminusAuth.authError(status: 200) == nil, "200 entra")
        check(EminusAuth.authError(status: 400) == .invalidCredentials, "400 es credencial mala")
        check(EminusAuth.authError(status: 401) == .invalidCredentials, "401 es credencial mala")
        check(EminusAuth.authError(status: 429) == .tooManyRequests, "429 es exceso de intentos")
        check(EminusAuth.authError(status: 503) == .server(503), "5xx es falla del servidor")

        // JWT.
        let future = Date().timeIntervalSince1970 + 3600
        let good = jwt(["exp": future, "nameid": "zs123"])
        check(EminusJWT(good)?.account == "zs123", "JWT vigente con cuenta")
        check(EminusJWT(jwt(["exp": 1e100])) == nil, "vencimiento fuera de rango se rechaza")
        check(EminusJWT("\"\(good)\"")?.raw == good, "quita comillas")
        do { _ = try EminusJWT.validated(jwt(["exp": 10])); check(false, "vencido debía fallar") } catch { check(error as? EminusAuthError == .expiredToken, "vencido") }
        do { _ = try EminusJWT.validated(jwt(["exp": Date().timeIntervalSince1970 + 10])); check(false, "casi vencido debía fallar") } catch { check(error as? EminusAuthError == .expiredToken, "dentro del margen cuenta como vencido") }
        for bad in ["", "a.b", "a.b.c", "a..c", jwt(["sin": "exp"]), "a.\(String(repeating: "x", count: 9000)).c", "a.b c.d"] {
            do { _ = try EminusJWT.validated(bad); check(false, "malformado debía fallar") } catch { check(error as? EminusAuthError == .invalidToken, "malformado: \(bad.prefix(12))") }
        }

        // Flujo completo contra un Eminus simulado.
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockAuth.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let auth = EminusAuth(session: session, appKey: "llave-app")
        func eminus(auth status: Int, _ body: String, delay: UInt64 = 0) {
            MockAuth.respond { request in
                check(request.url == EminusAuth.endpoint, "El acceso solo consulta /auth")
                return (status, body, delay)
            }
        }

        eminus(auth: 200, text([["accessToken": "viejo"], ["accessToken": good, "refreshToken": "R", "tokenExpiration": 3600, "esEstudiante": 1]]))
        let grant = try await auth.signIn(user: "  zs123 ", password: fakePassword)
        check(grant.token == good && grant.jwt.account == "zs123", "entra con el último registro")
        let requests = MockAuth.requests
        check(requests.count == 1 && requests[0].url == EminusAuth.endpoint, "Solo /auth, sin página ni scripts")
        let post = requests[0]
        check(post.httpMethod == "POST" && post.value(forHTTPHeaderField: "Content-Type") == "application/json", "POST JSON")
        let sent = try JSONSerialization.jsonObject(with: post.httpBody ?? Data()) as? [String: String] ?? [:]
        check(sent["username"] == "zs123", "usuario recortado")
        check(unseal(sent["password"] ?? "", appKey: "llave-app") == fakePassword, "contraseña cifrada con la llave del JS")
        check(!(String(data: post.httpBody ?? Data(), encoding: .utf8) ?? "").contains(fakePassword), "la contraseña no viaja en claro")

        eminus(auth: 200, text(["contenido": ["accessToken": good]]))
        _ = try await auth.signIn(user: "zs123", password: fakePassword)

        MockAuth.respond { _ in (200, "", 0) }
        await expectError(.missingCredentials, "sin usuario") { _ = try await auth.signIn(user: "  ", password: fakePassword) }
        await expectError(.missingCredentials, "sin contraseña") { _ = try await auth.signIn(user: "zs123", password: " \n") }
        check(MockAuth.requests.isEmpty, "sin credenciales no hay red")

        eminus(auth: 401, "{}")
        await expectError(.invalidCredentials, "401") { _ = try await auth.signIn(user: "zs123", password: fakePassword) }
        eminus(auth: 400, "{}")
        await expectError(.invalidCredentials, "400") { _ = try await auth.signIn(user: "zs123", password: fakePassword) }
        eminus(auth: 429, "{}")
        await expectError(.tooManyRequests, "429") { _ = try await auth.signIn(user: "zs123", password: fakePassword) }
        eminus(auth: 502, "{}")
        await expectError(.server(502), "502") { _ = try await auth.signIn(user: "zs123", password: fakePassword) }
        eminus(auth: 200, text(["mensaje": "sin token"]))
        await expectError(.invalidCredentials, "200 sin token") { _ = try await auth.signIn(user: "zs123", password: fakePassword) }
        eminus(auth: 200, text(["accessToken": good, "estadoUsuarioChecar": 2]))
        await expectError(.passwordChangeRequired, "cambio de contraseña") { _ = try await auth.signIn(user: "zs123", password: fakePassword) }
        eminus(auth: 200, text(["accessToken": jwt(["exp": 10])]))
        await expectError(.expiredToken, "token vencido") { _ = try await auth.signIn(user: "zs123", password: fakePassword) }
        eminus(auth: 200, text(["accessToken": "no.es.jwt!"]))
        await expectError(.invalidToken, "token malformado") { _ = try await auth.signIn(user: "zs123", password: fakePassword) }
        MockAuth.respond { _ in (0, "", 0) }
        await expectError(.network, "sin conexión") { _ = try await auth.signIn(user: "zs123", password: fakePassword) }

        // Cancelar mientras /auth responde: CancellationError, nunca un token.
        eminus(auth: 200, text(["accessToken": good]), delay: 2_000_000_000)
        let task = Task { try await auth.signIn(user: "zs123", password: fakePassword) }
        for _ in 0..<200 where !MockAuth.requests.contains(where: { $0.url?.path == "/eminusapi/api/auth" }) {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        task.cancel()
        do {
            _ = try await task.value
            check(false, "cancelado no debía entrar")
        } catch {
            check(error is CancellationError, "cancelar da CancellationError, llegó \(error)")
        }

        print("AuthChecks: todo bien")
    }
}
