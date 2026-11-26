import AppIntents

// OpenIntent lleva la acción al proceso de la app, también desde los controles de iOS.
enum GlassScreen: String, AppEnum {
    case today, next, courses
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Pantalla de Eminus"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .today: "Mi agenda", .next: "Próxima entrega", .courses: "Mis cursos"
    ]
    var link: GlassLink {
        switch self {
        case .today: .today
        case .next: .next
        case .courses: .courses
        }
    }
}

struct OpenGlassIntent: OpenIntent {
    static let title: LocalizedStringResource = "Abrir Eminus"
    static let description = IntentDescription("Abre tu agenda, próxima entrega o cursos.")
    static let openAppWhenRun = true
    @Parameter(title: "Pantalla") var target: GlassScreen
    init() { }
    init(target: GlassScreen) { self.target = target }

    @MainActor func perform() async throws -> some IntentResult {
        try GlassSharedStore.requestOpen(target.link)
        return .result()
    }
}

struct GlassShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenGlassIntent(target: .today), phrases: ["Abre mi agenda en \(.applicationName)"],
                    shortTitle: "Mi agenda", systemImageName: "checklist")
        AppShortcut(intent: OpenGlassIntent(target: .next), phrases: ["Abre mi próxima entrega en \(.applicationName)"],
                    shortTitle: "Próxima entrega", systemImageName: "clock")
        AppShortcut(intent: OpenGlassIntent(target: .courses), phrases: ["Abre mis cursos en \(.applicationName)"],
                    shortTitle: "Mis cursos", systemImageName: "books.vertical")
    }
}
