import Foundation

// MiUV (dsia.uv.mx) no tiene API: sus páginas son formularios ASP.NET que llegan
// como HTML. El cliente entra con el formulario de acceso y lee los textos por
// el `id` de cada etiqueta. No ejecuta scripts ni muestra páginas. Ver docs/miuv.md.

struct MiUVCard: Codable, Equatable {
    var name = ""
    var program = ""
    var campus = ""
    var enrollment = ""
    var validity = ""
    var photo: Data?
    var qr: Data?
}

struct MiUVSession: Codable, Equatable, Hashable {
    /// 1 lunes … 7 domingo.
    var weekday: Int
    /// «09:00-10:59», como lo da MiUV.
    var time: String
    var building: String
    var room: String
    var teacher: String
    var email: String

    var start: Int { Self.minutes(time.split(separator: "-").first) }
    var end: Int { Self.minutes(time.split(separator: "-").last) }

    private static func minutes(_ text: Substring?) -> Int {
        let parts = (text ?? "").split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : 0
    }
}

struct MiUVClass: Codable, Equatable, Identifiable {
    var id: String { nrc.isEmpty ? name : nrc }
    var name: String
    var nrc: String
    var credits: String
    var modality: String
    var situation: String
    var sessions: [MiUVSession]
}

struct MiUVProgress: Codable, Equatable {
    struct Area: Codable, Equatable, Identifiable {
        var id: String { name }
        var name: String
        var required: Int
        var earned: Int
        var percent: Int
    }
    var total: Int
    var earned: Int
    var remaining: Int
    var areas: [Area]
}

struct MiUVGrade: Codable, Equatable, Identifiable {
    var id: String { course }
    /// «22206-CIENCIA DE DATOS».
    var course: String
    /// Nil mientras diga «Sin Calificar».
    var grade: String?
    var status: String
    var inKardex: Bool
    var date: String
    var attempt: String
    var exam: String
    var credits: String
}

struct MiUVPeriod: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var grades: [MiUVGrade]
}

struct MiUVExam: Codable, Equatable, Identifiable {
    var id: String { nrc + course }
    var nrc: String
    var course: String
    var teacher: String
    var ordinary: String
    var ordinaryTime: String
    var extraordinary: String
    var title: String
    var building: String
    var room: String
}

struct MiUVSnapshot: Codable, Equatable {
    var card: MiUVCard?
    var classes: [MiUVClass] = []
    var progress: MiUVProgress?
    var periods: [MiUVPeriod] = []
    var exams: [MiUVExam] = []
    var updated = Date()

    func classes(on weekday: Int) -> [(MiUVClass, MiUVSession)] {
        classes.flatMap { item in item.sessions.filter { $0.weekday == weekday }.map { (item, $0) } }
            .sorted { $0.1.start < $1.1.start }
    }

    /// 1 lunes … 7 domingo, como `MiUVSession.weekday`.
    static func weekday(of date: Date, calendar: Calendar = .current) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7 + 1
    }
}

/// Las clases del día que importa: hoy si aún quedan, si no, el siguiente día con clases.
struct MiUVDay {
    let weekday: Int
    let isToday: Bool
    let isTomorrow: Bool
    let items: [(MiUVClass, MiUVSession)]

    static let names = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]
    var title: String { isToday ? "Hoy" : isTomorrow ? "Mañana" : Self.names[weekday - 1] }
}

extension MiUVSnapshot {
    func upcomingDay(now: Date) -> MiUVDay? {
        guard !classes.isEmpty else { return nil }
        let today = Self.weekday(of: now)
        let minute = Self.minute(of: now)
        if classes(on: today).contains(where: { $0.1.end >= minute }) {
            return MiUVDay(weekday: today, isToday: true, isTomorrow: false, items: classes(on: today))
        }
        // De mañana en adelante; el último es el mismo día de la semana siguiente.
        for offset in 1...7 {
            let day = (today + offset - 1) % 7 + 1
            let items = classes(on: day)
            if !items.isEmpty { return MiUVDay(weekday: day, isToday: false, isTomorrow: offset == 1, items: items) }
        }
        return nil
    }

