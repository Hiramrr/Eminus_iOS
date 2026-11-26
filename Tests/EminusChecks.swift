// Pruebas de la API y del almacén con respuestas controladas. Compilar y correr en la Mac:
//
//   swiftc -parse-as-library Sources/Core/Models.swift Sources/Core/EminusAPI.swift Sources/Core/NetworkQoS.swift Sources/Core/EminusText.swift \
//     Sources/Core/CampusCache.swift Sources/Core/CampusStore.swift Tests/EminusChecks.swift -o /tmp/eminus-glass-api && /tmp/eminus-glass-api

import Foundation

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func enter() { lock.lock(); count += 1; lock.unlock() }
    var total: Int { lock.lock(); defer { lock.unlock() }; return count }
}

final class MockEminus: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    private static var responder: (URLRequest) -> (Int, String, UInt64) = { _ in (500, "{}", 0) }
    private var responseTask: Task<Void, Never>?

    static func respond(_ block: @escaping (URLRequest) -> (Int, String, UInt64)) {
        lock.lock(); defer { lock.unlock() }
        responder = block
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.lock()
        let reply = Self.responder(request)
        Self.lock.unlock()
        responseTask = Task {
            do { try await Task.sleep(nanoseconds: reply.2) } catch { return }
            guard !Task.isCancelled else { return }
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: reply.0,
                               httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(reply.1.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
    override func stopLoading() { responseTask?.cancel() }
}

@main
struct EminusChecks {
    @MainActor static func main() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockEminus.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let api = EminusAPI(session: session)
        let courses = #"{"contenido":[{"curso":{"idCurso":12,"nombre":"Redes","fechaTerminoEpoch":4070908800,"esFavorito":true}},{"curso":{"idCurso":"15","nombre":"Anterior","fechaTerminoEpoch":1}},{"curso":{"idCurso":99,"nombre":"Archivado","archivado":true}}]}"#
        let rows = #"{"contenido":[{"idActividad":7,"titulo":"Reporte","fechaTerminoEpoch":"1900000000","fechaProrrogaEpoch":1900000300,"fechaEntrega":"0001-01-01","visible":1,"calificacion":null},{"idActividad":"8","titulo":"Revisada","fechaEntrega":"2026-10-20","fechaTermino":"2026-10-22","visible":true,"calificacion":"9,5","valor":"10"},{"idActividad":9,"titulo":"Oculta","visible":"0"},{"idActividad":"../bad","titulo":"Inválida"}]}"#
        MockEminus.respond { request in
            assert(request.url!.host == "eminus.uv.mx")
            assert(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture")
            if request.url!.path.hasSuffix("getAllCourses") { return (200, courses, 0) }
            if request.url!.path.contains("getActividadEstudiante/") {
                return (200, #"{"contenido":{"descripcion":"<p>Real &amp; legible</p>","archivosActsConTamano":[{"nombre":"reporte.pdf"}]}}"#, 0)
            }
            return (200, rows, 0)
        }
        let parsed = try await api.courses(token: "fixture")
        assert(parsed.count == 2 && parsed[0].id == "12" && parsed[0].favorite && !parsed[1].current)
        assert(parsed.allSatisfy { $0.teacher.isEmpty })
        let activities = try await api.activities(courseID: "12", token: "fixture")
        assert(activities.count == 2 && activities[0].id == "12-7" && activities[0].serverID == "7")
        assert(activities[0].deadline.timeIntervalSince1970 == 1900000300 && !activities[0].submitted)
        assert(activities[1].submitted && activities[1].grade == 9.5 && !activities[1].hasDeadline)
        let other = try await api.activities(courseID: "15", token: "fixture")
        assert(Set((activities + other).map(\.id)).count == 4)
        let content = try await api.content(for: activities[0], token: "fixture")
        assert(content.files == ["reporte.pdf"] && EminusText.plain(content.description) == "Real & legible")
        assert(EminusText.plain("<script>secret()</script><p>A<br>B</p><style>bad</style>") == "A\nB")
        assert(EminusText.plain("Pr&aacute;ctica de espa&#241;ol, c&#xF3;digo &amp;lt;") == "Práctica de español, código &lt;")
        assert(EminusAPI.identifier("12/3") == nil && EminusAPI.identifier("0") == nil)
        assert(EminusAPI.identifier("12345678901234567890") == nil && EminusAPI.identifier("１２") == nil)
        assert(EminusAPI.date("NaN") == nil && EminusAPI.date(0) == nil)
        do { _ = try await api.activities(courseID: "../bad", token: "fixture"); assertionFailure() }
        catch EminusError.invalidResponse {}

        MockEminus.respond { request in
            if request.url!.path.contains("getIntegrantesRes/12/1") {
                return (200, #"[{"nombre":"ANA","paterno":"DE LA CRUZ","materno":"LÓPEZ","idTipoPerfil":1},{"nombre":"LUIS","paterno":"PÉREZ","materno":null,"idTipoPerfil":1}]"#, 0)
            }
            if request.url!.path.hasSuffix("getUsuario") {
                return (200, #"{"nombre":"ANA MARÍA","paterno":"DE LA CRUZ","materno":"LÓPEZ","correo":"prueba@example.org","ruta":"\\profiles\\avatar.png"}"#, 0)
            }
            if request.url!.path.hasSuffix("avatar.png") {
                assert(request.value(forHTTPHeaderField: "Authorization") == nil)
                return (200, "fixture-photo", 0)
            }
            return (200, #"{"contenido":[{"idActividad":1,"idEstado":0,"estadoEntrega":0,"fechaEntregaEpoch":1700000000},{"idActividad":2,"idEstado":1,"fechaEntregaEpoch":1700000000},{"idActividad":3,"estadoEntrega":3,"calificacion":0,"valor":5},{"idActividad":4,"estadoEntrega":null,"fechaEntrega":null}]}"#, 0)
        }
        let teachers = try await api.teachers(courseID: "12", token: "fixture")
        assert(teachers == "ANA DE LA CRUZ LÓPEZ, LUIS PÉREZ")
        let profile = try await api.profile(token: "fixture")
        assert(profile.firstName == "ANA MARÍA" && profile.fullName == "ANA MARÍA DE LA CRUZ LÓPEZ")
        assert(profile.photoURL?.absoluteString == "https://eminus.uv.mx/eminusapi/profiles/avatar.png")
        let photo = try await api.image(at: profile.photoURL!)
        assert(photo == Data("fixture-photo".utf8))
        assert(EminusAPI.mediaURL("/thumbnail/u/image.png")?.absoluteString == "https://eminus.uv.mx/eminusapi/thumbnail/u/image.png")
        assert(EminusAPI.mediaURL("../avatar.png") == nil && EminusAPI.mediaURL("https://other.example/a.png") == nil)
        let states = try await api.activities(courseID: "12", token: "fixture")
        assert(states.map(\.submitted) == [false, true, true, false], "Un borrador con fecha no cuenta como entregado")
        assert(states[2].grade == 0 && states[2].maximumGrade == 5)
        MockEminus.respond { _ in (404, #"{"codigo":404,"salida":"No se encontraron actividades"}"#, 0) }
        let empty = try await api.activities(courseID: "12", token: "fixture")
        assert(empty.isEmpty)
        MockEminus.respond { _ in (404, "{}", 0) }
        do { _ = try await api.activities(courseID: "12", token: "fixture"); assertionFailure() }
        catch EminusError.http(404) {}

        MockEminus.respond { request in
            if request.url!.path.hasSuffix("getAllCourses") { return (200, courses, 0) }
            if request.url!.path.contains("getActividadEstudiante/") {
                return (200, #"{"contenido":{"descripcion":"<p>Real &amp; legible</p>","archivosActsConTamano":[{"nombre":"reporte.pdf"}]}}"#, 0)
            }
            if request.url!.path.contains("getIntegrantesRes/") { return (200, "[]", 0) }
            return (200, rows, 0)
        }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("eminus-glass-checks-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = CampusCache(directory: directory)
        let suite = "glass-api-course-checks-\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let store = CampusStore(cache: cache, preferences: preferences)
        assert(!store.signedIn && store.courses.isEmpty && store.activities.isEmpty && !store.isSample)
        store.connect(account: "one", name: "Cuenta uno", username: "uno")
        await store.refresh(token: "fixture", api: api)
        assert(store.hasLoaded && store.syncError == nil && store.activities.count == 4 && store.lastUpdated != nil)
        assert(store.agenda().map(\.id) == ["12-7"])
        assert(store.coursesByID["12"]?.favorite == true && store.activitiesByID["12-8"]?.grade == 9.5)
        store.toggleReady(store.activitiesByID["12-7"]!)
        assert(store.agenda().isEmpty && store.agenda(.ready).map(\.id) == ["12-7"])
        let first = try await store.content(for: store.activitiesByID["12-7"]!, token: "fixture", api: api)
        assert(first.files == ["reporte.pdf"] && store.cachedContent(for: store.activitiesByID["12-7"]!) == first)
        let appearance = Course.Appearance(symbol: "leaf", color: "008080")
        store.setAppearance(appearance, for: "12")

        // La caché devuelve cursos, actividades y marcas sin consultar la red.
        let reopened = CampusStore(cache: cache, preferences: preferences)
        reopened.connect(account: "one", name: "Cuenta uno", username: "uno")
        assert(reopened.hasLoaded && reopened.activities.count == 4 && reopened.ready == ["12-7"] && !reopened.loading)
        assert(reopened.coursesByID["12"]?.appearance == appearance)
        let stranger = CampusStore(cache: cache)
        stranger.connect(account: "two", name: "Cuenta dos", username: "dos")
        assert(!stranger.hasLoaded && stranger.activities.isEmpty)

        let pastRequests = Counter()
        MockEminus.respond { request in
            if request.url!.path.hasSuffix("getAllCourses") { return (200, courses, 0) }
            if request.url!.path.contains("getActividadesEstudiante/15") { pastRequests.enter() }
            return (200, rows, 0)
        }
        await store.refresh(token: "fixture", api: api)
        assert(store.coursesByID["12"]?.appearance == appearance, "Actualizar desde la API conserva el icono y el color locales")
        assert(pastRequests.total == 0, "Los cursos anteriores se conservan sin volver a consultarlos ese día")
        store.pastRefreshInterval = -1
        await store.refresh(token: "fixture", api: api)
        assert(pastRequests.total == 1)

        MockEminus.respond { request in
            request.url!.path.hasSuffix("getAllCourses") ? (200, courses, 0) : (403, "{}", 0)
        }
        await store.refresh(token: "fixture", api: api)
        assert(store.failedCourseIDs == ["12", "15"] && store.syncError != nil && store.activities.count == 4)
        MockEminus.respond { request in
            request.url!.path.hasSuffix("getAllCourses") ? (200, courses, 0) : (401, "{}", 0)
        }
        await store.refresh(token: "fixture", api: api)
        assert(store.needsLogin && store.activities.count == 4)
        MockEminus.respond { _ in (401, "{}", 0) }
        await store.refresh(token: "fixture", api: api)
        assert(store.needsLogin && store.syncError != nil && !store.loading && store.activities.count == 4)

        // El perfil puede ser la única consulta que rechace el token: también pide uno nuevo.
        MockEminus.respond { request in
            if request.url!.path.hasSuffix("getAllCourses") { return (200, courses, 0) }
            if request.url!.path.hasSuffix("getUsuario") { return (401, "{}", 0) }
            return (200, rows, 0)
        }
        await store.refresh(token: "fixture", api: api)
        for _ in 0..<100 where !store.needsLogin { try await Task.sleep(nanoseconds: 5_000_000) }
        assert(store.needsLogin && store.rejectedToken == "fixture" && store.syncError == nil && store.activities.count == 4)

        // El nombre aparece sin esperar la foto; la foto llega después y se guarda.
        let photoReads = Counter()
        MockEminus.respond { request in
            if request.url!.path.hasSuffix("getAllCourses") { return (200, courses, 0) }
            if request.url!.path.hasSuffix("getUsuario") {
                return (200, #"{"nombre":"ANA","paterno":"RUIZ","ruta":"\\profiles\\nueva.png"}"#, 0)
            }
            if request.url!.path.hasSuffix("nueva.png") { photoReads.enter(); return (200, "fixture-photo", 400_000_000) }
            return (200, rows, 0)
        }
        await store.refresh(token: "fixture", api: api)
        for _ in 0..<40 where store.profile?.firstName != "ANA" { try await Task.sleep(nanoseconds: 5_000_000) }
        assert(!store.needsLogin && store.displayName == "Ana Ruiz" && store.photo == nil, "El nombre no espera la foto")
        for _ in 0..<200 where store.photo == nil { try await Task.sleep(nanoseconds: 5_000_000) }
        assert(store.photo == Data("fixture-photo".utf8) && cache.load(account: "one")?.photo == store.photo)
        await store.refresh(token: "fixture", api: api)
        assert(photoReads.total == 1 && store.photo != nil, "La misma foto no se vuelve a descargar")
        // Sin conexión con el perfil se conservan nombre y foto guardados.
        MockEminus.respond { request in
            request.url!.path.hasSuffix("getUsuario") ? (503, "{}", 0) : request.url!.path.hasSuffix("getAllCourses") ? (200, courses, 0) : (200, rows, 0)
        }
        await store.refresh(token: "fixture", api: api)
        try await Task.sleep(nanoseconds: 20_000_000)
        assert(store.displayName == "Ana Ruiz" && store.photo != nil && !store.needsLogin)
        MockEminus.respond { _ in (200, "{\"unexpected\":true}", 0) }
        do { _ = try await api.courses(token: "fixture"); assertionFailure() }
        catch EminusError.invalidResponse {}

        // Muchas materias: nunca más consultas a la vez que la ventana.
        let many = "{\"contenido\":[" + (1...14).map { "{\"curso\":{\"idCurso\":\($0),\"nombre\":\"Curso \($0)\"}}" }.joined(separator: ",") + "]}"
        let counter = Counter()
        MockEminus.respond { request in
            if request.url!.path.hasSuffix("getAllCourses") { return (200, many, 0) }
            if !request.url!.path.contains("getActividadesEstudiante/") { return (200, "[]", 0) }
            counter.enter()
            return (200, rows, 60_000_000)
        }
        let started = Date()
        await store.refresh(token: "fixture", api: api)
        assert(store.courses.count == 14 && store.activities.count == 28 && store.failedCourseIDs.isEmpty)
        assert(counter.total == 14 && Date().timeIntervalSince(started) < 0.7)

        let joined = CampusStore(cache: CampusCache(directory: directory.appendingPathComponent("joined")))
        joined.connect(account: "joined", name: "", username: "")
        let courseCalls = Counter(), activityCalls = Counter()
        let oneCourse = #"{"contenido":[{"curso":{"idCurso":12,"nombre":"Redes","nombreDocente":"Docente"}}]}"#
        MockEminus.respond { request in
            if request.url!.path.hasSuffix("getAllCourses") { courseCalls.enter(); return (200, oneCourse, 60_000_000) }
            if request.url!.path.hasSuffix("getUsuario") { return (200, #"{"nombre":"Perfil lento"}"#, 700_000_000) }
            if request.url!.path.contains("getActividadesEstudiante/") { activityCalls.enter(); return (200, rows, 60_000_000) }
            return (200, "[]", 0)
        }
        let beginJoined = Date()
        let owner = Task { await joined.refresh(token: "fixture", api: api) }
        try await Task.sleep(nanoseconds: 10_000_000)
        let waiter = Task { await joined.refresh(token: "fixture", api: api) }
        await owner.value
        await waiter.value
        assert(courseCalls.total == 1 && activityCalls.total == 1, "Las actualizaciones simultáneas comparten una consulta")
        assert(!joined.loading && joined.activities.count == 2 && Date().timeIntervalSince(beginJoined) < 0.5,
               "El perfil no retrasa la agenda ni los widgets")
        assert(joined.search("reporte").activities.count == 1)

        MockEminus.respond { request in
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer old" { return (200, oneCourse, 300_000_000) }
            if request.url!.path.hasSuffix("getAllCourses") {
                return (200, #"{"contenido":[{"curso":{"idCurso":12,"nombre":"Álgebra nueva","nombreDocente":"Ana Nueva"}}]}"#, 0)
            }
            if request.url!.path.hasSuffix("getUsuario") { return (200, #"{"nombre":"Ana"}"#, 0) }
            return (200, #"{"contenido":[{"idActividad":7,"titulo":"Ejercicio nuevo","fechaTerminoEpoch":1900000000}]}"#, 0)
        }
        let replaced = Task { await joined.refresh(token: "old", api: api) }
        try await Task.sleep(nanoseconds: 10_000_000)
        await joined.refresh(token: "new", api: api)
        await replaced.value
        assert(joined.activities.map(\.title) == ["Ejercicio nuevo"] && !joined.loading)
        assert(joined.search("redes").activities.isEmpty && joined.search("reporte").activities.isEmpty)
        assert(joined.search("ALGEBRA ejercicio").activities.count == 1 && joined.search("Ana Nueva").courses.count == 1)
        let unchangedRevision = joined.agendaRevision
        await joined.refresh(token: "new", api: api)
        assert(joined.agendaRevision == unchangedRevision, "Datos idénticos no vuelven a ordenar ni a invalidar la agenda")

        let afterWriteCalls = Counter(), deliveryReads = Counter()
        MockEminus.respond { request in
            if request.url!.path.hasSuffix("getAllCourses") { afterWriteCalls.enter(); return (200, oneCourse, 0) }
            if request.url!.path.hasSuffix("getUsuario") { return (200, #"{"nombre":"Ana"}"#, 0) }
            deliveryReads.enter()
            return (200, #"{"contenido":[{"idActividad":7,"titulo":"Entrega","idEstado":0,"fechaTerminoEpoch":1900000000}]}"#, 300_000_000)
        }
        let beforeWrite = Task { await joined.refresh(token: "new", api: api) }
        for _ in 0..<100 {
            if deliveryReads.total > 0 { break }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        assert(deliveryReads.total == 1)
        MockEminus.respond { request in
            if request.url!.path.hasSuffix("getAllCourses") { afterWriteCalls.enter(); return (200, oneCourse, 0) }
            if request.url!.path.hasSuffix("getUsuario") { return (200, #"{"nombre":"Ana"}"#, 0) }
            deliveryReads.enter()
            return (200, #"{"contenido":[{"idActividad":7,"titulo":"Entrega","idEstado":1,"fechaTerminoEpoch":1900000000}]}"#, 0)
        }
        await joined.refresh(token: "new", api: api, force: true)
        await beforeWrite.value
        assert(afterWriteCalls.total == 2 && deliveryReads.total == 2,
               "Después de guardar una entrega se necesita una consulta posterior a la escritura")
        assert(joined.activities.first?.submitted == true && joined.agenda().isEmpty)
        joined.forget()
        assert(joined.search("ejercicio").activities.isEmpty)

        MockEminus.respond { _ in (200, courses, 150_000_000) }
        let inFlight = Task { await store.refresh(token: "fixture", api: api) }
        try await Task.sleep(nanoseconds: 30_000_000)
        store.disconnect()
        store.connect(account: "three", name: "Cuenta tres", username: "tres")
        await inFlight.value
        assert(store.courses.isEmpty && store.activities.isEmpty && store.account == "three" && !store.loading)
        store.forget()
        assert(!store.signedIn && store.ready.isEmpty && cache.load(account: "one") == nil)
        let cancelled = Task { try await api.courses(token: "fixture") }
        try await Task.sleep(nanoseconds: 20_000_000)
        cancelled.cancel()
        do { _ = try await cancelled.value; assertionFailure() }
        catch is CancellationError {}
        print("Eminus checks passed: HTTP, payloads, cache, account isolation, partial failure, expired session, concurrency window, coalesced refresh, independent profile, rejected profile, name before photo, token replacement, search invalidation, stale requests")
    }
}
