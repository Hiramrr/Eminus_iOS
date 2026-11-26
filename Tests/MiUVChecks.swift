import Foundation

// Fixtures con la estructura real de MiUV (23/10/2026) y datos ficticios.

private let scheduleHTML = """
<span id="content_ctl00_dlHorario" class="dlHorario"><span>
 <div id="divTileHr" class="divTileHr">
  <div id="content_ctl00_dlHorario_divEncabezadoTile_0"><span id="content_ctl00_dlHorario_lblCampoExp_0" class="x">SERVICIO SOCIAL</span><br /></div>
  <span id="content_ctl00_dlHorario_dlHorariosDias_0" class="spDias"><span>
   <div id="content_ctl00_dlHorario_dlHorariosDias_0_divCollapse01_0">
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblAcademico_0">Académico. </span><span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCampoAcademico_0">PÉREZ LUNA ANA</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCorreo_0">Correo: aperez@uv.mx</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblMiercoles_0">Mi&#233;rcoles </span><span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCampoMiercoles_0">09:00-10:59</span><span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCampoII_0"></span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCampoEdificio_0">FEI</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblSalon_0">Salón </span><span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCampoSalon_0">F102</span>
   </div>
  </span><br /><span>
   <div id="content_ctl00_dlHorario_dlHorariosDias_0_divCollapse01_1" style="display:none;">
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCampoAcademico_1">PÉREZ LUNA ANA</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCorreo_1">Correo: aperez@uv.mx</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCampoLunes_1">07:00-08:59</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCampoEdificio_1">ECONEX</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_0_lblCampoSalon_1">AULA 106</span>
   </div>
  </span></span>
  <span id="content_ctl00_dlHorario_lblCampoNRC_0">22004</span>
  <span id="content_ctl00_dlHorario_lblCampoSituacion_0">ORDINARIO</span>
  <span id="content_ctl00_dlHorario_lblCampoDireccion_0" class="lblDireccion">AV. XALAPA <BR /> 815</span>
  <span id="content_ctl00_dlHorario_lblModalidad_0">Presencial</span>
  <span id="content_ctl00_dlHorario_lblCampoCreditos_0">12</span><span id="content_ctl00_dlHorario_lblCreditos_0"> créditos</span>
 </div>
</span><span>
 <div id="divTileHr" class="divTileHr">
  <span id="content_ctl00_dlHorario_lblCampoExp_1">CIENCIA DE DATOS</span>
  <span id="content_ctl00_dlHorario_dlHorariosDias_1" class="spDias"><span>
   <div><span id="content_ctl00_dlHorario_dlHorariosDias_1_lblCampoAcademico_0">RUIZ SOTO LUIS</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_1_lblCampoJueves_0">09:00-10:59</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_1_lblCampoViernes_0">09:00-10:59</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_1_lblCampoEdificio_0">FEI</span>
    <span id="content_ctl00_dlHorario_dlHorariosDias_1_lblCampoSalon_0">F102</span></div>
  </span></span>
  <span id="content_ctl00_dlHorario_lblCampoNRC_1">22206</span>
  <span id="content_ctl00_dlHorario_lblCampoCreditos_1">6</span>
 </div>
</span></span>
"""

