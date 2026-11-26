import CryptoKit
import Foundation

struct GlassAgendaItem: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let course: String
    let deadline: Date?

    func link(account: String) -> URL { GlassLink.activity(account: account, id: id).url }
}

/// La extensión recibe sólo la agenda. Los tokens y la contraseña siguen en el llavero de la app.
struct GlassAgenda: Codable, Hashable {
    let account: String
    let updated: Date?
    let items: [GlassAgendaItem]
    static let empty = Self(account: "", updated: nil, items: [])
    static let liveWindow: TimeInterval = 8 * 3600

    static func accountKey(_ account: String) -> String {
        SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func pending(at date: Date) -> [GlassAgendaItem] {
        items.filter { ($0.deadline ?? .distantFuture) >= date.addingTimeInterval(-14 * 86400) }
            .sorted {
                if $0.deadline != $1.deadline { return ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture) }
                return $0.id < $1.id
            }
    }

    func upcoming(at date: Date) -> [GlassAgendaItem] {
        pending(at: date).filter { ($0.deadline ?? .distantPast) > date }
    }

    func liveItem(at date: Date) -> GlassAgendaItem? {
        upcoming(at: date).first { $0.deadline!.timeIntervalSince(date) <= Self.liveWindow }
    }

    /// Fechas de cambio aunque la app esté cerrada: vencimientos, medianoche y salida de vencidas.
    func timelineDates(now: Date, calendar: Calendar = .current) -> [Date] {
        let end = now.addingTimeInterval(24 * 3600)
        var dates = [now]
        for item in items {
            guard let deadline = item.deadline else { continue }
            dates.append(deadline)
            dates.append(deadline.addingTimeInterval(14 * 86400 + 1))
        }
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) { dates.append(midnight) }
        return Array(Set(dates.filter { $0 >= now && $0 <= end })).sorted()
    }
}

enum GlassLink: Equatable {
    case today, next, courses, grades, miuv, settings
    case activity(account: String, id: String)

    var url: URL {
        var parts = URLComponents()
        parts.scheme = "eminusglass"
        switch self {
        case .today: parts.host = "today"
        case .next: parts.host = "next"
        case .courses: parts.host = "courses"
        case .grades: parts.host = "grades"
        case .miuv: parts.host = "miuv"
        case .settings: parts.host = "settings"
        case let .activity(account, id):
            parts.host = "activity"
            parts.queryItems = [URLQueryItem(name: "account", value: account), URLQueryItem(name: "id", value: id)]
        }
        return parts.url!
    }

    init?(url: URL) {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), parts.scheme == "eminusglass",
              parts.user == nil, parts.password == nil, parts.port == nil, parts.path.isEmpty,
              parts.fragment == nil else { return nil }
        switch parts.host {
        case "today", "next", "courses", "grades", "miuv", "settings":
            guard parts.queryItems == nil else { return nil }
            switch parts.host {
            case "next": self = .next
            case "courses": self = .courses
            case "grades": self = .grades
            case "miuv": self = .miuv
            case "settings": self = .settings
            default: self = .today
            }
        case "activity":
            let values = parts.queryItems ?? []
            guard values.count == 2,
                  let account = values.first(where: { $0.name == "account" })?.value, !account.isEmpty,
                  let id = values.first(where: { $0.name == "id" })?.value, !id.isEmpty else { return nil }
            self = .activity(account: account, id: id)
        default: return nil
        }
    }
}

struct GlassReminder: Hashable {
    let item: GlassAgendaItem
    let fireDate: Date
    let minutes: Int
    var id: String { "glass.\(GlassAgenda.accountKey(item.id)).\(minutes)" }

    /// El vencimiento es un instante fijo aunque la persona cambie de zona horaria.
    static func dateComponents(_ date: Date) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        parts.calendar = calendar
        parts.timeZone = calendar.timeZone
        return parts
    }

    static func plan(agenda: GlassAgenda, offsets: [Int], now: Date, limit: Int = 60) -> [Self] {
        let reminders = agenda.upcoming(at: now).flatMap { item in
            Set(offsets.filter { $0 > 0 }).compactMap { minutes -> Self? in
                let fireDate = item.deadline!.addingTimeInterval(-Double(minutes) * 60)
                guard fireDate > now else { return nil }
                return Self(item: item, fireDate: fireDate, minutes: minutes)
            }
        }
        return Array(reminders.sorted {
            $0.fireDate == $1.fireDate ? $0.id < $1.id : $0.fireDate < $1.fireDate
        }.prefix(max(0, limit)))
    }
}