    static func minute(of date: Date) -> Int {
        Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
    }
}

extension MiUVPeriod {
    /// Promedio de las experiencias ya calificadas.
    var average: Double? {
        let values = grades.compactMap { $0.grade.flatMap(Double.init) }
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}

enum MiUVError: LocalizedError, Equatable {
    case invalidCredentials
    case expired
    case http(Int)
    /// Una página redirigió a otra que la app no consulta. Guarda solo la ruta.
    case redirected(String)
    case unexpected

    var errorDescription: String? {
        switch self {
        case .invalidCredentials: return "MiUV no aceptó el usuario o la contraseña."
        case .expired: return "La sesión de MiUV terminó. Vuelve a intentarlo."
        case .http(let code): return "MiUV respondió con el error \(code)."
        case .redirected(let path): return "MiUV redirigió a \(path), una página que la app no consulta."
        case .unexpected: return "MiUV respondió algo que la app no reconoce."
        }
    }
}

// MARK: lectura del HTML

enum MiUVHTML {
    /// Texto de cada `span`, `a` o `label` con `id` y sin etiquetas del mismo tipo dentro.
    static func labels(_ html: String) -> [String: String] {
        var result: [String: String] = [:]
        for match in matches(#"<(span|a|label)\b([^>]*)>((?:(?!<(?:span|a|label)\b).)*?)</\1>"#, in: html) {
            guard let id = attribute("id", in: match[2]) else { continue }
            result[id] = text(match[3])
        }
        return result
    }

    static func hiddenFields(_ html: String) -> [(name: String, value: String)] {
        matches(#"<input\b[^>]*>"#, in: html).compactMap { match in
            let tag = match[0]
            guard attribute("type", in: tag)?.lowercased() == "hidden", let name = attribute("name", in: tag) else { return nil }
            return (name, decode(attribute("value", in: tag) ?? ""))
        }
    }

    static func select(_ html: String, idSuffix: String) -> (name: String, options: [(value: String, text: String, selected: Bool)])? {
        for match in matches(#"<select\b([^>]*)>(.*?)</select>"#, in: html) {
            guard let id = attribute("id", in: match[1]), id.lowercased().hasSuffix(idSuffix.lowercased()),
                  let name = attribute("name", in: match[1]) else { continue }
            let options = matches(#"<option\b([^>]*)>(.*?)</option>"#, in: match[2]).map { option in
                (decode(attribute("value", in: option[1]) ?? ""), text(option[2]), option[1].contains("selected"))
            }
            return (name, options)
        }
        return nil
    }

    /// Imagen incrustada como `data:…;base64,` en un `img` cuyo id termina en `idSuffix`.
    static func imageData(_ html: String, idSuffix: String) -> Data? {
        for match in matches(#"<img\b[^>]*>"#, in: html) {
            guard let id = attribute("id", in: match[0]), id.hasSuffix(idSuffix),
                  let source = attribute("src", in: match[0]), source.hasPrefix("data:"),
                  let comma = source.firstIndex(of: ",") else { continue }
            return Data(base64Encoded: String(source[source.index(after: comma)...]), options: .ignoreUnknownCharacters)
        }
        return nil
    }

