import CryptoKit
import Foundation
import Observation

/// Aviso flotante con tipo y acción opcional (por ejemplo, Deshacer).
struct CampusNotice: Equatable {
    enum Kind: Equatable { case info, success, error }
    let id: UUID
    let text: String
    let kind: Kind
    let actionTitle: String?
    let action: (@MainActor () -> Void)?

    init(_ text: String, kind: Kind = .info, actionTitle: String? = nil, action: (@MainActor () -> Void)? = nil) {
        self.id = UUID()
        self.text = text
        self.kind = kind
        self.actionTitle = actionTitle
        self.action = action
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.text == rhs.text && lhs.kind == rhs.kind && lhs.actionTitle == rhs.actionTitle
    }
}

/// Cursos y actividades de la cuenta activa. Al abrir muestra la última
/// consulta guardada y la reemplaza curso por curso conforme responde Eminus.
@MainActor
@Observable
final class CampusStore {
    /// Datos de ejemplo (`--demo`): no consulta Eminus ni guarda nada.
    let isSample: Bool

    private(set) var signedIn = false
    private(set) var account = ""
    private(set) var name = ""
    private(set) var username = ""
    /// Nombre y foto de Eminus (`getUsuario`).
    private(set) var profile: EminusProfile?
    private(set) var photo: Data?

    private(set) var courses: [Course] = []
    private(set) var coursesByID: [String: Course] = [:]
    private(set) var activities: [Activity] = []
    private(set) var activitiesByID: [String: Activity] = [:]
    private(set) var activitiesByCourse: [String: [Activity]] = [:]
    private(set) var ready: Set<String> = []
    private(set) var archived: Set<String> = []
    private(set) var agendaRevision = 0

    private var orderedActivities: [Activity] = []
    private var orderedActivitiesByCourse: [String: [Activity]] = [:]
    @ObservationIgnored private var courseSearchText: [String: String] = [:]
    @ObservationIgnored private var activitySearchText: [String: String] = [:]

    private(set) var loading = false
    /// Hay datos que mostrar, de la caché o de la red.
    private(set) var hasLoaded = false
    /// Se terminó al menos una carga de actividades (caché o primera sincronización).
    private(set) var activitiesLoaded = false
    var isLoadingInitialActivities: Bool { (!hasLoaded && syncError == nil && !needsLogin) || (loading && !activitiesLoaded) }
    private(set) var syncError: String?
    private(set) var failedCourseIDs: Set<String> = []
    /// Cursos cuyas actividades llegaron en la última actualización terminada.
    /// Los anteriores no siempre se consultan: su `submitted` puede venir de la caché.
    @ObservationIgnored private(set) var refreshedCourseIDs: Set<String> = []
    /// La última actualización falló por completo (no solo algunos cursos): nada de lo mostrado está al día.
    private(set) var generalSyncFailed = false
    private(set) var lastUpdated: Date?
    /// Token que Eminus rechazó en la última consulta; la app pide otro.
    private(set) var rejectedToken: String?
    var needsLogin: Bool { rejectedToken != nil }
    /// Aviso breve para la persona; la vista lo oculta sola.
    var notice: String?
    /// Aviso enriquecido con tipo y acción opcional (por ejemplo, Deshacer).
    var toast: CampusNotice?

    func showNotice(_ text: String, kind: CampusNotice.Kind = .info, actionTitle: String? = nil, action: (@MainActor () -> Void)? = nil) {
        notice = nil
        toast = CampusNotice(text, kind: kind, actionTitle: actionTitle, action: action)
    }

    func clearNotice() {
        notice = nil
        toast = nil
    }

    @ObservationIgnored private var contents: [String: ActivityContent] = [:]
    @ObservationIgnored private var pastUpdated: Date?
    /// Los cursos anteriores casi no cambian: sus actividades se consultan una vez al día.
    @ObservationIgnored var pastRefreshInterval: TimeInterval = 86_400
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var refreshToken: String?
    @ObservationIgnored private var profileTask: Task<Void, Never>?
    @ObservationIgnored private var photoTask: Task<Void, Never>?
    @ObservationIgnored private let cache: CampusCache
    @ObservationIgnored private let preferences: UserDefaults
    @ObservationIgnored private var courseAppearances: [String: Course.Appearance] = [:]
    /// Cursos consultados a la vez. Eminus responde mejor con pocas conexiones abiertas.
    @ObservationIgnored var concurrency = 6

