import CommonCrypto
import Foundation
import Security

/// Lo que puede fallar al entrar. Los mensajes se muestran tal cual y nunca
/// llevan el usuario, la contraseña ni el token.
enum EminusAuthError: Error, LocalizedError, Equatable, Sendable {
    case missingCredentials
    case invalidCredentials
    case tooManyRequests
    case passwordChangeRequired
    case invalidToken
    case expiredToken
    case encryption
    case network
    case server(Int)

    var errorDescription: String? {
        switch self {
        case .missingCredentials: return "Escribe tu usuario y tu contraseña."
        case .invalidCredentials: return "Usuario o contraseña incorrectos. Revísalos e inténtalo de nuevo."
        case .tooManyRequests: return "Eminus recibió demasiados intentos. Espera unos minutos y vuelve a intentarlo."
        case .passwordChangeRequired: return "Eminus pide cambiar tu contraseña. Cámbiala en el portal de la UV y vuelve a entrar."
        case .invalidToken: return "Eminus respondió con una sesión que no se puede leer. Inténtalo de nuevo."
        case .expiredToken: return "Eminus entregó una sesión ya vencida. Inténtalo de nuevo."
        case .encryption: return "No se pudo preparar el acceso de Eminus. Inténtalo más tarde."
        case .network: return "No se pudo conectar con Eminus. Revisa tu conexión e inténtalo de nuevo."
        case .server(let status): return "Eminus no respondió bien (HTTP \(status)). Inténtalo más tarde."
        }
    }
}

/// Token devuelto por la API nativa de autenticación.
struct EminusAuthGrant: Sendable {
    let jwt: EminusJWT
    var token: String { jwt.raw }
}

struct EminusAuth: Sendable {
    static let endpoint = URL(string: "https://eminus.uv.mx/eminusapi/api/auth")!
    // Clave pública del protocolo de Eminus, verificada el 23 de octubre de 2026.
    static let publicAppKey = "ow7dxys8glfor9tnc2ansdfo1etkgjcv"

    /// Sin caché, cookies ni credenciales en disco.
    static let defaultSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    let session: URLSession
    let appKey: String

    init(session: URLSession = EminusAuth.defaultSession, appKey: String = EminusAuth.publicAppKey) {
        self.session = session
        self.appKey = appKey
    }