private func gradesHTML(period: String) -> String {
    let selected = { (value: String) in value == period ? " selected=\"selected\"" : "" }
    let rows = period == "202651" ? """
    <span id="content_wucCali_dlCalifica_lblMateria_0">49104-CIBERSEGURIDAD APLICADA</span>
    <span id="content_wucCali_dlCalifica_lblCalifica_0">10</span>
    <span id="content_wucCali_dlCalifica_lblCardex_0">Registrada en  C&Aacute;RDEX</span>
    <span id="content_wucCali_dlCalifica_lblCar_0">SI</span>
    <span id="content_wucCali_dlCalifica_lblFechaAprob_0">22/06/2026</span>
    <span id="content_wucCali_dlCalifica_lblInscripción_0">PRIMERA</span>
    <span id="content_wucCali_dlCalifica_lblModoExa_0">ORDINARIO</span>
    <span id="content_wucCali_dlCalifica_lblCreditos_0">9</span>
    """ : """
    <span id="content_wucCali_dlCalifica_lblMateria_0">22206-CIENCIA DE DATOS</span>
    <span id="content_wucCali_dlCalifica_lblError_0">Sin Calificar</span>
    <span id="content_wucCali_dlCalifica_lblCar_0"></span>
    <span id="content_wucCali_dlCalifica_lblInscripción_0">PRIMERA</span>
    <span id="content_wucCali_dlCalifica_lblCreditos_0">6</span>
    """
    return """
    <form method="post" action="./szipaca2.aspx" id="form1">
    <input type="hidden" name="__EVENTTARGET" id="__EVENTTARGET" value="" />
    <input type="hidden" name="__VIEWSTATE" id="__VIEWSTATE" value="vs+/=&amp;1" />
    <input type="hidden" name="ctl00$hdnApp" id="hdnApp" value="LOCAL" />
    <select name="ctl00$content$wucCali$ddlPeriodo" onchange="javascript:setTimeout(&#39;__doPostBack()&#39;, 0)" id="content_wucCali_ddlPeriodo">
     <option\(selected("202701")) value="202701">AGOSTO 2026 - ENERO 2027</option>
     <option\(selected("202651")) value="202651">FEBRERO - JULIO 2026</option>
    </select>
    \(rows)
    </form>
    """
}

private let progressHTML = """
<span id="content_wucAvan_lblCreProgram">360</span><span id="content_wucAvan_lblCreObt">292</span><span id="content_wucAvan_lblCreXcu">68</span>
<span id="content_wucAvan_lblTiAreaBg">AREA DE FORMACION BASICA</span><span id="content_wucAvan_lblTituTileBG">GENERAL</span>
<a id="content_wucAvan_lblBgPor" class="p">100%</a>
<span id="content_wucAvan_lblBgCrMin">20</span><span id="content_wucAvan_lblBgCrOb">20</span><span id="content_wucAvan_lblBgCub">0</span>
<span id="content_wucAvan_lbltituTileID">INICIACION A LA DISCIPLINA</span>
<a id="content_wucAvan_lblIdPor">100%</a><span id="content_wucAvan_lblIdCrMin">57</span><span id="content_wucAvan_lblIdCrOb">57</span>
<span id="content_wucAvan_lblTiAreaFD">AREA DE FORMACION DISCIPLINARIA</span><span id="content_wucAvan_lbltituTileFD"></span>
<a id="content_wucAvan_lblFdPor">92%</a><span id="content_wucAvan_lblFdCrMin">213</span><span id="content_wucAvan_lblFdCrOb">197</span>
"""

// PNG de 1×1.
private let pixel = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="

private let cardHTML = """
<img id="content_imgFoto2" class="foto" src="data:image/jpeg;charset=utf-8;base64,\(pixel)" />
<span id="content_lblNombreE">Alex Ejemplo P&eacute;rez</span><span id="content_lblPrograma">Ingeniería de Software</span>
<span id="content_lblCampus">Xalapa</span><span id="content_lblMatricula">S00000000</span><span id="content_lblVigencia">AGO-ENE 2027</span>
<img id="content_imagen" src="data:image/jpeg;charset=utf-8;base64,\(pixel)">
"""

private let examsHTML = """
<table class="tb-calen" id="content_wucCalenExam_gvCalendario">
<tbody><tr><th scope="col">&nbsp;</th></tr>
<tr class="fila1"><td class="colNrc">48913</td><td class="colEEd">DESARROLLO MOVIL </td><td class="colFe">11/06/2026</td><td class="colHi">&nbsp;</td><td class="coleFe">19/06/2026</td><td class="coltFe">26/06/2026</td><td class="colEdA">FEI</td><td class="colSalA">F102</td><td class="colAca">ANA  PÉREZ</td></tr>
<tr class="fila2"><td class="colNrc">22004</td><td class="colEEd">SERVICIO SOCIAL</td><td class="colFe">&nbsp;</td><td class="colAca">LUIS RUIZ</td></tr>
</tbody></table>
"""

