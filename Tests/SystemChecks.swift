import Foundation
#if !GLASS_SYSTEM_CHECKS
@testable import Eminus
#endif

func checkGlassSystem() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Mexico_City")!
    let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 23, hour: 10))!
    let soon = GlassAgendaItem(id: "curso / actividad?&ñ", title: "Práctica", course: "Redes", deadline: now.addingTimeInterval(7200))
    let later = GlassAgendaItem(id: "later", title: "Proyecto", course: "Bases", deadline: now.addingTimeInterval(48 * 3600))
    let overdue = GlassAgendaItem(id: "overdue", title: "Vencida", course: "Redes", deadline: now.addingTimeInterval(-60))
    let old = GlassAgendaItem(id: "old", title: "Anterior", course: "Redes", deadline: now.addingTimeInterval(-15 * 86400))
    let undated = GlassAgendaItem(id: "undated", title: "Sin fecha", course: "Redes", deadline: nil)
    let agenda = GlassAgenda(account: GlassAgenda.accountKey("one@uv.mx"), updated: now, items: [undated, later, old, soon, overdue])
    assert(agenda.pending(at: now).map(\.id) == [overdue.id, soon.id, later.id, undated.id])
    assert(agenda.upcoming(at: now).map(\.id) == [soon.id, later.id])
    assert(agenda.liveItem(at: now) == soon)
    assert(agenda.liveItem(at: soon.deadline!) == nil)
    assert(agenda.pending(at: now.addingTimeInterval(15 * 86400)).map(\.id) == [later.id, undated.id])
    assert(GlassAgenda.empty.liveItem(at: now) == nil)

    let reminders = GlassReminder.plan(agenda: agenda, offsets: [1440, 60, 10, 60, 0, -1], now: now)
    assert(reminders.count == 5)
    assert(reminders.map(\.fireDate) == reminders.map(\.fireDate).sorted())
    assert(Set(reminders.map(\.id)).count == reminders.count)
    assert(reminders.allSatisfy { $0.fireDate > now && $0.fireDate < $0.item.deadline! })
    let fireParts = GlassReminder.dateComponents(soon.deadline!)
    assert(fireParts.timeZone == TimeZone(secondsFromGMT: 0))
    assert(fireParts.date == soon.deadline!)
    var tokyo = Calendar(identifier: .gregorian)
    tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
    assert(tokyo.date(from: fireParts) == soon.deadline!)
    assert(GlassReminder.plan(agenda: agenda, offsets: [], now: now).isEmpty)
    assert(GlassReminder.plan(agenda: agenda, offsets: [60], now: now, limit: 0).isEmpty)
    let crowded = GlassAgenda(account: "one", updated: now, items: (0..<100).map {
        GlassAgendaItem(id: "\($0)", title: "Tarea", course: "Curso", deadline: now.addingTimeInterval(Double(3600 * ($0 + 2))))
    })
    assert(GlassReminder.plan(agenda: crowded, offsets: [1440, 60, 10], now: now).count == 60)
    assert(GlassReminder.plan(agenda: crowded, offsets: [60], now: now, limit: 57).count == 57)

    let link = GlassLink.activity(account: agenda.account, id: soon.id)
    assert(GlassLink(url: link.url) == link)
    for route in [GlassLink.today, .next, .courses, .grades, .miuv, .settings] { assert(GlassLink(url: route.url) == route) }
    for invalid in ["https://activity?id=1&account=x", "eminusglass://activity?id=1", "eminusglass://activity?id=1&id=2", "eminusglass://activity?id=1&account=", "eminusglass://activity?id=1&account=x&extra=y", "eminusglass://today?url=https://example.org", "eminusglass://today/path", "eminusglass://user@today", "eminusglass://today:80", "eminusglass://today#x", "eminusglass://unknown"] {
        assert(GlassLink(url: URL(string: invalid)!) == nil, invalid)
    }
    assert(agenda.account.count == 64 && !agenda.account.contains("@"))
    assert(GlassAgenda.accountKey("one@uv.mx") != GlassAgenda.accountKey("two@uv.mx"))
    let roundtrip = try JSONDecoder().decode(GlassAgenda.self, from: JSONEncoder().encode(agenda))
    assert(roundtrip == agenda)

    let dates = agenda.timelineDates(now: now, calendar: calendar)
    assert(dates.first == now && dates == dates.sorted())
    assert(dates.contains(soon.deadline!))
    assert(dates.contains(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!))
    assert(!dates.contains(later.deadline!))
    assert(Set(dates).count == dates.count && dates.allSatisfy { $0 >= now && $0 <= now.addingTimeInterval(86400) })
    let preferences = GlassPreferences()
    assert(!preferences.reminders && !preferences.badge && preferences.widgets && preferences.liveActivity)
    assert(preferences.offsets == [1440, 60])
    assert(preferences.widgetStyle == .appAccent)
    let savedPreferences = try JSONDecoder().decode(GlassPreferences.self, from: JSONEncoder().encode(preferences))
    assert(savedPreferences == preferences)

    let legacy = Data("""
        {"reminders":true,"dayBefore":false,"hourBefore":true,"tenMinutesBefore":false,
         "badge":true,"liveActivity":false,"widgets":false}
        """.utf8)
    var migration = try JSONDecoder().decode(GlassPreferences.self, from: legacy)
    assert(migration.reminders && migration.badge && !migration.liveActivity && !migration.widgets)
    assert(migration.offsets == [60] && migration.widgetStyle == .appAccent)
    for style in GlassWidgetStyle.allCases {
        migration.widgetStyle = style
        let loaded = try JSONDecoder().decode(GlassPreferences.self, from: JSONEncoder().encode(migration))
        assert(loaded == migration && loaded.widgetStyle == style)
    }
    assert(GlassWidgetTheme.rgb("aA55cC") == 0xAA55CC)
    for invalid in ["", "12345", "1234567", "#12345", "+12345", "FFGGCC"] {
        assert(GlassWidgetTheme.rgb(invalid) == nil)
    }
}

#if GLASS_SYSTEM_CHECKS
@main
struct SystemChecks {
    static func main() throws {
        try checkGlassSystem()
        print("System checks passed: agenda, Live Activity window, reminders, limits, links, account keys, timeline, preferences")
    }
}
#endif