    /// Filas de la tabla cuyo id termina en `idSuffix`, como clase de la celda → texto.
    static func rows(_ html: String, tableSuffix: String) -> [[String: String]] {
        guard let table = matches(#"<table\b([^>]*)>(.*?)</table>"#, in: html)
            .first(where: { attribute("id", in: $0[1])?.hasSuffix(tableSuffix) == true }) else { return [] }
        return matches(#"<tr\b[^>]*>(.*?)</tr>"#, in: table[2]).compactMap { row in
            var cells: [String: String] = [:]
            for cell in matches(#"<td\b([^>]*)>(.*?)</td>"#, in: row[1]) {
                if let name = attribute("class", in: cell[1]) { cells[name] = text(cell[2]) }
            }
            return cells.isEmpty ? nil : cells
        }
    }

    static func text(_ fragment: String) -> String {
        let stripped = fragment.replacingOccurrences(of: #"<[^>]*>"#, with: " ", options: .regularExpression)
        return decode(stripped).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    static func attribute(_ name: String, in tag: String) -> String? {
        matches(#"\b\#(name)\s*=\s*(?:"([^"]*)"|'([^']*)')"#, in: tag).first.map { $0[1].isEmpty ? $0[2] : $0[1] }
    }

    private static let entities: [String: String] = [
        "nbsp": " ", "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "aacute": "á", "eacute": "é", "iacute": "í", "oacute": "ó", "uacute": "ú", "ntilde": "ñ", "uuml": "ü",
        "Aacute": "Á", "Eacute": "É", "Iacute": "Í", "Oacute": "Ó", "Uacute": "Ú", "Ntilde": "Ñ", "Uuml": "Ü",
    ]

    static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var rest = text[...]
        while let amp = rest.firstIndex(of: "&") {
            result += rest[..<amp]
            let after = rest[rest.index(after: amp)...]
            if let semi = after.prefix(10).firstIndex(of: ";") {
                let name = String(after[..<semi])
                var scalar: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    scalar = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else if name.hasPrefix("#") {
                    scalar = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else {
                    scalar = entities[name]
                }
                if let scalar {
                    result += scalar
                    rest = after[after.index(after: semi)...]
                    continue
                }
            }
            result += "&"
            rest = after
        }
        return result + rest
    }

    private static var cache: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    private static func matches(_ pattern: String, in text: String) -> [[String]] {
        lock.lock()
        let regex = cache[pattern] ?? (try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]))
        cache[pattern] = regex
        lock.unlock()
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
            (0..<match.numberOfRanges).map { index in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
        }
    }
}

// MARK: páginas

enum MiUVParse {
    /// Busca el id que termina en `_<pattern>` (expresión regular, sin distinguir mayúsculas).
    private static func value(_ labels: [String: String], _ pattern: String) -> String {
        labels.first { $0.key.range(of: "_\(pattern)$", options: [.regularExpression, .caseInsensitive]) != nil }?.value ?? ""
    }

    private static func indices(_ labels: [String: String], _ pattern: String) -> [Int] {
        let regex = try! NSRegularExpression(pattern: "_\(pattern)_(\\d+)$", options: .caseInsensitive)
        return Set(labels.keys.compactMap { key -> Int? in
            let ns = key as NSString
            guard let match = regex.firstMatch(in: key, range: NSRange(location: 0, length: ns.length)) else { return nil }
            return Int(ns.substring(with: match.range(at: match.numberOfRanges - 1)))
        }).sorted()
    }

    static func card(_ html: String) -> MiUVCard {
        let labels = MiUVHTML.labels(html)
        return MiUVCard(name: value(labels, "lblNombreE"), program: value(labels, "lblPrograma"),
                        campus: value(labels, "lblCampus"), enrollment: value(labels, "lblMatricula"),
                        validity: value(labels, "lblVigencia"),
                        photo: MiUVHTML.imageData(html, idSuffix: "imgFoto2"),
                        qr: MiUVHTML.imageData(html, idSuffix: "imagen"))
    }

    private static let days = ["Lunes", "Martes", "Mi.rcoles", "Jueves", "Viernes", "S.bado", "Domingo"]

    static func schedule(_ html: String) -> [MiUVClass] {
        let labels = MiUVHTML.labels(html)
        return indices(labels, "dlHorario_lblCampoExp").map { index in
            let prefix = "dlHorariosDias_\(index)_"
            var sessions: [MiUVSession] = []
            for (offset, day) in days.enumerated() {
                for panel in indices(labels, prefix + "lblCampo" + day) {
                    let time = value(labels, "\(prefix)lblCampo\(day)_\(panel)")
                    guard !time.isEmpty else { continue }
                    let email = value(labels, "\(prefix)lblCorreo_\(panel)")
                    sessions.append(MiUVSession(
                        weekday: offset + 1, time: time,
                        building: value(labels, "\(prefix)lblCampoEdificio_\(panel)"),
                        room: value(labels, "\(prefix)lblCampoSalon_\(panel)"),
                        teacher: value(labels, "\(prefix)lblCampoAcademico_\(panel)"),
                        email: email.replacingOccurrences(of: #"^Correo:\s*"#, with: "", options: .regularExpression)))
                }
            }
            return MiUVClass(name: value(labels, "dlHorario_lblCampoExp_\(index)"),
                             nrc: value(labels, "dlHorario_lblCampoNRC_\(index)"),
                             credits: value(labels, "dlHorario_lblCampoCreditos_\(index)"),
                             modality: value(labels, "dlHorario_lblModalidad_\(index)"),
                             situation: value(labels, "dlHorario_lblCampoSituacion_\(index)"),
                             sessions: sessions.sorted { ($0.weekday, $0.start) < ($1.weekday, $1.start) })
        }
    }

    static func progress(_ html: String) -> MiUVProgress? {
        let labels = MiUVHTML.labels(html)
        guard let total = Int(value(labels, "lblCreProgram")) else { return nil }
        let areas = ["Bg", "Id", "Fd", "Ft", "El"].compactMap { key -> MiUVProgress.Area? in
            guard let required = Int(value(labels, "lbl\(key)CrMin")) else { return nil }
            let name = [value(labels, "lblTiArea\(key)"), value(labels, "lbltituTile\(key)")]
                .filter { !$0.isEmpty }.joined(separator: " ")
            return .init(name: name.localizedCapitalized, required: required,
                         earned: Int(value(labels, "lbl\(key)CrOb")) ?? 0,
                         percent: Int(value(labels, "lbl\(key)Por").filter(\.isNumber)) ?? 0)
        }
        return MiUVProgress(total: total, earned: Int(value(labels, "lblCreObt")) ?? 0,
                            remaining: Int(value(labels, "lblCreXcu")) ?? 0, areas: areas)
    }

    static func grades(_ html: String) -> [MiUVGrade] {
        let labels = MiUVHTML.labels(html)
        return indices(labels, "dlCalifica_lblMateria").map { index in
            let field = { (name: String) in value(labels, "dlCalifica_\(name)_\(index)") }
            let grade = field("lblCalifica")
            return MiUVGrade(course: field("lblMateria"), grade: grade.isEmpty ? nil : grade,
                             status: grade.isEmpty ? field("lblError") : "",
                             inKardex: field("lblCar").uppercased() == "SI", date: field("lblFechaAprob"),
                             attempt: field("lblInscripci.n"), exam: field("lblModoExa"), credits: field("lblCreditos"))
        }
    }

    static func exams(_ html: String) -> [MiUVExam] {
        MiUVHTML.rows(html, tableSuffix: "gvCalendario").compactMap { cells in
            guard let nrc = cells["colNrc"], !nrc.isEmpty else { return nil }
            return MiUVExam(nrc: nrc, course: cells["colEEd"] ?? "", teacher: cells["colAca"] ?? "",
                            ordinary: cells["colFe"] ?? "", ordinaryTime: cells["colHi"] ?? "",
                            extraordinary: cells["coleFe"] ?? "", title: cells["coltFe"] ?? "",
                            building: cells["colEdA"] ?? "", room: cells["colSalA"] ?? "")
        }
    }
}

// MARK: cliente

/// Cada instancia tiene sus propias cookies, en memoria. Se crea una por consulta.
///
/// El acceso empieza en dsia.uv.mx. Con la contraseña aceptada, MiUV redirige a
/// `login.aspx` de otro servidor (dsiapes.uv.mx, verificado el 6/11/2026), que pasa la
/// sesión al escritorio `smutiles.aspx`. Las páginas escolares solo responden en ese
/// servidor final; en los demás redirigen a `errorpage.html`.
final class MiUVClient: @unchecked Sendable {
    static let loginURL = URL(string: "https://dsia.uv.mx/miuv/escritorio/login.aspx")!
    static let hosts: Set<String> = ["dsia.uv.mx", "dsiapes.uv.mx"]
    static let pages = ["szicred.aspx", "szihorc.aspx", "szipalc.aspx", "szibec.aspx", "szipaca2.aspx"]

    /// Portal escolar del servidor que atiende la sesión.
    private(set) var portal = URL(string: "https://dsia.uv.mx/MIUV/portales/estudiantes/")!
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session { self.session = session }
        else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.timeoutIntervalForRequest = 30
            self.session = URLSession(configuration: configuration, delegate: MiUVRedirects(), delegateQueue: nil)
        }
    }

    func signIn(user: String, password: String) async throws {
        portal = URL(string: "https://dsia.uv.mx/MIUV/portales/estudiantes/")!
        let form = try await get(Self.loginURL, allowLogin: true)
        var fields = MiUVHTML.hiddenFields(form)
        guard fields.contains(where: { $0.name == "__VIEWSTATE" && !$0.value.isEmpty }),
              fields.contains(where: { $0.name == "__EVENTVALIDATION" && !$0.value.isEmpty }) else {
            throw MiUVError.unexpected
        }
        // El formulario manda navegador y dispositivo; el servidor los registra.
        let device = ["hdmNavega": "Safari", "hdmSO": "iOS", "hdmDispo": "Mobile", "hdmModCel": "iPhone"]
        fields = fields.map { ($0.name, device[$0.name] ?? $0.value) }
        fields += [("txtUser", user), ("txtPassword", password), ("btnValidacion", "Iniciar sesión")]
        var response = try await post(Self.loginURL, fields: fields, signingIn: true).1
        // Con datos incorrectos MiUV devuelve otra vez el formulario, sin redirección.
        // Con datos correctos, la cadena de acceso termina en el escritorio del servidor
        // que atiende la sesión. La app la sigue paso a paso y solo dentro de `hosts`.
        for _ in 0..<5 {
            guard (300..<400).contains(response.statusCode), let target = Self.redirectTarget(response) else { break }
            guard Self.allowsSignIn(target) else {
                throw MiUVError.redirected(Self.hosts.contains(target.host?.lowercased() ?? "") ? target.path : target.host ?? target.path)
            }
            response = try await raw(URLRequest(url: target)).1
        }
        if (300..<400).contains(response.statusCode) { throw MiUVError.unexpected }
        guard response.statusCode == 200 else { throw MiUVError.http(response.statusCode) }
        if let url = response.url, let host = url.host?.lowercased(), Self.hosts.contains(host), !Self.isLogin(url) {
            portal = URL(string: "https://\(host)/MIUV/portales/estudiantes/")!
        }
        // Una página del portal confirma la sesión: sin ella redirige a login.aspx.
        do { _ = try await page("szicred.aspx") } catch MiUVError.expired { throw MiUVError.invalidCredentials }
    }

    func load() async throws -> MiUVSnapshot {
        var snapshot = MiUVSnapshot()
        let card = MiUVParse.card(try await page("szicred.aspx"))
        guard !card.name.isEmpty, !card.enrollment.isEmpty else { throw MiUVError.unexpected }
        snapshot.card = card
        snapshot.classes = MiUVParse.schedule(try await page("szihorc.aspx"))
        snapshot.progress = MiUVParse.progress(try await page("szipalc.aspx"))
        snapshot.exams = MiUVParse.exams(try await page("szibec.aspx"))
        snapshot.periods = try await periods()
        // El horario recorta los nombres largos; Calificaciones los trae completos.
        let full = snapshot.periods.flatMap(\.grades).map(\.course)
        for index in snapshot.classes.indices where !snapshot.classes[index].nrc.isEmpty {
            let prefix = snapshot.classes[index].nrc + "-"
            if let name = full.first(where: { $0.hasPrefix(prefix) }) { snapshot.classes[index].name = String(name.dropFirst(prefix.count)) }
        }
        snapshot.updated = Date()
        return snapshot
    }

    /// El periodo actual llega con la página; los anteriores se piden cambiando el selector.
    private func periods() async throws -> [MiUVPeriod] {
        let url = portal.appendingPathComponent("szipaca2.aspx")
        let html = try await get(url)
        guard let select = MiUVHTML.select(html, idSuffix: "ddlPeriodo") else {
            return [MiUVPeriod(id: "", name: "Periodo actual", grades: MiUVParse.grades(html))]
        }
        var periods: [MiUVPeriod] = []
        for option in select.options {
            if option.selected {
                periods.append(.init(id: option.value, name: option.text, grades: MiUVParse.grades(html)))
                continue
            }
            var fields = MiUVHTML.hiddenFields(html).filter { $0.name != "__EVENTTARGET" }
            fields += [("__EVENTTARGET", select.name), (select.name, option.value)]
            let (data, response) = try await post(url, fields: fields)
            if Self.endsSession(response.url) { throw MiUVError.expired }
            periods.append(.init(id: option.value, name: option.text, grades: MiUVParse.grades(String(decoding: data, as: UTF8.self))))
        }
        return periods
    }

    private func page(_ name: String) async throws -> String {
        try await get(portal.appendingPathComponent(name))
    }

    private func raw(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var request = request
        request.applyTaskQoS()
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw MiUVError.unexpected }
        return (data, http)
    }

    private func get(_ url: URL, allowLogin: Bool = false) async throws -> String {
        let (data, http) = try await raw(URLRequest(url: url))
        try Self.check(http)
        if !allowLogin, Self.endsSession(http.url) { throw MiUVError.expired }
        return String(decoding: data, as: UTF8.self)
    }

    private func post(_ url: URL, fields: [(String, String)], signingIn: Bool = false) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Self.encode(fields).utf8)
        let (data, http) = try await raw(request)
        // `signIn` sigue la redirección del acceso paso a paso.
        if signingIn, (300..<400).contains(http.statusCode) { return (data, http) }
        try Self.check(http)
        return (data, http)
    }