private let loginHTML = """
<form method="post" action="./login.aspx" id="form1">
<input type="hidden" name="__VIEWSTATE" id="__VIEWSTATE" value="abc+/=" />
<input type="hidden" name="__EVENTVALIDATION" id="__EVENTVALIDATION" value="ev" />
<input type="hidden" name="hdmNavega" id="hdmNavega" value="" />
<input name="txtUser" type="text" maxlength="30" id="txtUser" />
<input name="txtPassword" type="password" id="txtPassword" />
<input type="submit" name="btnValidacion" value="Iniciar sesión" id="btnValidacion" />
</form>
"""

private final class MiUVHTTP: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    nonisolated(unsafe) static var responder: (URLRequest) -> (Int, URL?, String) = { _ in (500, nil, "") }
    nonisolated(unsafe) static var log: [String] = []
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
        Self.lock.lock()
        let server = request.url!.host == "dsiapes.uv.mx" ? "pes:" : ""
        Self.log.append("\(request.httpMethod ?? "GET") \(server)\(request.url!.lastPathComponent)")
        let reply = Self.responder(request)
        Self.lock.unlock()
        // Un 302 detenido conserva Location; el 200 puede simular una redirección ya seguida.
        let redirect = reply.0 == 302
        let headers = redirect ? ["Location": reply.1!.absoluteString] : [:]
        let response = HTTPURLResponse(url: redirect ? request.url! : reply.1 ?? request.url!,
                                       statusCode: reply.0, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(reply.2.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() { }
}

private func form(_ request: URLRequest) -> [String: String] {
    let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
    var result: [String: String] = [:]
    for pair in body.split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? "" }
        result[parts[0]] = parts.count > 1 ? parts[1] : ""
    }
    return result
}

