import Foundation

enum EminusError: LocalizedError {
    case signedOut, forbidden, invalidResponse, http(Int)

    var errorDescription: String? {
        switch self {
        case .signedOut: return "Tu sesión venció. Vuelve a entrar a Eminus."
        case .forbidden: return "Eminus no permite consultar esta sección con tu cuenta."
        case .invalidResponse: return "Eminus devolvió una respuesta que no se pudo leer."
        case .http(let status): return "Eminus no pudo completar la consulta. Código \(status)."
        }
    }
}

/// Datos de la cuenta que muestra Eminus en su encabezado.
struct EminusProfile: Codable, Hashable {
    var firstName: String
    var lastNames: String
    var email: String
    var photoURL: URL?

    var fullName: String { [firstName, lastNames].filter { !$0.isEmpty }.joined(separator: " ") }
}

struct EminusAPI {
    let session: URLSession
    private let origin = URL(string: "https://eminus.uv.mx/eminusapi8/api")!
    /// La API anterior: perfil, contenido y archivos.
    static let legacy = "https://eminus.uv.mx/eminusapi"

    private static let liveSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpMaximumConnectionsPerHost = 8
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()
    init(session: URLSession? = nil) { self.session = session ?? Self.liveSession }

    func courses(token: String) async throws -> [Course] {
        let json = try await get("/Course/getAllCourses", token: token)
        var seen: Set<String> = []
        return try Self.rows(json).compactMap { row in
            let raw = row["curso"] as? [String: Any] ?? row
            guard let id = Self.identifier(raw["idCurso"]), !Self.flag(raw["archivado"]), seen.insert(id).inserted else { return nil }
            let end = Self.date(raw["fechaTerminoEpoch"])
            let color = Self.string(raw["codigoHexa"])
            return Course(id: id, title: Self.string(raw["nombre"], fallback: "Curso \(id)"),
                          teacher: Self.string(raw["nombreDocente"] ?? raw["docente"]),
                          current: end == nil || end! >= .now, endsAt: end, favorite: Self.flag(raw["esFavorito"]),
                          color: color.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil ? color : nil,
                          imageURL: Self.mediaURL(raw["ruta"]))
        }.sorted {
            if $0.current != $1.current { return $0.current }
            if $0.favorite != $1.favorite { return $0.favorite }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
    }

    func activities(courseID: String, token: String) async throws -> [Activity] {
        guard Self.identifier(courseID) != nil else { throw EminusError.invalidResponse }
        // Un curso sin actividades responde 404 «No se encontraron actividades».
        let json = try await get("/Activity/getActividadesEstudiante/\(courseID)", token: token, missingIsEmpty: true)
        var seen: Set<String> = []
        return try Self.rows(json).compactMap { raw in
            guard let id = Self.identifier(raw["idActividad"]), seen.insert(id).inserted else { return nil }
            if let visible = raw["visible"], ["0", "false"].contains(Self.string(visible).lowercased()) { return nil }
            let deadline = Self.date(raw["fechaProrrogaEpoch"]) ?? Self.date(raw["fechaTerminoEpoch"])
            // estadoEntrega: 0 o null sin entregar, 1 entregada, 3 revisada.
            let state = Self.number(raw["idEstado"]) ?? Self.number(raw["estadoEntrega"])
            let deliveredAt = Self.date(raw["fechaEntregaEpoch"])
            let submitted: Bool
            if let state {
                submitted = state > 0
            } else {
                let delivered = Self.string(raw["fechaEntrega"])
                submitted = deliveredAt != nil || (!delivered.isEmpty && !delivered.hasPrefix("0001") && delivered != Self.string(raw["fechaTermino"]))
            }
            let value = Self.number(raw["valor"])
            return Activity(id: "\(courseID)-\(id)", courseID: courseID,
                            title: Self.string(raw["titulo"], fallback: "Actividad \(id)"),
                            deadline: deadline ?? .distantFuture,
                            submitted: submitted, grade: Self.number(raw["calificacion"]),
                            remoteID: id, maximumGrade: (value ?? 0) > 0 ? value : nil, hasDeadline: deadline != nil,
                            startsAt: Self.date(raw["fechaInicioEpoch"]),
                            submittedAt: deliveredAt, reviewedAt: Self.date(raw["fechaRevisionEpoch"]))
        }
    }

    func content(for activity: Activity, token: String) async throws -> ActivityContent {
        guard Self.identifier(activity.courseID) != nil, Self.identifier(activity.serverID) != nil else { throw EminusError.invalidResponse }
        let json = try await get("/Activity/getActividadEstudiante/\(activity.courseID)/\(activity.serverID)", token: token)
        let raw: [String: Any]
        if let list = try? Self.rows(json), let first = list.first { raw = first }
        else if let object = json as? [String: Any], let content = object["contenido"] as? [String: Any] { raw = content }
        else if let object = json as? [String: Any], object["descripcion"] != nil { raw = object }
        else { throw EminusError.invalidResponse }
        let files = (raw["archivosActsConTamano"] as? [[String: Any]] ?? []).compactMap { file -> String? in
            let name = Self.string(file["nombreOriginal"] ?? file["nombreArchivo"] ?? file["nombre"] ?? file["fileName"])
            return name.isEmpty ? nil : name
        }
        return ActivityContent(description: Self.string(raw["descripcion"]), files: files,
                               attachments: Self.files(raw, course: activity.courseID, activity: activity.serverID))
    }

    func profile(token: String) async throws -> EminusProfile {
        let json = try await get("/Usuario/getUsuario", token: token, base: Self.legacy + "/api")
        guard let raw = json as? [String: Any] else { throw EminusError.invalidResponse }
        let words = { (key: String) in Self.string(raw[key]) }
        return EminusProfile(firstName: words("nombre"),
                             lastNames: [words("paterno"), words("materno")].filter { !$0.isEmpty }.joined(separator: " "),
                             email: words("correo"), photoURL: Self.mediaURL(raw["ruta"]))
    }

    func teachers(courseID: String, token: String) async throws -> String {
        guard Self.identifier(courseID) != nil else { throw EminusError.invalidResponse }
        let json = try await get("/Usuario/getIntegrantesRes/\(courseID)/1", token: token, base: Self.legacy + "/api")
        return try Self.rows(json).map { row in
            ["nombre", "paterno", "materno"].map { Self.string(row[$0]) }.filter { !$0.isEmpty }.joined(separator: " ")
        }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Imagen pública de Eminus (foto de perfil o portada de curso).
    func image(at url: URL) async throws -> Data {
        guard url.host == "eminus.uv.mx", url.scheme == "https" else { throw EminusError.invalidResponse }
        // Portadas y fotos se repiten al volver a una pantalla: se guardan en memoria (hasta 40 MB).
        let shared = session === Self.liveSession
        if shared, let saved = Self.images.object(forKey: url as NSURL) { return saved as Data }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.applyTaskQoS()
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 5_000_000 else { throw EminusError.invalidResponse }
        if shared { Self.images.setObject(data as NSData, forKey: url as NSURL, cost: data.count) }
        return data
    }

    private static let images: NSCache<NSURL, NSData> = {
        let cache = NSCache<NSURL, NSData>()
        cache.totalCostLimit = 40_000_000
        return cache
    }()

    /// `ruta` llega como `\profiles\X.png` o `/thumbnail/u/X.png`, relativa a /eminusapi.
    static func mediaURL(_ raw: Any?) -> URL? {
        var path = string(raw).replacingOccurrences(of: "\\", with: "/")
        guard !path.isEmpty, !path.contains(".."), path.range(of: "^[A-Za-z0-9/_.-]+$", options: .regularExpression) != nil else { return nil }
        if !path.hasPrefix("/") { path = "/" + path }
        return URL(string: legacy + path)
    }

    func get(_ path: String, token: String, base: String? = nil, missingIsEmpty: Bool = false) async throws -> Any {
        guard !token.isEmpty, !token.contains(where: { $0.isWhitespace }) else { throw EminusError.signedOut }
        var request = URLRequest(url: URL(string: (base ?? origin.absoluteString) + path)!)
        request.timeoutInterval = 25
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.applyTaskQoS()
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw error
        }
        try Task.checkCancellation()
        guard let response = response as? HTTPURLResponse else { throw EminusError.invalidResponse }
        switch response.statusCode {
        case 204: return [Any]()
        case 200..<300: break
        case 401: throw EminusError.signedOut
        case 403: throw EminusError.forbidden
        case 404 where missingIsEmpty:
            let empty = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            guard Self.number(empty?["codigo"]) == 404,
                  Self.string(empty?["salida"]) == "No se encontraron actividades" else { throw EminusError.http(404) }
            return ["contenido": [Any]()]
        default: throw EminusError.http(response.statusCode)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) else { throw EminusError.invalidResponse }
        return json
    }

    static func rows(_ json: Any) throws -> [[String: Any]] {
        if let list = json as? [[String: Any]] { return list }
        if let object = json as? [String: Any] {
            if let list = object["contenido"] as? [[String: Any]] { return list }
            if let list = object["data"] as? [[String: Any]] { return list }
        }
        throw EminusError.invalidResponse
    }

    static func identifier(_ raw: Any?) -> String? {
        let value = string(raw)
        guard !value.isEmpty, value.count <= 19, value.allSatisfy({ $0.isASCII && $0.isNumber }),
              value.contains(where: { $0 != "0" }) else { return nil }
        return value
    }

    static func string(_ raw: Any?, fallback: String = "") -> String {
        let value: String
        if let text = raw as? String { value = text.trimmingCharacters(in: .whitespacesAndNewlines) }
        else if let number = raw as? NSNumber { value = number.stringValue }
        else { value = "" }
        return value.isEmpty ? fallback : value
    }

    static func number(_ raw: Any?) -> Double? {
        guard let value = Double(string(raw).replacingOccurrences(of: ",", with: ".")), value.isFinite else { return nil }
        return value
    }

    static func date(_ raw: Any?) -> Date? {
        guard let seconds = number(raw), seconds > 0, seconds < 253_402_300_800 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    static func flag(_ raw: Any?) -> Bool {
        let text = string(raw).lowercased()
        return text == "true" || text == "1"
    }

    static func account(in token: String) -> String? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var body = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        body += String(repeating: "=", count: (4 - body.count % 4) % 4)
        guard let data = Data(base64Encoded: body),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return ["nameid", "unique_name", "sub", "email", "idPersona", "matricula"]
            .map { string(claims[$0]) }.first { !$0.isEmpty }
    }
}
