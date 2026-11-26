import Foundation

private final class NativeHTTP: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    private static var responder: (URLRequest) -> (Int, String) = { _ in (500, "{}") }
    static func respond(_ block: @escaping (URLRequest) -> (Int, String)) {
        lock.lock(); defer { lock.unlock() }; responder = block
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var request = request
        if request.httpBody == nil, let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            request.httpBody = data
        }
        Self.lock.lock(); let reply = Self.responder(request); Self.lock.unlock()
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: reply.0, httpVersion: nil, headerFields: [:])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.1.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() { }
}

@main
struct NativeChecks {
    static func main() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [NativeHTTP.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let api = EminusAPI(session: session)
        NativeHTTP.respond { request in
            assert(request.url!.host == "eminus.uv.mx")
            assert(request.url!.path.contains("/api/"), "Ninguna pantalla nativa carga el sitio")
            assert(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture")
            switch request.url!.path {
            case "/eminusapi/api/Contenido/getUnidades/12/0": return (200, #"[{"idUnidad":3,"nombre":"Unidad 1"}]"#)
            case "/eminusapi/api/Contenido/getElementos/12/3":
                return (200, #"[{"idUnidad":3,"idElemento":9,"nombre":"Lectura","texto":"<p>Texto</p>"}]"#)
            case "/eminusapi/api/Contenido/getElemento/12/9":
                return (200, #"[{"idCurso":12,"idUnidad":3,"idElemento":9,"nombre":"Lectura","texto":"<p>Contenido</p>","archivosElementosConTamano":[{"idArchivosElementos":25,"nombreOriginal":"lectura.pdf"}]}]"#)
            case "/eminusapi8/api/Activity/getActividadEstudiante/12/7": return (200, #"{"contenido":[{"idEquipo":null,"idRubricaUtilizada":4}]}"#)
            case "/eminusapi8/api/Activity/getActUsuarioMiRevision/12/7/0/4":
                return (200, #"{"contenido":{"idActividadEntrega":18,"descEntrega":"<p>Mi texto</p>","descRevision":"<p>Revisado</p>","calificacion":0,"archivosEntregaConTamano":[{"idArchivosEntregas":8,"nombreOriginal":"entrega.pdf"}],"archivosRevisionConTamano":[{"idArchivoActividadRevision":10,"nombreOriginal":"comentarios.pdf"}]}}"#)
            case "/eminusapi/api/Examen/getExamenesEst/12": return (204, "")
            case "/eminusapi/api/Usuario/getIntegrantes/12":
                return (200, #"[{"idUsuario":"docente","nombre":"ANA SOFÍA","paterno":"MARTÍNEZ","materno":"LÓPEZ","tipoPerfil":"Facilitador","correo":" ana+curso@uv.mx ","ruta":"\\profiles\\foto.png","ultimoAcceso":"2026-10-23T01:13:46.35"},{"idUsuario":"zs00000000","nombre":"Luis","tipoPerfil":"Estudiante","correo":"zs00000000@estudiantes.uv.mx","ruta":"\\profiles\\usuario_generico.svg","ultimoAcceso":null},{"idUsuario":"invitado","nombre":"Invitado","correo":null,"ruta":"../../foto.png","ultimoAcceso":"2026-10-20T21:10:27"}]"#)
            default: assertionFailure("Ruta inesperada: \(request.url!.path)"); return (404, "{}")
            }
        }
        let units = try await api.resources(.content, course: "12", token: "fixture")
        assert(units.count == 1 && units[0].id == "3")
        let elements = try await api.elements(course: "12", unit: "3", token: "fixture")
        assert(elements[0].id == "9", "Los elementos no deben identificarse con el id de su unidad")
        let element = try await api.element(course: "12", id: "9", token: "fixture")
        assert(element.files[0].name == "lectura.pdf")
        assert(element.files[0].url.path == "/eminusapi/api/contenido/descargaElementoArchivo/12/9/25")
        let activity = Activity(id: "12-7", courseID: "12", title: "Actividad", deadline: .distantFuture, remoteID: "7")
        let delivery = try await api.delivery(for: activity, token: "fixture")
        assert(delivery.id == "18" && delivery.team == "0" && delivery.rubric == "4" && delivery.grade == 0)
        assert(delivery.files.map(\.url.path) == ["/eminusapi8/api/Activity/descargaArchivo/12/7/8/1", "/eminusapi8/api/Activity/descargaArchivo/12/7/10/3"])
        let exams = try await api.resources(.exams, course: "12", token: "fixture")
        assert(exams.isEmpty)
        let members = try await api.resources(.members, course: "12", token: "fixture")
        assert(members.count == 3 && members[0].id == "docente")
        assert(members[0].title == "Ana Sofía Martínez López" && members[0].subtitle == "Facilitador")
        assert(members[0].email == "ana+curso@uv.mx" && members[0].mailURL?.absoluteString == "mailto:ana+curso@uv.mx")
        assert(members[0].photoURL?.absoluteString == "https://eminus.uv.mx/eminusapi/profiles/foto.png")
        let access = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: members[0].lastAccess!)
        assert(access.year == 2026 && access.month == 10 && access.day == 23 && access.hour == 1 && access.minute == 13 && access.second == 46)
        assert(members[1].lastAccess == nil && members[1].photoURL?.lastPathComponent == "usuario_generico.svg")
        assert(members[2].photoURL == nil && members[2].email.isEmpty && members[2].mailURL == nil && members[2].lastAccess != nil)
        for value in ["2026-10-23T01:13:46.3", "2026-10-23T01:13:46.143", "2026-10-23T01:13:46"] {
            assert(EminusAPI.memberAccessDate(value) != nil, "Las fechas de integrantes aceptan las fracciones que devuelve Eminus")
        }
        for value: Any in [NSNull(), "", "fecha inválida", "0001-01-01T00:00:00"] {
            assert(EminusAPI.memberAccessDate(value) == nil)
        }
        for email in ["", "sin-correo", "@uv.mx", "ana@", "ana@@uv.mx", "ana@uv.mx?bcc=otra@uv.mx", "ana@uv.mx\r\nBcc:otra@uv.mx", "ana,otra@uv.mx"] {
            assert(CampusResource(id: "x", title: "Ejemplo", email: email).mailURL == nil)
        }

        let escaped = EminusAPI.html("<script>&\nTexto")
        assert(escaped == "<p>&lt;script&gt;&amp;<br>Texto</p>")
        NativeHTTP.respond { request in
            assert(request.url!.path == "/eminusapi8/api/Activity/InsertaActividadEntrega" && request.httpMethod == "POST")
            let payload = try! JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            assert(payload["idActividad"] as? Int == 7 && payload["idCurso"] as? Int == 12)
            assert(payload["idEquipo"] as? Int == 0 && payload["idActividadEntrega"] as? Int == 18)
            assert(payload["esBorrador"] as? Int == 1 && payload["visible"] as? Bool == true && payload["texto"] as? String == escaped)
            return (200, #"{"respuestaFechaEntrega":{"estado":201,"salida":"18"}}"#)
        }
        let id = try await api.saveDelivery(delivery, activity: activity, text: escaped, draft: true, token: "fixture")
        assert(id == "18")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("native-check-\(UUID().uuidString).txt")
        try Data("native-file".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        NativeHTTP.respond { request in
            assert(request.url!.path == "/eminusapi8/api/Activity/adjuntarEntrega" && request.httpMethod == "POST")
            assert(request.url!.query == "idCurso=12&idActividad=7&idActividadEntregas=18")
            assert(request.value(forHTTPHeaderField: "Content-Type")!.hasPrefix("multipart/form-data; boundary="))
            let body = String(data: request.httpBody!, encoding: .utf8)!
            assert(body.contains("name=\"files\"") && body.contains("native-file"))
            return (200, "{}")
        }
        try await api.upload(file, delivery: delivery, activity: activity, token: "fixture")
        NativeHTTP.respond { request in
            if request.httpMethod == "GET" {
                assert(request.url!.path == "/eminusapi/api/centromensajes/GetMensajeDetalle/24")
                return (200, #"[{"idMensaje":24,"asunto":"Tema","mensaje":"<p>Primero</p>","remitente":{"idUsuario":"docente","nombre":"Docente"}},{"idMensaje":25,"asunto":"RE: Tema","mensaje":"<p>Respuesta</p>"}]"#)
            }
            let body = try! JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            assert(request.url!.path == "/eminusapi/api/centromensajes/insertaActualizaMensaje")
            assert(body["idMensajePadre"] as? Int == 24 && body["idMensajeCarpeta"] as? Int == 1)
            assert((body["destinatarios"] as? [[String: Any]])?.first?["idUsuario"] as? String == "docente")
            assert(body["mensaje"] as? String == "<p>&lt;respuesta&gt;</p>")
            return (200, "26")
        }
        let message = try await api.message(id: "24", token: "fixture")
        assert(message.title == "Tema" && message.responses.count == 1 && message.responses[0].id == "25")
        try await api.reply(to: message, text: "<respuesta>", token: "fixture")
        NativeHTTP.respond { request in
            assert(request.httpMethod == "POST" && request.url!.path == "/eminusapi/api/Foro/InsertaComentarioForo")
            let body = try! JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
            assert(body["IdCurso"] as? Int == 12 && body["IdForo"] as? Int == 30 && body["IdPadre"] as? Int == 0)
            assert(body["Descripcion"] as? String == "<p>Mi comentario</p>" && body["descripcion"] == nil)
            return (200, #"{"idComentarioForo":31}"#)
        }
        try await api.comment(course: "12", forum: "30", text: "Mi comentario", token: "fixture")
        NativeHTTP.respond { _ in (401, "{}") }
        do { _ = try await api.resources(.members, course: "12", token: "fixture"); assertionFailure() } catch EminusError.signedOut { }
        NativeHTTP.respond { _ in (200, #"{"respuestaFechaEntrega":{"estado":500,"salida":"fallo"}}"#) }
        do { _ = try await api.saveDelivery(delivery, activity: activity, text: "x", draft: false, token: "fixture"); assertionFailure() } catch EminusError.invalidResponse { }
        assert(EminusAPI.files(["archivos": [["nombre": "bad", "ruta": "../../bad"]]]).isEmpty)
        let links = EminusText.links(in: #"<iframe src="https://www.youtube.com/embed/id"></iframe><a href="javascript:bad()">Mal</a><a href="https://example.org">Bien</a>"#)
        assert(links.count == 2 && links.allSatisfy { $0.scheme == "https" })
        let forum = EminusAPI.resource(["idForo": 7, "titulo": "Dudas", "totalComentarios": 12, "nuevosComentarios": "3"], fallback: "Foro")
        precondition(forum.commentCount == 12 && forum.newCommentCount == 3 && !forum.unread)
        precondition(EminusAPI.resource(["idMensaje": 1, "asunto": "Hola", "leido": 0], fallback: "M").unread)
        precondition(!EminusAPI.resource(["idMensaje": 1, "asunto": "Hola", "leido": 1], fallback: "M").unread)
        precondition(EminusAPI.resource(["idMensaje": 1, "asunto": "Hola"], fallback: "M").commentCount == nil)
        print("Native checks passed: API-only content, forum counts, unread messages, member photos, mail links and access dates, file routes, delivery states, escaped text, draft payload, multipart upload, message threads and replies, forum posts, HTTP errors, external link filtering")
    }
}