    func signIn(user: String, password: String) async throws -> EminusAuthGrant {
        // El formulario recorta ambos campos antes de mandarlos.
        let user = user.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !user.isEmpty, !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EminusAuthError.missingCredentials
        }
        try Task.checkCancellation()
        guard let sealed = Self.seal(password: password, appKey: appKey) else { throw EminusAuthError.encryption }

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        request.httpBody = try JSONSerialization.data(withJSONObject: ["username": user, "password": sealed])
        let (data, http) = try await load(request)
        if let error = Self.authError(status: http.statusCode) { throw error }
        return try Self.grant(from: data)
    }

    // MARK: red

    private func load(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        var request = request
        request.applyTaskQoS()
        do {
            let (data, response) = try await session.data(for: request)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse else { throw EminusAuthError.network }
            return (data, http)
        } catch let error as EminusAuthError {
            throw error
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled { throw CancellationError() }
            throw EminusAuthError.network
        }
    }

    // MARK: respuestas

    /// 429 es exceso de intentos, no una contraseña mala.
    static func authError(status: Int) -> EminusAuthError? {
        switch status {
        case 200..<300: return nil
        case 429: return .tooManyRequests
        case 400...499: return .invalidCredentials
        default: return .server(status)
        }
    }

    /// El registro de acceso: de un arreglo toma el último (como `pop()` del
    /// frontend) y acepta además la envoltura `contenido`.
    static func record(from json: Any) -> [String: Any]? {
        var value = json
        if let rows = json as? [Any] { value = rows.last ?? NSNull() }
        if let dict = value as? [String: Any], let inner = dict["contenido"] as? [String: Any] { value = inner }
        return value as? [String: Any]
    }

    static func accessToken(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data), let record = record(from: json),
              let token = record["accessToken"] as? String, !token.isEmpty else { return nil }
        return token
    }

    static func grant(from data: Data) throws -> EminusAuthGrant {
        guard let json = try? JSONSerialization.jsonObject(with: data), let record = record(from: json),
              let raw = record["accessToken"] as? String, !raw.isEmpty else { throw EminusAuthError.invalidCredentials }
        // El formulario abre el aviso de cambio de contraseña y cierra la sesión.
        if EminusAuth.state(record["estadoUsuarioChecar"]) == "2" { throw EminusAuthError.passwordChangeRequired }
        let jwt = try EminusJWT.validated(raw)
        return EminusAuthGrant(jwt: jwt)
    }

    private static func state(_ value: Any?) -> String {
        if let value = value as? String { return value }
        return (value as? NSNumber)?.stringValue ?? ""
    }

    // MARK: cifrado de la contraseña

    /// Cifra como el formulario: base64(sal ‖ iv ‖ AES-256-CBC con PKCS7), con
    /// la llave derivada por PBKDF2-HMAC-SHA1 de 100 vueltas. Sal e iv nuevos
    /// en cada llamada.
    static func seal(password: String, appKey: String) -> String? {
        var random = Data(count: 32)
        let status = random.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, 32, base)
        }
        guard status == errSecSuccess else { return nil }
        return seal(password: password, appKey: appKey, salt: random.prefix(16), iv: random.suffix(16))
    }

    /// Núcleo determinista: con la misma sal e iv da la misma salida.
    static func seal(password: String, appKey: String, salt: Data, iv: Data) -> String? {
        guard salt.count == kCCBlockSizeAES128, iv.count == kCCBlockSizeAES128 else { return nil }
        guard let plain = password.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8) else { return nil }
        let input = plain.isEmpty ? Data([0]) : plain
        var key = Data(count: kCCKeySizeAES256)
        let keyLen = key.count
        let derived = key.withUnsafeMutableBytes { keyRaw in
            salt.withUnsafeBytes { saltRaw in
                guard let keyBase = keyRaw.baseAddress, let saltBase = saltRaw.baseAddress else { return Int32(kCCParamError) }
                return CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2), appKey, appKey.utf8.count,
                    saltBase.assumingMemoryBound(to: UInt8.self), salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), 100,
                    keyBase.assumingMemoryBound(to: UInt8.self), keyLen
                )
            }
        }
        guard derived == kCCSuccess else { return nil }
        var out = Data(count: input.count + kCCBlockSizeAES128)
        let outLen = out.count
        let plainLen = plain.count
        var moved = 0
        let crypt = out.withUnsafeMutableBytes { outRaw in
            input.withUnsafeBytes { inputRaw in
                key.withUnsafeBytes { keyRaw in
                    iv.withUnsafeBytes { ivRaw in
                        guard let outBase = outRaw.baseAddress, let inputBase = inputRaw.baseAddress,
                              let keyBase = keyRaw.baseAddress, let ivBase = ivRaw.baseAddress
                        else { return Int32(kCCParamError) }
                        var done = 0
                        let status = CCCrypt(
                            CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                            keyBase, keyLen, ivBase, inputBase, plainLen, outBase, outLen, &done
                        )
                        moved = done
                        return status
                    }
                }
            }
        }
        guard crypt == kCCSuccess else { return nil }
        out.count = moved
        return (salt + iv + out).base64EncodedString()
    }
}

/// JWT de Eminus, sin verificar la firma: sólo comprueba forma y vencimiento.
/// La API de Eminus es la que valida el token.
struct EminusJWT: Sendable, Equatable {
    /// Un token que vence en menos de esto ya no se entrega a la app.
    static let margin: TimeInterval = 30

    let raw: String
    let expires: Date
    let account: String

    init?(_ text: String, now: Date = Date()) {
        guard let jwt = try? Self.validated(text, now: now) else { return nil }
        self = jwt
    }

    private init(raw: String, expires: Date, account: String) {
        self.raw = raw
        self.expires = expires
        self.account = account
    }

    /// Como `init?`, pero distingue un token ilegible de uno vencido.
    static func validated(_ text: String, now: Date = Date()) throws -> EminusJWT {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("\""), value.hasSuffix("\""), value.count > 2 { value = String(value.dropFirst().dropLast()) }
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_=")
        guard value.utf8.count <= 8192, parts.count == 3,
              parts.allSatisfy({ !$0.isEmpty && $0.unicodeScalars.allSatisfy(allowed.contains) }) else { throw EminusAuthError.invalidToken }
        var base64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/").replacingOccurrences(of: "=", with: "")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let exp = (claims["exp"] as? NSNumber)?.doubleValue, exp.isFinite, exp < 253_402_300_800 else { throw EminusAuthError.invalidToken }
        let expires = Date(timeIntervalSince1970: exp)
        guard expires.timeIntervalSince(now) > margin else { throw EminusAuthError.expiredToken }
        let account = ["nameid", "unique_name", "sub", "email", "idPersona", "matricula"]
            .lazy.compactMap { key in claims[key].map { "\($0)".trimmingCharacters(in: .whitespaces) } }
            .first { !$0.isEmpty } ?? ""
        return EminusJWT(raw: value, expires: expires, account: account)
    }
}
