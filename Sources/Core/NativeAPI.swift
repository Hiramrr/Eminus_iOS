import Foundation
import UniformTypeIdentifiers

struct CampusFile: Identifiable, Hashable {
    var name: String
    var url: URL
    var id: String { url.absoluteString }
}

struct CampusResource: Identifiable {
    var id: String
    var title: String
    var subtitle = ""
    var text = ""
    var files: [CampusFile] = []
    var link: URL? = nil
    var replyTo: [String: Any]? = nil
    var responses: [CampusResource] = []
    var email = ""
    var photoURL: URL? = nil
    var lastAccess: Date? = nil
    /// Comentarios de un foro (`totalComentarios`) y los nuevos (`nuevosComentarios`).
    var commentCount: Int? = nil
    var newCommentCount: Int? = nil
    /// Mensaje de la bandeja con `leido = 0`.
    var unread = false

    var mailURL: URL? {
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty }),
              email.rangeOfCharacter(from: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "?#,;:<>"))) == nil else { return nil }
        var url = URLComponents()
        url.scheme = "mailto"
        url.path = email
        return url.url
    }
}

struct CampusDelivery {
    var id = "0"
    var team = "0"
    var rubric = "0"
    var text = ""
    var feedback = ""
    var grade: Double? = nil
    var files: [CampusFile] = []
}

