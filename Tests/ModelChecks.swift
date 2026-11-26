// Pruebas de modelos, agenda, búsqueda y datos de ejemplo. Compilar y correr en la Mac:
//
//   swiftc -parse-as-library Sources/Core/Models.swift Sources/Core/EminusAPI.swift Sources/Core/NetworkQoS.swift Sources/Core/CampusCache.swift \
//     Sources/Core/CampusStore.swift Tests/ModelChecks.swift -o /tmp/eminus-glass-model && /tmp/eminus-glass-model

import Foundation

@main
struct ModelChecks {
    @MainActor static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 23, hour: 10))!
        let at = { (days: Int, hour: Int) in calendar.date(byAdding: DateComponents(day: days, hour: hour - 10), to: now)! }
        assert(DueGroup.of(at(0, 9), now: now, calendar: calendar) == .overdue)
        assert(DueGroup.of(at(0, 23), now: now, calendar: calendar) == .today)
        assert(DueGroup.of(at(1, 8), now: now, calendar: calendar) == .tomorrow)
        assert(DueGroup.of(at(6, 23), now: now, calendar: calendar) == .week)
        assert(DueGroup.of(at(7, 1), now: now, calendar: calendar) == .later)
        let undated = Activity(id: "x", courseID: "c", title: "Sin fecha", deadline: .distantFuture, hasDeadline: false)
        assert(DueGroup.of(undated, now: now, calendar: calendar) == .undated)

        assert(Course.titleCase("REDES DE COMPUTADORAS II") == "Redes de Computadoras II")
        assert(Course.titleCase("EL PROYECTO Y LA TESIS") == "El Proyecto y la Tesis")
        assert(Course.titleCase("Ya en formato") == "Ya en formato")
        assert(Course(id: "1", title: "BASES DE DATOS", teacher: "").symbol == "cylinder.split.1x2")
        assert(Course(id: "1", title: "Cálculo integral", teacher: "").symbol == "function")
        assert(Course(id: "1", title: "Taller libre", teacher: "").symbol == "book.closed")
        let graded = Activity(id: "g", courseID: "c", title: "", deadline: now, grade: 45, maximumGrade: 50)
        assert(graded.score == 0.9)
        assert(Activity(id: "h", courseID: "c", title: "", deadline: now, grade: 12).score == 1)

        let store = CampusStore(sample: true)
        assert(store.isSample && store.signedIn && store.hasLoaded && store.courses.count == 6)
        assert(store.coursesByID["ingles"]?.current == false)
        let pending = store.agenda(.pending)
        assert(!pending.isEmpty && pending.allSatisfy { !$0.submitted && store.coursesByID[$0.courseID]!.current })
        assert(!pending.contains { $0.id == "redes-quiz" } && store.agenda(.ready).map(\.id) == ["redes-quiz"])
        assert(pending.last?.id == "iot-mqtt")
        assert(store.nextDue()?.id == "iot-sensors")
        let groups = store.grouped(.pending)
        assert(groups.first?.group == .overdue && groups.last?.group == .undated)
        assert(groups.map(\.group) == DueGroup.allCases.filter { groups.map(\.group).contains($0) })

        let sensors = store.activitiesByID["iot-sensors"]!
        store.toggleReady(sensors)
        assert(store.isReady(sensors) && !store.agenda(.pending).contains(sensors))
        store.toggleArchived(sensors)
        assert(store.agenda(.archived) == [sensors] && store.agenda(.ready).map(\.id) == ["redes-quiz"])
        store.toggleReady(sensors)
        assert(!store.isReady(sensors) && store.isArchived(sensors))
        // Marcarla como lista la saca de archivadas.
        store.toggleReady(sensors)
        assert(!store.isArchived(sensors) && store.isReady(sensors))

        let iot = store.coursesByID["iot"]!
        assert(store.average(in: iot) == 9.5 && store.submittedCount(in: iot) == 1)
        assert(store.pending(in: store.coursesByID["ingles"]!).isEmpty)
        assert(store.search("subneteo").activities.map(\.id) == ["redes-subnets"])
        assert(store.search("CALCULO").courses.map(\.id) == ["calculo"])
        assert(store.search("redes vlsm").activities.map(\.id) == ["redes-subnets"])
        assert(store.search("  ").courses.isEmpty && store.search("zzzz").activities.isEmpty)

        assert(CampusStore.identity(token: "a.b.c", email: "uno@uv.mx") == "uno@uv.mx")
        assert(CampusStore.identity(token: "x", email: "").count == 64)
        checkCourseAppearance(now: now)
        checkIndexedQueries(now: now)
        print("Model checks passed: due groups, title case, symbols, scores, agenda filters, marks, averages, search, identity, course appearance persistence and account isolation")
    }

    @MainActor private static func checkCourseAppearance(now: Date) {
        let suite = "glass-course-checks-\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        let cache = CampusCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(suite))
        defer { cache.removeAll(); preferences.removePersistentDomain(forName: suite) }
        let course = Course(id: "shared", title: "REDES", teacher: "Docente", color: "123456")
        let sibling = Course(id: "other", title: "ÁLGEBRA", teacher: "Docente")
        for account in ["one", "two"] {
            cache.save(.init(courses: [course, sibling], activities: [], ready: [], archived: [], updated: now), account: account)
        }
        let store = CampusStore(cache: cache, preferences: preferences)
        store.connect(account: "one", name: "", username: "")
        let custom = Course.Appearance(symbol: "leaf", color: "FFFFFF")
        store.setAppearance(custom, for: course.id)
        assert(store.courses.first?.appearance == custom && store.coursesByID[course.id]?.symbol == "leaf")
        assert(store.coursesByID[course.id]?.color == "123456" && store.coursesByID[sibling.id]?.appearance == nil)
        assert(store.search("redes").courses.first?.appearance == custom)

        let reopened = CampusStore(cache: cache, preferences: preferences)
        reopened.connect(account: "one", name: "", username: "")
        assert(reopened.coursesByID[course.id]?.appearance == custom)
        reopened.connect(account: "two", name: "", username: "")
        assert(reopened.coursesByID[course.id]?.appearance == nil && reopened.coursesByID[course.id]?.symbol == "network")
        reopened.setAppearance(.init(symbol: "flask"), for: course.id)
        reopened.connect(account: "one", name: "", username: "")
        assert(reopened.coursesByID[course.id]?.appearance == custom)
        reopened.setAppearance(.init(color: "654321"), for: course.id)
        assert(reopened.coursesByID[course.id]?.symbol == "network")
        reopened.setAppearance(.init(), for: course.id)
        reopened.disconnect()
        reopened.connect(account: "one", name: "", username: "")
        assert(reopened.coursesByID[course.id] == course)
        reopened.connect(account: "two", name: "", username: "")
        assert(reopened.coursesByID[course.id]?.symbol == "flask")
    }

    @MainActor private static func checkIndexedQueries(now: Date) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("glass-index-checks-\(UUID().uuidString)")
        let cache = CampusCache(directory: directory)
        defer { cache.removeAll() }
        let courses = [Course(id: "one", title: "REDES Y CÁLCULO", teacher: "MARÍA LÓPEZ"),
                       Course(id: "past", title: "Anterior", teacher: "Docente", current: false)]
        let activities = (0..<250).map { index in
            Activity(id: "a\(index)", courseID: index.isMultiple(of: 7) ? "past" : "one",
                     title: "Práctica de investigación \(249 - index)",
                     deadline: now.addingTimeInterval(Double(index % 40 - 20) * 86400),
                     submitted: index.isMultiple(of: 5), hasDeadline: !index.isMultiple(of: 13))
        }
        cache.save(.init(courses: courses, activities: activities, ready: ["a2"], archived: ["a3"], updated: now), account: "one")
        let store = CampusStore(cache: cache)
        store.connect(account: "one", name: "", username: "")
        func byDeadline(_ a: Activity, _ b: Activity) -> Bool {
            if a.hasDeadline != b.hasDeadline { return a.hasDeadline }
            if a.deadline != b.deadline { return a.deadline < b.deadline }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
        for date in [now, now.addingTimeInterval(15 * 86400)] {
            let expected = activities.filter {
                $0.courseID == "one" && !$0.submitted && !store.ready.contains($0.id) && !store.archived.contains($0.id)
                    && (!$0.hasDeadline || $0.deadline >= date.addingTimeInterval(-14 * 86400))
            }.sorted(by: byDeadline)
            assert(store.agenda(now: date) == expected)
            assert(store.nextDue(now: date) == expected.first { $0.hasDeadline && $0.deadline >= date })
        }
        for query in ["p", "PRACTICA", "redes investigacion", "cálculo 2", "  MARIA   ", "zzzz"] {
            let words = CampusStore.fold(query).split(separator: " ").map(String.init)
            let expected = activities.filter { item in
                let course = courses.first { $0.id == item.courseID }!
                let text = CampusStore.fold(item.title + " " + course.title)
                return words.allSatisfy(text.contains)
            }.sorted(by: byDeadline)
            assert(store.search(query).activities == Array(expected.prefix(60)))
        }
        let revision = store.agendaRevision
        store.toggleReady(activities[1])
        assert(store.agendaRevision > revision && !store.agenda(now: now).contains(activities[1]))
        store.forget()
        assert(store.search("practica").activities.isEmpty && store.agenda().isEmpty && cache.load(account: "one") == nil)
        // Una lectura ve la última escritura y el borrado espera todas las escrituras pendientes.
        cache.save(.init(courses: courses, activities: activities, ready: [], archived: [], updated: now), account: "one")
        cache.save(.init(courses: courses, activities: activities, ready: ["a1"], archived: [], updated: now), account: "one")
        assert(cache.load(account: "one")?.ready == ["a1"])
        cache.removeAll()
        assert(cache.load(account: "one") == nil)
    }
}