enum GlassWidgetStyle: String, CaseIterable, Codable, Identifiable {
    case appAccent, monochrome, highContrast

    var id: Self { self }
    var title: String {
        switch self {
        case .appAccent: "Acento de la app"
        case .monochrome: "Monocromo"
        case .highContrast: "Contraste alto"
        }
    }
}

struct GlassWidgetTheme: Codable, Hashable {
    let accentHex: String
    let style: GlassWidgetStyle
    static let fallback = Self(accentHex: "007AFF", style: .appAccent)

    static func rgb(_ hex: String) -> UInt32? {
        guard hex.utf8.count == 6, hex.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else {
            return nil
        }
        return UInt32(hex, radix: 16)
    }
}

struct GlassPreferences: Codable, Hashable {
    var reminders = false
    var dayBefore = true
    var hourBefore = true
    var tenMinutesBefore = false
    var badge = false
    var liveActivity = true
    var widgets = true
    private var storedWidgetStyle: GlassWidgetStyle?
    var widgetStyle: GlassWidgetStyle {
        get { storedWidgetStyle ?? .appAccent }
        set { storedWidgetStyle = newValue == .appAccent ? nil : newValue }
    }
    var offsets: [Int] { (dayBefore ? [1440] : []) + (hourBefore ? [60] : []) + (tenMinutesBefore ? [10] : []) }

    private enum CodingKeys: String, CodingKey {
        case reminders, dayBefore, hourBefore, tenMinutesBefore, badge, liveActivity, widgets
        case storedWidgetStyle = "widgetStyle"
    }
}

enum GlassSharedStore {
    static let group = "group.mx.hiram.EminusGlass.Experiment"
    private static let themeKey = "glassWidgetTheme"

    static func loadWidgetTheme() -> GlassWidgetTheme {
        guard let values = UserDefaults(suiteName: group)?.dictionary(forKey: themeKey),
              let hex = values["accentHex"] as? String, GlassWidgetTheme.rgb(hex) != nil,
              let rawStyle = values["style"] as? String, let style = GlassWidgetStyle(rawValue: rawStyle) else { return .fallback }
        return GlassWidgetTheme(accentHex: hex, style: style)
    }

    static func saveWidgetTheme(_ theme: GlassWidgetTheme?) throws -> Bool {
        guard let defaults = UserDefaults(suiteName: group) else { throw CocoaError(.fileNoSuchFile) }
        if let theme {
            let values = ["accentHex": theme.accentHex, "style": theme.style.rawValue]
            guard values != defaults.dictionary(forKey: themeKey) as? [String: String] else { return false }
            defaults.set(values, forKey: themeKey)
        } else {
            guard defaults.object(forKey: themeKey) != nil else { return false }
            defaults.removeObject(forKey: themeKey)
        }
        return true
    }

    private static func file(_ name: String) -> URL? {
        #if os(iOS)
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent(name)
        #else
        nil
        #endif
    }

    static func load() -> GlassAgenda {
        guard let url = file("agenda.json"), let data = try? Data(contentsOf: url),
              let agenda = try? JSONDecoder().decode(GlassAgenda.self, from: data) else { return .empty }
        return agenda
    }

    static func save(_ agenda: GlassAgenda) throws {
        guard let url = file("agenda.json") else { throw CocoaError(.fileNoSuchFile) }
        let data = try JSONEncoder().encode(agenda)
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    static func requestOpen(_ link: GlassLink) throws {
        guard let url = file("open.txt") else { throw CocoaError(.fileNoSuchFile) }
        try Data(link.url.absoluteString.utf8).write(to: url, options: .atomic)
        NotificationCenter.default.post(name: .glassOpenRequested, object: nil)
    }

    static func consumeOpenRequest() -> URL? {
        guard let url = file("open.txt"), let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        try? FileManager.default.removeItem(at: url)
        return URL(string: text)
    }
}

extension Notification.Name {
    static let glassOpenRequested = Self("glassOpenRequested")
}
