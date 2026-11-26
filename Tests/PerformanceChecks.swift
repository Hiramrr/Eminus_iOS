#if GLASS_PERFORMANCE_CHECKS
import Foundation

/// Comparación local de CPU con datos sintéticos. No mide latencia de Eminus ni FPS.
@main
struct PerformanceChecks {
    @MainActor static func main() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var checksum = 0
        var results: [[String: Any]] = []
        for count in [300, 3000] {
            let courses = (0..<10).map { index in
                Course(id: "\(index)", title: index.isMultiple(of: 2) ? "REDES DE COMPUTADORAS II" : "BASES DE DATOS AVANZADAS", teacher: "MARÍA LÓPEZ \(index)")
            }
            let activities = (0..<count).map { index in
                Activity(id: "a\(index)", courseID: "\(index % 10)",
                         title: index.isMultiple(of: 3) ? "Práctica de investigación \(index)" : "Proyecto de normalización \(index)",
                         deadline: now.addingTimeInterval(Double((index % 51) - 20) * 86400 + Double(index % 7) * 600),
                         submitted: index.isMultiple(of: 4), hasDeadline: !index.isMultiple(of: 17))
            }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("glass-performance-\(UUID().uuidString)")
            let cache = CampusCache(directory: directory)
            defer { cache.removeAll() }
            cache.save(.init(courses: courses, activities: activities, ready: ["a5"], archived: ["a7"], updated: now,
                             photo: Data(repeating: 42, count: 500_000)), account: "benchmark")
            let store = CampusStore(cache: cache)
            store.connect(account: "benchmark", name: "", username: "")
            precondition(store.activities.count == count)
            let checks: [(String, () -> Int)] = [
                ("agenda", { store.agenda(.pending, now: now).count }),
                ("grouped", { store.grouped(.pending, now: now).reduce(0) { $0 + $1.items.count } }),
                ("search", {
                    ["r", "re", "redes", "redes practica", "normalizacion", "sin coincidencias"].reduce(0) {
                        let found = store.search($1)
                        return $0 + found.courses.count + found.activities.count
                    }
                }),
                ("widget_snapshot", { store.systemAgenda.items.reduce(0) { $0 + $1.course.utf8.count } }),
                ("course_summaries", { courses.reduce(0) { $0 + store.pending(in: $1, now: now).count + (store.nextDue(in: $1, now: now) == nil ? 0 : 1) } }),
                ("mark_main_actor", {
                    store.toggleReady(activities[5]); store.toggleReady(activities[5])
                    return store.ready.count
                })
            ]
            for (name, operation) in checks {
                var samples: [Double] = []
                checksum &+= operation()
                for _ in 0..<7 {
                    let start = ContinuousClock.now
                    for _ in 0..<10 { checksum &+= operation() }
                    let elapsed = start.duration(to: .now).components
                    samples.append((Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15) / 10)
                }
                results.append(["activities": count, "operation": name, "median_ms": samples.sorted()[3]])
            }
        }
        let json: [String: Any] = ["results": results, "checksum": checksum]
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }
}
#endif
