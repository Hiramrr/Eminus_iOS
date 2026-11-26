import Foundation

struct Course: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    var teacher: String
    var current = true
    var endsAt: Date? = nil
    var favorite = false
    /// Color que eligió el docente en Eminus (`#RRGGBB`).
    var color: String? = nil
    var imageURL: URL? = nil
    var appearance: Appearance? = nil

    struct Appearance: Hashable, Codable {
        var symbol: String? = nil
        var color: String? = nil
    }

    /// Eminus guarda muchos nombres en mayúsculas y con la clave del curso,
    /// p. ej. «CIENCIA DE DATOS (22206)». Se muestran limpios y como título.
    var displayTitle: String {
        let clean = title.replacingOccurrences(of: "\\s*\\(\\d{3,}\\).*$", with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " -_"))
        return Self.titleCase(clean.isEmpty ? title : clean)
    }
    var displayTeacher: String { Self.titleCase(teacher) }

    var symbol: String {
        appearance?.symbol ?? automaticSymbol
    }

    var automaticSymbol: String {
        let text = title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .init(identifier: "es_MX"))
        let rules: [([String], String)] = [
            (["red", "comunicacion", "telecom"], "network"),
            (["base de datos", "bases de datos", "sql", "datos"], "cylinder.split.1x2"),
            (["programa", "software", "algoritm", "desarrollo", "web", "codigo", "computacion"], "chevron.left.forwardslash.chevron.right"),
            (["calculo", "algebra", "matemat", "ecuacion", "discreta"], "function"),
            (["estadistic", "probabilidad"], "chart.bar.xaxis"),
            (["fisica", "electr", "circuito"], "bolt"),
            (["quimic", "biolog", "laboratorio"], "flask"),
            (["ingles", "frances", "idioma", "lengua", "lectura", "redaccion"], "character.book.closed"),
            (["internet de las cosas", "iot", "sensor", "embebid", "robot"], "cpu"),
            (["seguridad", "cripto"], "lock.shield"),
            (["arte", "diseno", "dibujo"], "paintbrush"),
            (["salud", "medic", "enfermer"], "cross.case"),
            (["econom", "finanz", "contab", "administra"], "chart.line.uptrend.xyaxis"),
            (["investigacion", "tesis", "recepcional", "seminario", "proyecto"], "doc.text.magnifyingglass"),
            (["etica", "filosof", "derecho", "sociedad", "historia"], "building.columns")
        ]
        return rules.first { $0.0.contains(where: text.contains) }?.1 ?? "book.closed"
    }

    static func titleCase(_ text: String) -> String {
        let letters = text.filter(\.isLetter)
        guard !letters.isEmpty, letters == letters.uppercased() else { return text }
        let minor: Set<String> = ["de", "del", "la", "las", "el", "los", "y", "e", "o", "u", "en", "a", "al", "para", "por", "con"]
        let roman: Set<String> = ["i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix", "x"]
        return text.lowercased().split(separator: " ", omittingEmptySubsequences: false).enumerated().map { index, word in
            let value = String(word)
            if roman.contains(value) { return value.uppercased() }
            if index > 0, minor.contains(value) { return value }
            return value.prefix(1).uppercased() + value.dropFirst()
        }.joined(separator: " ")
    }
}

struct Activity: Identifiable, Hashable, Codable {
    let id: String
    let courseID: String
    let title: String
    let deadline: Date
    var submitted = false
    var grade: Double? = nil
    var remoteID: String? = nil
    var maximumGrade: Double? = nil
    var hasDeadline = true
    var startsAt: Date? = nil
    var submittedAt: Date? = nil
    /// El docente la revisó (con o sin calificación).
    var reviewedAt: Date? = nil
    var serverID: String { remoteID ?? id }

    /// Calificación en escala de 0 a 1, si Eminus dio el valor máximo.
    var score: Double? {
        guard let grade else { return nil }
        let maximum = (maximumGrade ?? 0) > 0 ? maximumGrade! : 10
        return min(max(grade / maximum, 0), 1)
    }
}

struct ActivityContent: Hashable {
    let description: String
    let files: [String]
    var attachments: [CampusFile] = []
}

enum AgendaFilter: String, CaseIterable, Identifiable {
    case pending = "Pendientes", ready = "Listas", archived = "Archivadas"
    var id: Self { self }
}

enum DueGroup: String, CaseIterable, Identifiable {
    case overdue = "Vencidas", today = "Hoy", tomorrow = "Mañana", week = "Próximos 7 días", later = "Más adelante", undated = "Sin fecha límite"
    var id: Self { self }

    static func of(_ activity: Activity, now: Date, calendar: Calendar = .current) -> Self {
        activity.hasDeadline ? of(activity.deadline, now: now, calendar: calendar) : .undated
    }

    static func of(_ date: Date, now: Date, calendar: Calendar = .current) -> Self {
        if date < now { return .overdue }
        if calendar.isDate(date, inSameDayAs: now) { return .today }
        let today = calendar.startOfDay(for: now)
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today), calendar.isDate(date, inSameDayAs: tomorrow) { return .tomorrow }
        if let week = calendar.date(byAdding: .day, value: 7, to: today), date < week { return .week }
        return .later
    }
}

enum CoursePage: String, CaseIterable, Identifiable {
    case content = "Contenido", activities = "Actividades", exams = "Exámenes", members = "Integrantes"
    case forums = "Foros", messages = "Mensajes", lounge = "Sala", tracking = "Seguimiento", library = "Biblioteca"
    var id: Self { self }
    var eminusSection: String {
        switch self {
        case .content: return "content"
        case .activities: return "activities"
        case .exams: return "exams"
        case .members: return "members"
        case .forums: return "forums"
        case .messages: return "messages"
        case .lounge: return "lounge"
        case .tracking: return "tracking"
        case .library: return "library"
        }
    }
    var symbol: String {
        switch self {
        case .content: return "square.grid.2x2"
        case .activities: return "checklist"
        case .exams: return "doc.questionmark"
        case .members: return "person.2"
        case .forums: return "bubble.left.and.bubble.right"
        case .messages: return "envelope"
        case .lounge: return "video"
        case .tracking: return "chart.xyaxis.line"
        case .library: return "books.vertical"
        }
    }
}

enum PersonName {
    /// Eminus guarda «PATERNO MATERNO NOMBRES». Devuelve el primer nombre.
    static func first(_ full: String) -> String {
        let words = Course.titleCase(full).split(separator: " ").map(String.init)
        guard words.count >= 3 else { return words.first ?? "" }
        return words[2]
    }

    /// «Nombres Paterno Materno».
    static func display(_ full: String) -> String {
        let words = Course.titleCase(full).split(separator: " ").map(String.init)
        guard words.count >= 3 else { return words.joined(separator: " ") }
        return (words[2...] + words[..<2]).joined(separator: " ")
    }
}