extension EminusAPI {
    func resources(_ page: CoursePage, course: String, token: String) async throws -> [CampusResource] {
        guard Self.identifier(course) != nil else { throw EminusError.invalidResponse }
        let path: String
        var base = Self.legacy + "/api"
        switch page {
        case .content: path = "/Contenido/getUnidades/\(course)/0"
        case .members: path = "/Usuario/getIntegrantes/\(course)"
        case .exams: path = "/Examen/getExamenesEst/\(course)"
        case .forums: path = "/Foro/getForos/\(course)/0"
        case .messages:
            path = "/MessageCenter/GetListadoMensajes/1/\(course)"
            base = Self.legacy + "8/api"
        case .tracking:
            guard let account = Self.account(in: token), let escaped = account.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))) else {
                throw EminusError.invalidResponse
            }
            path = "/Seguimiento/SegDetalle/\(course)/\(escaped)"
        case .lounge:
            var result: [CampusResource] = []
            for endpoint in ["getSalonesInteractivos/\(course)/0", "salonInteractivoTeams/\(course)", "getSalonZoomEst/\(course)", "getSalonOtros/\(course)"] {
                let json = try await get("/SalonInteractivo/" + endpoint, token: token, base: base)
                result += try Self.rows(json).enumerated().map { Self.resource($0.element, fallback: "Sala \($0.offset + 1)") }
            }
            return result
        case .activities, .library: return []
        }
        let json = try await get(path, token: token, base: base)
        let rows = try Self.rows(json)
        if page == .tracking {
            return rows.flatMap { row -> [CampusResource] in
                var items = [CampusResource(id: "summary", title: "Mi avance", subtitle: "Recursos: \(Self.string(row["totalRecursos"], fallback: "Sin datos")) · Puntos: \(Self.string(row["totalPuntos"], fallback: "Sin datos"))")]
                let details = row["detalle"] as? [String: Any] ?? [:]
                for key in ["actividades", "foros", "examenes"] {
                    items += (details[key] as? [[String: Any]] ?? []).enumerated().map { index, entry in
                        var item = Self.resource(entry, fallback: "\(key.capitalized) \(index + 1)")
                        item.id = key + item.id
                        item.subtitle = [Self.string(entry["valor"]), Self.string(entry["realizado"]).isEmpty ? "Sin realizar" : "Realizado"].joined(separator: " · ")
                        return item
                    }
                }
                return items
            }
        }
        return rows.enumerated().map { index, row in
            var item = Self.resource(row, fallback: "\(page.rawValue) \(index + 1)")
            if page == .members {
                item.title = Course.titleCase(["nombre", "paterno", "materno"].map { Self.string(row[$0]) }.filter { !$0.isEmpty }.joined(separator: " "))
                item.subtitle = Self.string(row["tipoPerfil"])
                item.email = Self.string(row["correo"])
                item.photoURL = Self.mediaURL(row["ruta"])
                item.lastAccess = Self.memberAccessDate(row["ultimoAcceso"])
            }
            if page == .exams {
                let grade = Self.number(row["calificacion"])
                item.subtitle = grade.map { "Calificación: \($0) / \(Self.string(row["valor"]))" } ?? "Sin calificación"
                item.text = [item.text, "Inicio: " + Self.string(row["fechaInicio"]), "Fin: " + Self.string(row["fechaTermino"]), "Duración: " + Self.string(row["tiempo"])].filter { !$0.isEmpty }.joined(separator: "\n")
            }
            return item
        }
    }

    func elements(course: String, unit: String, token: String) async throws -> [CampusResource] {
        guard Self.identifier(course) != nil, unit == "0" || Self.identifier(unit) != nil else { throw EminusError.invalidResponse }
        let json = try await get("/Contenido/getElementos/\(course)/\(unit)", token: token, base: Self.legacy + "/api")
        return try Self.rows(json).enumerated().map { Self.resource($0.element, fallback: "Recurso \($0.offset + 1)") }
    }

    func element(course: String, id: String, token: String) async throws -> CampusResource {
        guard Self.identifier(course) != nil, Self.identifier(id) != nil else { throw EminusError.invalidResponse }
        let json = try await get("/Contenido/getElemento/\(course)/\(id)", token: token, base: Self.legacy + "/api")
        let row = (try? Self.rows(json).first) ?? json as? [String: Any] ?? [:]
        return Self.resource(row, fallback: "Recurso")
    }

    func message(id: String, token: String) async throws -> CampusResource {
        guard Self.identifier(id) != nil else { throw EminusError.invalidResponse }
        let json = try await get("/centromensajes/GetMensajeDetalle/\(id)", token: token, base: Self.legacy + "/api")
        let rows = (try? Self.rows(json)) ?? (json as? [String: Any]).map { [$0] } ?? []
        let row = rows.first ?? [:]
        var item = Self.resource(row, fallback: "Mensaje")
        let sender = row["remitente"] as? [String: Any]
        let account = Self.account(in: token)
        if Self.string(sender?["idUsuario"]) == account {
            item.replyTo = (row["destinatarios"] as? [[String: Any]])?.first { Self.string($0["idUsuario"]) != account }
        } else { item.replyTo = sender }
        item.responses = rows.dropFirst().enumerated().map { Self.resource($0.element, fallback: "Respuesta \($0.offset + 1)") }
        return item
    }

    func comments(course: String, forum: String, token: String) async throws -> [CampusResource] {
        guard Self.identifier(course) != nil, Self.identifier(forum) != nil else { throw EminusError.invalidResponse }
        let json = try await get("/Foro/getComentariosForo/\(course)/\(forum)", token: token, base: Self.legacy + "/api")
        return try Self.rows(json).enumerated().flatMap { index, row in
            [Self.resource(row, fallback: "Comentario \(index + 1)")] + (row["respuestas"] as? [[String: Any]] ?? []).enumerated().map {
                Self.resource($0.element, fallback: "Respuesta \($0.offset + 1)")
            }
        }
    }

    func reply(to message: CampusResource, text: String, token: String) async throws {
        guard let recipient = message.replyTo, Self.identifier(message.id) != nil, let messageID = Int(message.id), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw EminusError.invalidResponse }
        let body: [String: Any] = ["asunto": "RE: " + message.title, "destinatarios": [recipient], "destinatarioscc": [Any](),
                                   "idMensaje": 0, "mensaje": Self.html(text), "idMensajeCarpeta": 1, "idMensajePadre": messageID]
        _ = try await post("/centromensajes/insertaActualizaMensaje", data: JSONSerialization.data(withJSONObject: body), contentType: "application/json", token: token, legacy: true)
    }

    func comment(course: String, forum: String, text: String, token: String) async throws {
        guard Self.identifier(course) != nil, Self.identifier(forum) != nil, let courseID = Int(course), let forumID = Int(forum), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw EminusError.invalidResponse }
        let body: [String: Any] = ["listaArchivos": [Any](), "IdComentarioForo": 0, "Descripcion": Self.html(text), "IdPadre": 0,
                                   "IdCurso": courseID, "IdForo": forumID]
        _ = try await post("/Foro/InsertaComentarioForo", data: JSONSerialization.data(withJSONObject: body), contentType: "application/json", token: token, legacy: true)
    }

    func delivery(for activity: Activity, token: String) async throws -> CampusDelivery {
        guard Self.identifier(activity.courseID) != nil, Self.identifier(activity.serverID) != nil else { throw EminusError.invalidResponse }
        let details = try await get("/Activity/getActividadEstudiante/\(activity.courseID)/\(activity.serverID)", token: token)
        let row = try Self.rows(details).first ?? [:]
        var delivery = CampusDelivery()
        delivery.team = Self.identifier(row["idEquipo"]) ?? "0"
        delivery.rubric = Self.identifier(row["idRubricaUtilizada"]) ?? "0"
        do {
            let response = try await get("/Activity/getActUsuarioMiRevision/\(activity.courseID)/\(activity.serverID)/\(delivery.team)/\(delivery.rubric)", token: token)
            let root = response as? [String: Any] ?? [:]
            let review = root["contenido"] as? [String: Any] ?? (root["contenido"] as? [[String: Any]])?.first ?? root
            delivery.id = Self.identifier(review["idActividadEntrega"] ?? review["idActividadEntregas"]) ?? "0"
            delivery.text = Self.string(review["descEntrega"] ?? review["texto"])
            delivery.feedback = Self.string(review["descRevision"])
            delivery.grade = Self.number(review["calificacion"])
            delivery.files = Self.files(review, course: activity.courseID, activity: activity.serverID)
        } catch EminusError.http(404) { }
        return delivery
    }

    func saveDelivery(_ delivery: CampusDelivery, activity: Activity, text: String, draft: Bool, token: String) async throws -> String {
        guard Self.identifier(activity.courseID) != nil, Self.identifier(activity.serverID) != nil,
              let courseID = Int(activity.courseID), let activityID = Int(activity.serverID) else { throw EminusError.invalidResponse }
        let payload: [String: Any] = ["idActividad": activityID, "idCurso": courseID,
                                    "idEquipo": Int(delivery.team) ?? 0, "idActividadEntrega": Int(delivery.id) ?? 0,
                                    "texto": text, "esBorrador": draft ? 1 : 0, "visible": true]
        let json = try await post("/Activity/InsertaActividadEntrega", body: payload, token: token)
        let root = json as? [String: Any] ?? [:]
        let answer = root["respuestaFechaEntrega"] as? [String: Any] ?? root
        guard let status = Self.number(answer["estado"]), [200, 201].contains(status),
              let id = Self.identifier(answer["salida"]) else { throw EminusError.invalidResponse }
        return id
    }

    func upload(_ file: URL, delivery: CampusDelivery, activity: Activity, token: String) async throws {
        guard Self.identifier(delivery.id) != nil, Self.identifier(activity.courseID) != nil,
              Self.identifier(activity.serverID) != nil else { throw EminusError.invalidResponse }
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        guard (try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 25_000_000 else { throw NativeAPIError.fileTooLarge }
        let bytes = try Data(contentsOf: file)
        guard bytes.count <= 25_000_000 else { throw NativeAPIError.fileTooLarge }
        let boundary = UUID().uuidString
        let name = file.lastPathComponent.replacingOccurrences(of: "\"", with: "_").replacingOccurrences(of: "\r", with: "_").replacingOccurrences(of: "\n", with: "_")
        let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"files\"; filename=\"\(name)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8)
        body.append(bytes)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        _ = try await post("/Activity/adjuntarEntrega?idCurso=\(activity.courseID)&idActividad=\(activity.serverID)&idActividadEntregas=\(delivery.id)", data: body,
                           contentType: "multipart/form-data; boundary=\(boundary)", token: token)
    }

    /// Se descarga a disco, no a memoria: varias descargas a la vez no disparan el uso de memoria.
    /// Siempre la pidió la persona, así que la QoS es explícita y no depende de la tarea que llama.
    func download(_ file: CampusFile, token: String, priority: TaskPriority = .userInitiated) async throws -> URL {
        guard file.url.host == "eminus.uv.mx", file.url.scheme == "https" else { throw EminusError.invalidResponse }
        var request = URLRequest(url: file.url, timeoutInterval: 60)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.applyTaskQoS(priority)
        let (temporary, response) = try await session.download(for: request)
        let manager = FileManager.default
        defer { try? manager.removeItem(at: temporary) }
        guard let response = response as? HTTPURLResponse else { throw EminusError.invalidResponse }
        if response.statusCode == 401 { throw EminusError.signedOut }
        guard response.statusCode == 200, response.mimeType != "text/html" else { throw EminusError.invalidResponse }
        guard (try temporary.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) < 50_000_000 else { throw NativeAPIError.fileTooLarge }
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(FileBundle.safeName(file.name))
        try manager.moveItem(at: temporary, to: url)
        try? manager.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
        return url
    }

    private func post(_ path: String, body: [String: Any], token: String) async throws -> Any {
        try await post(path, data: JSONSerialization.data(withJSONObject: body), contentType: "application/json", token: token)
    }

    private func post(_ path: String, data: Data, contentType: String, token: String, legacy: Bool = false) async throws -> Any {
        guard !token.isEmpty, !token.contains(where: \.isWhitespace) else { throw EminusError.signedOut }
        var request = URLRequest(url: URL(string: Self.legacy + (legacy ? "/api" : "8/api") + path)!, timeoutInterval: 90)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.applyTaskQoS()
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw EminusError.invalidResponse }
        if response.statusCode == 401 { throw EminusError.signedOut }
        guard (200..<300).contains(response.statusCode) else { throw EminusError.http(response.statusCode) }
        let value: Any = data.isEmpty ? [:] : try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
        if let object = value as? [String: Any], let code = Self.number(object["codigo"] ?? object["estado"]), code >= 400 {
            throw EminusError.http(Int(code))
        }
        return value
    }

    static func resource(_ row: [String: Any], fallback: String) -> CampusResource {
        func value(_ keys: [String]) -> String { keys.map { string(row[$0]) }.first { !$0.isEmpty } ?? "" }
        let id = value(["idElemento", "idMensaje", "idForo", "idExamen", "idUsuario", "idComentarioForo", "id", "idSalonInteractivo", "idUnidad"])
        let title = value(["titulo", "nombre", "asunto", "nombreElemento", "unidad", "nombreUnidad"])
        let text = value(["descripcion", "contenido", "mensaje", "texto", "contenidoRecortado"])
        let link = URL(string: value(["url", "enlace", "link", "urlReunion"]))
        var resource = CampusResource(id: id.isEmpty ? fallback : id, title: title.isEmpty ? fallback : title,
                                      subtitle: value(["nombreCompleto", "fecha", "fechaEnvio", "tipoPerfil"]), text: text,
                                      files: files(row), link: link?.scheme == "https" ? link : nil)
        resource.commentCount = number(row["totalComentarios"]).map { Int($0) }
        resource.newCommentCount = number(row["nuevosComentarios"]).map { Int($0) }
        if row["leido"] != nil { resource.unread = !flag(row["leido"]) }
        return resource
    }

    static func memberAccessDate(_ raw: Any?) -> Date? {
        let text = string(raw)
        guard !text.isEmpty, !text.hasPrefix("0001-") else { return nil }
        // Sin zona horaria en la API, igual que la fecha que muestra el cliente oficial.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    static func files(_ row: [String: Any], course: String? = nil, activity: String? = nil) -> [CampusFile] {
        ["archivosActsConTamano", "archivosEntregaConTamano", "archivosRevisionConTamano", "archivosElementosConTamano", "archivoForoConTamano", "listaArchivos", "archivos"].flatMap { key in
            (row[key] as? [[String: Any]] ?? []).compactMap { raw -> CampusFile? in
                let name = string(raw["nombreOriginal"] ?? raw["nombreArchivo"] ?? raw["nombre"] ?? raw["fileName"])
                if let course = course ?? identifier(raw["idCurso"] ?? row["idCurso"]), let element = identifier(raw["idElemento"] ?? row["idElemento"]),
                   let id = identifier(raw["idArchivosElementos"]) {
                    return CampusFile(name: name, url: URL(string: legacy + "/api/contenido/descargaElementoArchivo/\(course)/\(element)/\(id)")!)
                }
                if let message = identifier(row["idMensaje"]), let file = identifier(raw["idArchivosMensajes"]) {
                    return CampusFile(name: name, url: URL(string: legacy + "/api/centromensajes/descargaCentroMensajesArchivo/\(message)/\(file)")!)
                }
                if let course, let activity, let id = identifier(raw["idArchivosActividades"] ?? raw["idArchivosEntregas"] ?? raw["idArchivoActividadRevision"]) {
                    let type = key == "archivosActsConTamano" ? 2 : key == "archivosRevisionConTamano" ? 3 : 1
                    return CampusFile(name: name, url: URL(string: legacy + "8/api/Activity/descargaArchivo/\(course)/\(activity)/\(id)/\(type)")!)
                }
                let path = string(raw["ruta"] ?? raw["rutaArchivo"] ?? raw["url"]).replacingOccurrences(of: "\\", with: "/")
                guard !path.isEmpty, !path.contains("..") else { return nil }
                let url = URL(string: path.hasPrefix("https://") ? path : legacy + "/" + path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
                guard let url, url.scheme == "https", url.host == "eminus.uv.mx" else { return nil }
                return CampusFile(name: name.isEmpty ? url.lastPathComponent : name, url: url)
            }
        }
    }

    static func html(_ text: String) -> String {
        "<p>" + text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\n", with: "<br>") + "</p>"
    }
}

enum NativeAPIError: LocalizedError {
    case fileTooLarge
    var errorDescription: String? { "El archivo supera el límite de descarga o envío de la app." }
}