    init(sample: Bool = false, cache: CampusCache = CampusCache(), preferences: UserDefaults = .standard) {
        isSample = sample
        self.cache = cache
        self.preferences = preferences
        guard sample else { return }
        let data = Self.sampleData(now: .now)
        signedIn = true
        account = "ejemplo"
        name = "GÓMEZ RAMÍREZ ALEJANDRA"
        profile = EminusProfile(firstName: "Alejandra", lastNames: "Gómez Ramírez", email: "zs21000000@estudiantes.uv.mx")
        username = "zs21000000"
        apply(courses: data.courses, activities: data.activities)
        contents = data.contents
        ready = ["redes-quiz"]
        hasLoaded = true
        activitiesLoaded = true
        lastUpdated = .now.addingTimeInterval(-240)
    }

    /// Identidad estable de la cuenta para separar sus datos de los de otra.
    static func identity(token: String, email: String) -> String {
        if let account = EminusAPI.account(in: token) { return account }
        if !email.isEmpty { return email }
        return SHA256.hash(data: Data(token.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: cuenta

    func connect(account identity: String, name: String, username: String) {
        guard !isSample else { return }
        if account != identity {
            disconnect()
            account = identity
            if let data = preferences.data(forKey: courseAppearanceKey) {
                courseAppearances = (try? JSONDecoder().decode([String: Course.Appearance].self, from: data)) ?? [:]
            }
            if let saved = cache.load(account: identity) {
                apply(courses: saved.courses, activities: saved.activities)
                ready = saved.ready
                archived = saved.archived
                lastUpdated = saved.updated
                profile = saved.profile
                photo = saved.photo
                pastUpdated = saved.pastUpdated
                hasLoaded = true
                activitiesLoaded = true
            }
        }
        self.name = name
        self.username = username
        signedIn = true
    }

    func disconnect() {
        guard !isSample else { return }
        generation += 1
        refreshTask?.cancel(); refreshTask = nil; refreshToken = nil
        profileTask?.cancel(); profileTask = nil
        photoTask?.cancel(); photoTask = nil
        account = ""; name = ""; username = ""; signedIn = false
        courseAppearances = [:]
        profile = nil; photo = nil; pastUpdated = nil
        apply(courses: [], activities: [])
        ready = []; archived = []; contents = [:]
        agendaRevision &+= 1
        loading = false; hasLoaded = false; activitiesLoaded = false; syncError = nil; failedCourseIDs = []; refreshedCourseIDs = []; generalSyncFailed = false; lastUpdated = nil
        rejectedToken = nil
    }

    /// Cierre de sesión explícito: además borra la caché en disco.
    func forget() {
        guard !isSample else { return }
        disconnect()
        cache.removeAll()
    }

    // MARK: consulta

    func refresh(token: String, api: EminusAPI = EminusAPI(), force: Bool = false) async {
        guard !isSample, signedIn else { return }
        if !force, let refreshTask, refreshToken == token, !refreshTask.isCancelled {
            await refreshTask.value
            return
        }
        refreshTask?.cancel()
        profileTask?.cancel()
        photoTask?.cancel()
        generation += 1
        let revision = generation
        refreshToken = token
        let task = Task { await performRefresh(token: token, api: api, revision: revision) }
        refreshTask = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        if revision == generation { refreshTask = nil; refreshToken = nil }
    }

    private func performRefresh(token: String, api: EminusAPI, revision: Int) async {
        loading = true; syncError = nil; rejectedToken = nil
        defer { if generation == revision { loading = false } }
        // El perfil va en paralelo: el nombre aparece sin esperar a los cursos.
        profileTask = Task {
            await refreshProfile(token: token, api: api, revision: revision)
            if revision == generation { profileTask = nil }
        }
        do {
            var fetched = try await api.courses(token: token)
            try Task.checkCancellation()
            guard revision == generation else { return }
            for index in fetched.indices where fetched[index].teacher.isEmpty {
                fetched[index].teacher = coursesByID[fetched[index].id]?.teacher ?? ""
            }
            // Se publican los cursos enseguida; las actividades llegan después.
            let courseIDs = Set(fetched.map(\.id))
            var byCourse = activitiesByCourse.filter { courseIDs.contains($0.key) }
            apply(courses: fetched, byCourse: byCourse)
            hasLoaded = true

            // Primero los cursos actuales; los anteriores sólo si ya toca.
            let pastDue = pastUpdated.map { -$0.timeIntervalSinceNow > pastRefreshInterval } ?? true
            let queue = fetched.filter { $0.current || pastDue || byCourse[$0.id] == nil }

            var failed: Set<String> = []
            var answered: Set<String> = []
            try await withThrowingTaskGroup(of: (String, [Activity]?, String?).self) { group in
                var pending = queue.makeIterator()
                func next() -> Bool {
                    guard let course = pending.next() else { return false }
                    group.addTask {
                        async let teachers = course.teacher.isEmpty ? try? api.teachers(courseID: course.id, token: token) : nil
                        do { return (course.id, try await api.activities(courseID: course.id, token: token), await teachers) }
                        catch is CancellationError { throw CancellationError() }
                        catch EminusError.signedOut { throw EminusError.signedOut }
                        catch { return (course.id, nil, await teachers) }
                    }
                    return true
                }
                // Ventana deslizante: al terminar un curso entra el siguiente.
                for _ in 0..<max(1, concurrency) { if !next() { break } }
                for try await (id, rows, teachers) in group {
                    guard revision == generation else { group.cancelAll(); return }
                    if let teachers, let index = fetched.firstIndex(where: { $0.id == id }) {
                        fetched[index].teacher = teachers
                    }
                    if let rows {
                        answered.insert(id)
                        byCourse[id] = rows
                        apply(courses: fetched, byCourse: byCourse)
                    } else {
                        failed.insert(id)
                        apply(courses: fetched, byCourse: byCourse)
                    }
                    _ = next()
                }
            }
            try Task.checkCancellation()
            guard revision == generation else { return }
            failedCourseIDs = failed
            refreshedCourseIDs = answered
            generalSyncFailed = false
            activitiesLoaded = true
            lastUpdated = .now
            if pastDue, !queue.contains(where: { !$0.current && failed.contains($0.id) }) { pastUpdated = .now }
            if !failed.isEmpty {
                syncError = failed.count == 1
                    ? "No se pudieron actualizar las actividades de un curso."
                    : "No se pudieron actualizar las actividades de \(failed.count) cursos."
            }
            persist()
        } catch is CancellationError {
        } catch {
            guard revision == generation else { return }
            syncError = error.localizedDescription
            generalSyncFailed = true
            if case EminusError.signedOut = error { rejectedToken = token }
        }
    }

    /// Nombre completo y foto. Si falla se conserva lo guardado: no es esencial.
    /// Un 401 sí cuenta: el perfil puede ser la primera consulta que rechace el token.
    private func refreshProfile(token: String, api: EminusAPI, revision: Int) async {
        let fetched: EminusProfile
        do { fetched = try await api.profile(token: token) }
        catch EminusError.signedOut {
            if revision == generation { rejectedToken = token }
            return
        } catch { return }
        guard revision == generation, !Task.isCancelled else { return }
        // El nombre se muestra en cuanto llega; la foto, cuando termine de bajar.
        if fetched.photoURL != profile?.photoURL { photo = nil }
        if fetched != profile { profile = fetched; persist() }
        guard let url = fetched.photoURL, photo == nil else { return }
        // La foto no bloquea nada: se descarga con QoS de utilidad.
        photoTask = Task(priority: .utility) {
            guard let data = try? await api.image(at: url), revision == generation, !Task.isCancelled else { return }
            photo = data
            persist()
        }
    }

    /// Nombre para mostrar: el de `getUsuario`, o el que guardó Eminus al entrar.
    var displayName: String {
        if let profile, !profile.fullName.isEmpty { return Course.titleCase(profile.fullName) }
        return PersonName.display(name)
    }

    var firstName: String {
        if let first = profile?.firstName.split(separator: " ").first { return Course.titleCase(String(first)) }
        return PersonName.first(name)
    }

    /// Instrucciones y archivos de una actividad, consultados una vez por sesión.
    /// `reload` ignora lo guardado en esta sesión, por ejemplo al deslizar para actualizar.
    func content(for activity: Activity, token: String?, reload: Bool = false, api: EminusAPI = EminusAPI()) async throws -> ActivityContent {
        if !reload, let saved = contents[activity.id] { return saved }
        guard !isSample else { return Self.sampleContent }
        guard let token else { throw EminusError.signedOut }
        let revision = account
        let fetched = try await api.content(for: activity, token: token)
        if revision == account { contents[activity.id] = fetched }
        return fetched
    }

    func cachedContent(for activity: Activity) -> ActivityContent? { contents[activity.id] }

    /// Instrucciones del modo de ejemplo, con el formato que suele usar Eminus.
    static let sampleContent = ActivityContent(description: """
        <h3>Objetivo</h3><p>Aplicar los conceptos de la <strong>unidad 2</strong> en un caso práctico.</p>
        <h3>Instrucciones</h3><ol><li>Lee el capítulo 4 del libro.</li><li>Mira el <a href="https://www.youtube.com/watch?v=dQw4w9WgXcQ">video de la clase</a>.</li>
        <li>Responde en el <a href="https://docs.google.com/document/d/ejemplo/edit">documento compartido</a>:<ul><li>Resumen de una página.</li><li>Dos ejemplos propios.</li></ul></li></ol>
        <table><tr><th>Criterio</th><th>Puntos</th></tr><tr><td>Contenido</td><td>6</td></tr><tr><td>Formato y ortografía</td><td>2</td></tr><tr><td>Entrega a tiempo</td><td>2</td></tr></table>
        <blockquote>Sube tu archivo en PDF con tu nombre completo.</blockquote>
        <p>Dudas en la sesión de <a href="https://teams.microsoft.com/l/meetup-join/ejemplo">Teams</a> del jueves.</p>
        """, files: [])

    // MARK: agenda

    func agenda(_ filter: AgendaFilter = .pending, now: Date = .now) -> [Activity] {
        let window = now.addingTimeInterval(-14 * 86_400)
        return orderedActivities.filter { activity in
            switch filter {
            case .pending:
                guard coursesByID[activity.courseID]?.current == true, !activity.submitted,
                      !ready.contains(activity.id), !archived.contains(activity.id) else { return false }
                // Lo vencido hace más de dos semanas ya no se puede entregar.
                return !activity.hasDeadline || activity.deadline >= window
            case .ready: return ready.contains(activity.id) && !archived.contains(activity.id)
            case .archived: return archived.contains(activity.id)
            }
        }
    }

    func grouped(_ filter: AgendaFilter, now: Date = .now) -> [(group: DueGroup, items: [Activity])] {
        let items = agenda(filter, now: now)
        let groups = Dictionary(grouping: items) { DueGroup.of($0, now: now) }
        return DueGroup.allCases.compactMap { group in groups[group].map { (group, $0) } }
    }

    /// La entrega pendiente más próxima que aún no vence.
    func nextDue(now: Date = .now) -> Activity? {
        agenda(.pending, now: now).first { $0.hasDeadline && $0.deadline >= now }
    }

    func count(_ group: DueGroup, now: Date = .now) -> Int {
        agenda(.pending, now: now).filter { DueGroup.of($0, now: now) == group }.count
    }

    /// Hojas que muestran sus propios avisos; mientras haya alguna, la ventana principal no los repite.
    var toastHosts = 0

    func isReady(_ activity: Activity) -> Bool { ready.contains(activity.id) }
    func isArchived(_ activity: Activity) -> Bool { archived.contains(activity.id) }

    func toggleReady(_ activity: Activity) {
        if ready.remove(activity.id) == nil { ready.insert(activity.id); archived.remove(activity.id) }
        agendaRevision &+= 1
        persist()
    }

    func toggleArchived(_ activity: Activity) {
        if archived.remove(activity.id) == nil { archived.insert(activity.id) }
        agendaRevision &+= 1
        persist()
    }

    /// Marcas locales de una actividad, para que «Deshacer» vuelva exactamente a como estaban.
    struct Marks: Equatable { var ready: Bool; var archived: Bool }

    func marks(_ activity: Activity) -> Marks {
        Marks(ready: ready.contains(activity.id), archived: archived.contains(activity.id))
    }

    /// Restaura las marcas solo si nadie las cambió después (`expected` es el estado tras la acción).
    func restore(_ previous: Marks, for activity: Activity, ifStill expected: Marks) {
        guard marks(activity) == expected else { return }
        if previous.ready { ready.insert(activity.id) } else { ready.remove(activity.id) }
        if previous.archived { archived.insert(activity.id) } else { archived.remove(activity.id) }
        agendaRevision &+= 1
        persist()
    }

    // MARK: cursos

    private var courseAppearanceKey: String {
        let key = SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
        return "courses.appearance." + key
    }

    func setAppearance(_ appearance: Course.Appearance, for courseID: String) {
        guard coursesByID[courseID] != nil else { return }
        courseAppearances[courseID] = appearance.symbol == nil && appearance.color == nil ? nil : appearance
        apply(courses: courses, byCourse: activitiesByCourse)
        guard !isSample else { return }
        if let data = try? JSONEncoder().encode(courseAppearances) {
            preferences.set(data, forKey: courseAppearanceKey)
        }
    }

    func activities(in course: Course) -> [Activity] { activitiesByCourse[course.id] ?? [] }

    func pending(in course: Course, now: Date = .now) -> [Activity] {
        guard course.current else { return [] }
        let window = now.addingTimeInterval(-14 * 86_400)
        return (orderedActivitiesByCourse[course.id] ?? []).filter {
            !$0.submitted && !archived.contains($0.id) && (!$0.hasDeadline || $0.deadline >= window)
        }
    }

    func nextDue(in course: Course, now: Date = .now) -> Activity? {
        pending(in: course, now: now).first { $0.hasDeadline && $0.deadline >= now }
    }

    func submittedCount(in course: Course) -> Int { activities(in: course).filter(\.submitted).count }

    func graded(in course: Course) -> [Activity] {
        activities(in: course).filter { $0.grade != nil }.sorted { $0.deadline > $1.deadline }
    }

    /// Promedio de 0 a 10 de las actividades calificadas.
    func average(in course: Course) -> Double? { Self.average(activities(in: course)) }

    var overallAverage: Double? { Self.average(activities.filter { $0.grade != nil && coursesByID[$0.courseID]?.current == true }) }

    var currentCourses: [Course] { courses.filter(\.current) }

    // MARK: búsqueda

    func search(_ query: String) -> (courses: [Course], activities: [Activity]) {
        let words = Self.fold(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return ([], []) }
        let matches = { (text: String) in words.allSatisfy(text.contains) }
        let foundCourses = courses.filter { matches(courseSearchText[$0.id] ?? "") }
        let foundActivities = orderedActivities.lazy.filter { matches(self.activitySearchText[$0.id] ?? "") }.prefix(60)
        return (foundCourses, Array(foundActivities))
    }

    // MARK: interno

    private func apply(courses: [Course], activities list: [Activity]) {
        apply(courses: courses, byCourse: Dictionary(grouping: list, by: \.courseID))
    }

    private func apply(courses: [Course], byCourse: [String: [Activity]]) {
        let courses = courses.map { course in
            var course = course
            course.appearance = courseAppearances[course.id]
            return course
        }
        let coursesChanged = self.courses != courses
        guard coursesChanged || activitiesByCourse != byCourse else { return }
        let previousCourses = coursesByID
        let previousActivities = activitiesByID
        let list = courses.flatMap { byCourse[$0.id] ?? [] }
        let activitiesChanged = activities != list

        if coursesChanged {
            self.courses = courses
            coursesByID = Dictionary(courses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            courseSearchText = Dictionary(courses.map { ($0.id, Self.fold($0.title + " " + $0.teacher)) },
                                          uniquingKeysWith: { first, _ in first })
        }
        if activitiesChanged {
            activities = list
            activitiesByID = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            orderedActivities = list.sorted(by: Self.byDeadline)
            orderedActivitiesByCourse = Dictionary(grouping: orderedActivities, by: \.courseID)
        }
        activitiesByCourse = byCourse
        // Conserva el texto normalizado de las actividades que no cambiaron.
        activitySearchText = Dictionary(list.map { activity in
            let title = coursesByID[activity.courseID]?.title ?? ""
            let text: String
            if previousActivities[activity.id]?.title == activity.title,
               previousCourses[activity.courseID]?.title == title, let saved = activitySearchText[activity.id] {
                text = saved
            } else {
                text = Self.fold(activity.title + " " + title)
            }
            return (activity.id, text)
        }, uniquingKeysWith: { first, _ in first })
        agendaRevision &+= 1
    }

    private func persist() {
        guard !isSample, !account.isEmpty else { return }
        cache.save(.init(courses: courses, activities: activities, ready: ready, archived: archived, updated: lastUpdated,
                         profile: profile, photo: photo, pastUpdated: pastUpdated), account: account)
    }

    private static func byDeadline(_ a: Activity, _ b: Activity) -> Bool {
        if a.hasDeadline != b.hasDeadline { return a.hasDeadline }
        if a.deadline != b.deadline { return a.deadline < b.deadline }
        return a.title.localizedStandardCompare(b.title) == .orderedAscending
    }

    private static func average(_ list: [Activity]) -> Double? {
        let scores = list.compactMap(\.score)
        guard !scores.isEmpty else { return nil }
        return scores.reduce(0, +) / Double(scores.count) * 10
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "es_MX"))
    }
}

// MARK: ejemplos

extension CampusStore {
    static func sampleData(now: Date) -> (courses: [Course], activities: [Activity], contents: [String: ActivityContent]) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int, _ hour: Int = 23, _ minute: Int = 59) -> Date {
            calendar.date(byAdding: DateComponents(day: offset, hour: hour, minute: minute), to: today)!
        }
        let courses = [
            Course(id: "iot", title: "INTERNET DE LAS COSAS", teacher: "MARÍA FERNANDA LÓPEZ RUIZ", favorite: true),
            Course(id: "redes", title: "REDES DE COMPUTADORAS II", teacher: "JORGE ALBERTO MÉNDEZ SOTO"),
            Course(id: "bd", title: "BASES DE DATOS AVANZADAS", teacher: "ANA LUCÍA TORRES VEGA"),
            Course(id: "calculo", title: "CÁLCULO MULTIVARIABLE", teacher: "ROBERTO CRUZ HERNÁNDEZ"),
            Course(id: "tesis", title: "EXPERIENCIA RECEPCIONAL", teacher: "CLAUDIA REYES ORTIZ"),
            Course(id: "ingles", title: "INGLÉS II", teacher: "SARAH THOMPSON", current: false, endsAt: day(-120))
        ]
        let soon = max(now.addingTimeInterval(3 * 3600), day(0, 22, 0))
        let activities = [
            Activity(id: "iot-sensors", courseID: "iot", title: "Reporte de sensores y actuadores", deadline: soon, maximumGrade: 10),
            Activity(id: "redes-subnets", courseID: "redes", title: "Práctica de subneteo VLSM", deadline: day(1), maximumGrade: 10),
            Activity(id: "bd-normal", courseID: "bd", title: "Normalización hasta 3FN", deadline: day(3), maximumGrade: 10),
            Activity(id: "redes-quiz", courseID: "redes", title: "Cuestionario de enrutamiento estático", deadline: day(5, 20, 0)),
            Activity(id: "calculo-dobles", courseID: "calculo", title: "Problemario de integrales dobles", deadline: day(-1, 23, 0)),
            Activity(id: "tesis-cap2", courseID: "tesis", title: "Capítulo 2: marco teórico", deadline: day(12)),
            Activity(id: "iot-mqtt", courseID: "iot", title: "Mapa conceptual de MQTT", deadline: .distantFuture, hasDeadline: false),
            Activity(id: "iot-propuesta", courseID: "iot", title: "Propuesta de proyecto final", deadline: day(-10), submitted: true, grade: 9.5, maximumGrade: 10),
            Activity(id: "redes-lab1", courseID: "redes", title: "Laboratorio 1: cableado estructurado", deadline: day(-14), submitted: true, grade: 8.7, maximumGrade: 10),
            Activity(id: "bd-er", courseID: "bd", title: "Diagrama entidad-relación", deadline: day(-8), submitted: true, grade: 10, maximumGrade: 10),
            Activity(id: "bd-sql", courseID: "bd", title: "Consultas SQL con agregados", deadline: day(-2), submitted: true),
            Activity(id: "calculo-limites", courseID: "calculo", title: "Límites y continuidad", deadline: day(-20), submitted: true, grade: 7.8, maximumGrade: 10),
            Activity(id: "tesis-cap1", courseID: "tesis", title: "Capítulo 1: planteamiento del problema", deadline: day(-25), submitted: true, grade: 9, maximumGrade: 10),
            Activity(id: "ingles-essay", courseID: "ingles", title: "Essay: my city", deadline: day(-130), submitted: true, grade: 9, maximumGrade: 10)
        ]
        let contents = [
            "iot-sensors": ActivityContent(description: "Documenta el circuito con al menos dos sensores y un actuador. Incluye el diagrama, el código del microcontrolador y una tabla con las lecturas obtenidas.\n\nEntrega un solo PDF con portada.", files: ["rubrica-reporte.pdf", "plantilla-reporte.docx"]),
            "redes-subnets": ActivityContent(description: "Divide la red 172.16.0.0/16 para los seis departamentos del caso. Usa VLSM y justifica cada máscara.", files: ["caso-departamentos.pdf"]),
            "bd-normal": ActivityContent(description: "Lleva el esquema de la biblioteca hasta tercera forma normal. Explica cada dependencia funcional que eliminaste.", files: [])
        ]
        return (courses, activities, contents)
    }
}