    static func redirectTarget(_ http: HTTPURLResponse) -> URL? {
        http.value(forHTTPHeaderField: "Location").flatMap { URL(string: $0, relativeTo: http.url)?.absoluteURL }
    }

    /// Una redirección que llega aquí es una que `MiUVRedirects` no siguió.
    static func check(_ http: HTTPURLResponse) throws {
        if (300..<400).contains(http.statusCode) {
            guard let target = redirectTarget(http) else { throw MiUVError.http(http.statusCode) }
            let known = hosts.contains(target.host?.lowercased() ?? "")
            if known, endsSession(target) { throw MiUVError.expired }
            throw MiUVError.redirected(known ? target.path : target.host ?? target.path)
        }
        guard http.statusCode == 200 else { throw MiUVError.http(http.statusCode) }
        guard allows(http.url) else { throw MiUVError.unexpected }
    }

    private static func secure(_ url: URL?) -> String? {
        guard let url, url.scheme == "https", let host = url.host?.lowercased(), hosts.contains(host),
              url.port == nil || url.port == 443 else { return nil }
        return url.standardized.path.lowercased()
    }

    /// Lo que se sigue o se acepta en cualquier consulta: el acceso y las cinco páginas escolares.
    static func allows(_ url: URL?) -> Bool {
        guard let path = secure(url) else { return false }
        if path == loginURL.path.lowercased() { return true }
        return pages.contains { path == "/miuv/portales/estudiantes/\($0)" }
    }

    /// La cadena de acceso también pasa por el escritorio; ninguna otra consulta lo abre.
    static func allowsSignIn(_ url: URL) -> Bool {
        allows(url) || secure(url) == "/miuv/escritorio/smutiles.aspx"
    }

    static func isLogin(_ url: URL?) -> Bool {
        url?.path.lowercased().hasSuffix("login.aspx") == true
    }

    /// `login.aspx` o `errorpage.html`: no hay sesión en ese servidor.
    static func endsSession(_ url: URL?) -> Bool {
        isLogin(url) || url?.path.lowercased().hasSuffix("/errorpage.html") == true
    }

    static func encode(_ fields: [(String, String)]) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return fields.map { name, value in
            "\(name.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }.joined(separator: "&")
    }
}

/// Sigue solo el acceso y las páginas escolares. El resto, incluido el escritorio,
/// llega como 302 a `MiUVClient`, que decide.
final class MiUVRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(MiUVClient.allows(request.url) ? request : nil)
    }
}