@main
struct MiUVChecks {
    @MainActor
    static func main() async throws {
        // Lectura del HTML
        let labels = MiUVHTML.labels(scheduleHTML)
        assert(labels["content_ctl00_dlHorario_dlHorariosDias_0_lblCampoAcademico_0"] == "PÉREZ LUNA ANA", "un span anidado no se traga a los de dentro")
        assert(labels["content_ctl00_dlHorario_dlHorariosDias_0_lblMiercoles_0"] == "Miércoles")
        assert(labels["content_ctl00_dlHorario_lblCampoDireccion_0"] == "AV. XALAPA 815")
        assert(labels["content_ctl00_dlHorario_dlHorariosDias_0"] == nil)
        assert(MiUVHTML.decode("a&amp;b&nbsp;&#x41;&#233;&bogus; &") == "a&b Aé&bogus; &")

        let schedule = MiUVParse.schedule(scheduleHTML)
        assert(schedule.count == 2)
        assert(schedule[0].name == "SERVICIO SOCIAL" && schedule[0].nrc == "22004" && schedule[0].credits == "12")
        assert(schedule[0].modality == "Presencial" && schedule[0].situation == "ORDINARIO")
        assert(schedule[0].sessions.map(\.weekday) == [1, 3], "ordenadas por día")
        assert(schedule[0].sessions[1] == MiUVSession(weekday: 3, time: "09:00-10:59", building: "FEI", room: "F102",
                                                      teacher: "PÉREZ LUNA ANA", email: "aperez@uv.mx"))
        assert(schedule[0].sessions[0].room == "AULA 106" && schedule[0].sessions[0].start == 420 && schedule[0].sessions[0].end == 539)
        assert(schedule[1].sessions.map(\.weekday) == [4, 5] && schedule[1].sessions[0].email == "")

        var snapshot = MiUVSnapshot(classes: schedule)
        assert(snapshot.classes(on: 3).map(\.0.name) == ["SERVICIO SOCIAL"])
        assert(snapshot.classes(on: 6).isEmpty)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
        let friday = calendar.date(from: DateComponents(year: 2026, month: 10, day: 23, hour: 12))!
        assert(MiUVSnapshot.weekday(of: friday, calendar: calendar) == 5)
        assert(MiUVSnapshot.weekday(of: friday.addingTimeInterval(2 * 86_400), calendar: calendar) == 7)

        let local = Calendar.current
        let monday = local.date(from: DateComponents(year: 2026, month: 10, day: 19, hour: 8))!
        assert(snapshot.upcomingDay(now: monday)?.isToday == true)
        let afterMonday = local.date(bySettingHour: 9, minute: 0, second: 0, of: monday)!
        assert(snapshot.upcomingDay(now: afterMonday)?.weekday == 3, "tras la última clase busca el siguiente día con clases")
        let tuesday = local.date(byAdding: .day, value: 1, to: monday)!
        assert(snapshot.upcomingDay(now: tuesday)?.isTomorrow == true)
        let weekend = local.date(byAdding: .day, value: 5, to: monday)!
        assert(snapshot.upcomingDay(now: weekend)?.weekday == 1)
        assert(MiUVSnapshot().upcomingDay(now: monday) == nil)

        let current = MiUVParse.grades(gradesHTML(period: "202701"))
        assert(current == [MiUVGrade(course: "22206-CIENCIA DE DATOS", grade: nil, status: "Sin Calificar", inKardex: false,
                                     date: "", attempt: "PRIMERA", exam: "", credits: "6")])
        let past = MiUVParse.grades(gradesHTML(period: "202651"))
        assert(past[0].grade == "10" && past[0].inKardex && past[0].date == "22/06/2026" && past[0].status == "", "lblCar no confunde lblCardex")
        assert(MiUVPeriod(id: "p", name: "Periodo", grades: current).average == nil)
        assert(MiUVPeriod(id: "p", name: "Periodo", grades: past + current).average == 10, "las notas pendientes no cuentan como cero")

        let progress = MiUVParse.progress(progressHTML)!
        assert(progress.total == 360 && progress.earned == 292 && progress.remaining == 68)
        assert(progress.areas.map(\.name) == ["Area De Formacion Basica General", "Iniciacion A La Disciplina", "Area De Formacion Disciplinaria"])
        assert(progress.areas[2].percent == 92 && progress.areas[2].earned == 197 && progress.areas[2].required == 213)
        assert(MiUVParse.progress("<html></html>") == nil)

        let card = MiUVParse.card(cardHTML)
        assert(card.name == "Alex Ejemplo Pérez" && card.enrollment == "S00000000" && card.validity == "AGO-ENE 2027")
        assert(card.photo?.count == 70 && card.qr?.count == 70)

        let exams = MiUVParse.exams(examsHTML)
        assert(exams.count == 2)
        assert(exams[0].course == "DESARROLLO MOVIL" && exams[0].ordinary == "11/06/2026" && exams[0].ordinaryTime == "")
        assert(exams[0].extraordinary == "19/06/2026" && exams[0].title == "26/06/2026" && exams[0].room == "F102")
        assert(exams[1].ordinary == "")

        let select = MiUVHTML.select(gradesHTML(period: "202701"), idSuffix: "ddlPeriodo")!
        assert(select.name == "ctl00$content$wucCali$ddlPeriodo")
        assert(select.options.map(\.selected) == [true, false])
        assert(MiUVHTML.hiddenFields(gradesHTML(period: "202701")).first { $0.name == "__VIEWSTATE" }?.value == "vs+/=&1")
        assert(MiUVClient.encode([("a$b", "x+/= &ñ")]) == "a%24b=x%2B%2F%3D%20%26%C3%B1")

        // Cliente: acceso, páginas y cambio de periodo
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MiUVHTTP.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        var signedIn = false
        var loginRedirects = false
        // Location del 302 que sigue al acceso correcto; puede ser relativa.
        var loginRedirect = "https://dsia.uv.mx/MIUV/Escritorio/smutiles.aspx"
        // Destino al que redirige el portal con la sesión iniciada, o nada.
        var portalRedirect: String?
        // Como MiUV real: las páginas escolares solo responden en dsiapes y en dsia mandan a errorpage.
        var onlyPes = false
        MiUVHTTP.responder = { request in
            assert(MiUVClient.hosts.contains(request.url!.host!) && request.url!.scheme == "https")
            let page = request.url!.lastPathComponent
            let pes = request.url!.host == "dsiapes.uv.mx"
            if pes, page == "login.aspx" { return (302, URL(string: "https://dsiapes.uv.mx/MIUV/Escritorio/smutiles.aspx"), "") }
            if page.lowercased() == "smutiles.aspx" { return (200, nil, "<html>escritorio</html>") }
            if page == "login.aspx" {
                if request.httpMethod == "POST" {
                    let fields = form(request)
                    assert(fields["__VIEWSTATE"] == "abc+/=" && fields["__EVENTVALIDATION"] == "ev")
                    assert(fields["txtUser"] == "zs00000000" && fields["btnValidacion"] == "Iniciar sesión")
                    assert(fields["hdmNavega"] == "Safari")
                    signedIn = fields["txtPassword"] == "correcta"
                    if signedIn, loginRedirects {
                        return (302, URL(string: loginRedirect), "")
                    }
                }
                return (200, nil, loginHTML)
            }
            guard signedIn else { return (200, MiUVClient.loginURL, loginHTML) }
            if let portalRedirect { return (302, URL(string: portalRedirect), "") }
            if onlyPes, !pes { return (302, URL(string: "https://dsia.uv.mx/MIUV/Portales/errorpage.html"), "") }
            switch page {
            case "szicred.aspx": return (200, nil, cardHTML)
            case "szihorc.aspx": return (200, nil, scheduleHTML)
            case "szipalc.aspx": return (200, nil, progressHTML)
            case "szibec.aspx": return (200, nil, examsHTML)
            case "szipaca2.aspx":
                guard request.httpMethod == "POST" else { return (200, nil, gradesHTML(period: "202701")) }
                let fields = form(request)
                assert(fields["__EVENTTARGET"] == "ctl00$content$wucCali$ddlPeriodo")
                assert(fields["__VIEWSTATE"] == "vs+/=&1" && fields["ctl00$hdnApp"] == "LOCAL")
                return (200, nil, gradesHTML(period: fields["ctl00$content$wucCali$ddlPeriodo"] ?? ""))
            default: return (404, nil, "")
            }
        }

        do {
            try await MiUVClient(session: session).signIn(user: "zs00000000", password: "mala")
            assertionFailure("una contraseña incorrecta debe fallar")
        } catch MiUVError.invalidCredentials { }

        MiUVHTTP.log = []
        let client = MiUVClient(session: session)
        try await client.signIn(user: "zs00000000", password: "correcta")
        snapshot = try await client.load()
        assert(MiUVHTTP.log == ["GET login.aspx", "POST login.aspx", "GET szicred.aspx", "GET szicred.aspx", "GET szihorc.aspx",
                                "GET szipalc.aspx", "GET szibec.aspx", "GET szipaca2.aspx", "POST szipaca2.aspx"], "\(MiUVHTTP.log)")
        assert(snapshot.card?.name == "Alex Ejemplo Pérez" && snapshot.classes.count == 2 && snapshot.progress?.earned == 292)
        assert(snapshot.periods.map(\.id) == ["202701", "202651"])
        assert(snapshot.periods[1].grades.first?.grade == "10")
        assert(snapshot.classes.map(\.name) == ["SERVICIO SOCIAL", "CIENCIA DE DATOS"], "nombre completo desde Calificaciones")

        // El acceso sigue la redirección al escritorio y consulta el portal de ese servidor.
        loginRedirects = true
        MiUVHTTP.log = []
        try await client.signIn(user: "zs00000000", password: "correcta")
        assert(MiUVHTTP.log == ["GET login.aspx", "POST login.aspx", "GET smutiles.aspx", "GET szicred.aspx"], "\(MiUVHTTP.log)")
        for destination in ["/MIUV/escritorio/SMUTILES.aspx", "smutiles.aspx?id=1"] {
            loginRedirect = destination
            MiUVHTTP.log = []
            try await client.signIn(user: "zs00000000", password: "correcta")
            assert(MiUVHTTP.log.count == 4 && MiUVHTTP.log[2].lowercased() == "get smutiles.aspx", "\(destination): \(MiUVHTTP.log)")
        }

        // MiUV real (6/11/2026): el acceso manda a dsiapes.uv.mx y solo ahí responden las páginas.
        loginRedirect = "https://dsiapes.uv.mx/MIUV/Escritorio/login.aspx?t=1"
        onlyPes = true
        MiUVHTTP.log = []
        let pesClient = MiUVClient(session: session)
        try await pesClient.signIn(user: "zs00000000", password: "correcta")
        assert(pesClient.portal.host == "dsiapes.uv.mx")
        assert(MiUVHTTP.log == ["GET login.aspx", "POST login.aspx", "GET pes:login.aspx", "GET pes:smutiles.aspx", "GET pes:szicred.aspx"],
               "\(MiUVHTTP.log)")
        let pesSnapshot = try await pesClient.load()
        assert(pesSnapshot.periods.count == 2 && pesSnapshot.classes.count == 2)
        assert(MiUVHTTP.log.dropFirst(5).allSatisfy { $0.contains("pes:") }, "todas las páginas en el servidor de la sesión: \(MiUVHTTP.log)")
        // En el primer servidor las páginas mandan a errorpage.html: la sesión no está ahí.
        do { _ = try await client.load(); assertionFailure("errorpage es una sesión terminada") } catch MiUVError.expired { }
        onlyPes = false

        // Un destino fuera del acceso, del escritorio o por HTTP no se consulta.
        for (destination, path) in [("/MIUV/Escritorio/Default.aspx", "/MIUV/Escritorio/Default.aspx"),
                                    ("http://dsia.uv.mx/MIUV/escritorio/smutiles.aspx", "/MIUV/escritorio/smutiles.aspx"),
                                    ("https://otro.example/MIUV/Escritorio/login.aspx", "otro.example")] {
            loginRedirect = destination
            MiUVHTTP.log = []
            do {
                try await client.signIn(user: "zs00000000", password: "correcta")
                assertionFailure("\(destination) no se sigue")
            } catch MiUVError.redirected(let reported) { assert(reported == path, "\(destination): \(reported)") }
            assert(MiUVHTTP.log == ["GET login.aspx", "POST login.aspx"], "\(destination): \(MiUVHTTP.log)")
        }
        loginRedirect = "https://dsia.uv.mx/MIUV/Escritorio/smutiles.aspx"

        // Si el portal redirige fuera de las páginas permitidas, el error nombra la ruta
        // sin consultarla y no culpa a la contraseña.
        portalRedirect = "/MIUV/Escritorio/smutiles.aspx?token=secreto"
        MiUVHTTP.log = []
        do {
            try await client.signIn(user: "zs00000000", password: "correcta")
            assertionFailure("el portal redirigido no confirma la sesión")
        } catch MiUVError.redirected(let path) {
            assert(path == "/MIUV/Escritorio/smutiles.aspx", "solo la ruta, sin la consulta: \(path)")
            assert(MiUVError.redirected(path).errorDescription?.contains("302") == false)
        }
        assert(MiUVHTTP.log == ["GET login.aspx", "POST login.aspx", "GET smutiles.aspx", "GET szicred.aspx"], "\(MiUVHTTP.log)")
        portalRedirect = "https://otro.example/x?y=1"
        do { _ = try await client.load(); assertionFailure("redirección a otro dominio") }
        catch MiUVError.redirected(let path) { assert(path == "otro.example") }
        // Un 302 al acceso que no se siguió es una sesión vencida.
        portalRedirect = "/MIUV/Escritorio/login.aspx?ReturnUrl=%2fMIUV"
        do { _ = try await client.load(); assertionFailure("sesión vencida") } catch MiUVError.expired { }
        portalRedirect = nil
        loginRedirects = false

        let redirects = MiUVRedirects()
        let task = session.dataTask(with: MiUVClient.loginURL)
        let redirectResponse = HTTPURLResponse(url: MiUVClient.loginURL, statusCode: 302, httpVersion: nil, headerFields: nil)!
        for destination in [
            "https://dsia.uv.mx/MIUV/Escritorio/smutiles.aspx",
            "https://otro.example/login.aspx",
            "http://dsia.uv.mx/MIUV/portales/estudiantes/szicred.aspx",
            "https://dsia.uv.mx:8443/MIUV/portales/estudiantes/szicred.aspx",
            "https://dsia.uv.mx/MIUV/portales/estudiantes/../szicred.aspx",
            "https://dsia.uv.mx/MIUV/portales/estudiantes/szigral.aspx"
        ] {
            redirects.urlSession(session, task: task, willPerformHTTPRedirection: redirectResponse,
                                 newRequest: URLRequest(url: URL(string: destination)!)) { request in
                assert(request == nil, "no sigue redirecciones fuera de las páginas autorizadas")
            }
        }
        for destination in [MiUVClient.loginURL, client.portal.appendingPathComponent("szihorc.aspx"),
                            URL(string: "https://dsiapes.uv.mx/MIUV/Escritorio/login.aspx?t=1")!,
                            URL(string: "https://dsiapes.uv.mx/MIUV/portales/estudiantes/szipaca2.aspx")!] {
            redirects.urlSession(session, task: task, willPerformHTTPRedirection: redirectResponse,
                                 newRequest: URLRequest(url: destination)) { request in
                assert(request?.url == destination, "conserva el retorno al acceso y las páginas escolares")
            }
        }

        let normalResponder = MiUVHTTP.responder
        MiUVHTTP.responder = { _ in (200, nil, "<html>Servicio no disponible</html>") }
        MiUVHTTP.log = []
        do {
            try await client.signIn(user: "zs00000000", password: "correcta")
            assertionFailure("un formulario desconocido no debe recibir la contraseña")
        } catch MiUVError.unexpected { }
        assert(MiUVHTTP.log == ["GET login.aspx"])
        MiUVHTTP.responder = normalResponder

        // Sesión vencida a mitad de la consulta
        signedIn = false
        do { _ = try await client.load(); assertionFailure("debe detectar login.aspx") } catch MiUVError.expired { }

        // Tienda: contraseña tecleada, caché por cuenta y borrado
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("miuv-checks-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = MiUVStore()
        store.vault = nil
        store.directory = directory
        store.makeClient = { MiUVClient(session: session) }
        store.connect(account: "a@uv.mx")
        await store.refreshIfStale()
        assert(store.needsPassword && store.snapshot == nil, "sin contraseña guardada la pide")
        await store.refresh(user: "zs00000000", password: "mala")
        assert(store.needsPassword && store.error == MiUVError.invalidCredentials.errorDescription)
        await store.refresh(user: "zs00000000", password: "correcta")
        assert(!store.needsPassword && store.error == nil && store.snapshot?.classes.count == 2)
        let cached = store.snapshot
        MiUVHTTP.responder = { request in
            if request.url?.lastPathComponent == "szicred.aspx" { return (200, nil, "<html>Servicio no disponible</html>") }
            return normalResponder(request)
        }
        await store.refresh()
        assert(store.snapshot == cached && store.error == MiUVError.unexpected.errorDescription,
               "una respuesta sin credencial no reemplaza el horario guardado por datos vacíos")
        MiUVHTTP.responder = normalResponder
        store.switchAccount()
        assert(store.needsPassword && store.snapshot == cached, "cambiar el acceso conserva la última consulta")
        MiUVHTTP.log = []
        await store.refreshIfStale()
        await store.refresh()
        assert(MiUVHTTP.log.isEmpty, "espera otra contraseña sin reutilizar el acceso anterior")
        await store.refresh(user: "zs00000000", password: "correcta")
        assert(!store.needsPassword && store.error == nil)
        store.connect(account: "b@uv.mx")
        assert(store.snapshot == nil, "otra cuenta no ve el horario")
        store.connect(account: "a@uv.mx")
        assert(store.snapshot?.classes.count == 2, "se lee de disco")
        store.forget()
        store.connect(account: "a@uv.mx")
        assert(store.snapshot == nil, "cerrar sesión borra la copia")

        let demo = MiUVStore(sample: true, signedOut: true)
        assert(demo.needsPassword && demo.snapshot == nil)
        await demo.refresh(user: "ejemplo", password: "ejemplo")
        assert(!demo.needsPassword && demo.snapshot != nil)

        print("MiUV: todo correcto")
    }
}
