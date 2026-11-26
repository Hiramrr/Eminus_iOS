import SwiftUI
import BackgroundTasks

@main
struct EminusApp: App {
    @UIApplicationDelegateAdaptor(GlassAppDelegate.self) private var appDelegate
    @State private var store: CampusStore
    @State private var session: EminusSession
    @State private var miuv: MiUVStore
    @State private var ios = IOSIntegration.shared
    private let isolated: Bool
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("accent") private var accent = "blue"
    @AppStorage("accent.customHex") private var customAccent = ""
    @AppStorage("design.cardStyle") private var cardStyle = AppCardStyle.soft
    @AppStorage("design.typeface") private var typeface = AppTypeface.system
    @Environment(\.scenePhase) private var phase

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        // `--demo-miuv-signed-out` es el modo de ejemplo con MiUV sin conectar.
        let signedOut = arguments.contains("--demo-miuv-signed-out")
        let sample = signedOut || arguments.contains("--demo")
        isolated = sample || arguments.contains("--public-login-check")
        // El modo de ejemplo y la prueba del acceso no tocan la sesión guardada.
        let session = EminusSession(ephemeral: sample || arguments.contains("--public-login-check"))
        let store = CampusStore(sample: sample)
        // Con una sesión guardada, la caché se muestra desde el primer cuadro.
        if !sample, let token = session.token ?? session.restoringToken {
            store.connect(account: CampusStore.identity(token: token, email: session.email),
                          name: session.displayName, username: session.email.isEmpty ? session.username : session.email)
        }
        _session = State(initialValue: session)
        _store = State(initialValue: store)
        _miuv = State(initialValue: MiUVStore(sample: sample, signedOut: signedOut))
        if !isolated { IOSIntegration.shared.restoreAgenda(store.systemAgenda) }
        AppBackground.migrateLegacyPreference()
        (AppTypeface(rawValue: UserDefaults.standard.string(forKey: "design.typeface") ?? "") ?? .system).applyToNavigationBars()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if store.isSample || session.token != nil || session.restoringToken != nil { MainView() }
                else { LoginView() }
            }
            .animation(.smooth, value: session.token != nil)
            .environment(store)
            .environment(session)
            .environment(miuv)
            .environment(ios)
            .tint(customAccentColor ?? AppAccent(rawValue: accent)?.color ?? .blue)
            .environment(\.appCardStyle, cardStyle)
            .environment(\.appTypeface, typeface)
            .onChange(of: typeface) { _, typeface in typeface.applyToNavigationBars() }
            .fontDesign(typeface.design)
            .background { WindowAppearance(appearance: appearance).allowsHitTesting(false) }
            .environment(\.locale, Locale(identifier: "es_MX"))
            .sheet(item: $session.destination, onDismiss: {
                guard !store.isSample, store.signedIn, !store.needsLogin, !store.loading else { return }
                if store.syncError == nil, let updated = store.lastUpdated, updated.timeIntervalSinceNow > -60 { return }
                Task { await refreshCampus(store, session) }
            }) { destination in
                NativeDestinationView(destination: destination)
                    .noticeToast(bottomInset: 12)
                    .environment(store)
                    .environment(session)
            }
            .task(id: session.token ?? session.restoringToken) {
                guard !store.isSample else { return }
                guard let token = session.token else {
                    // Mientras se renueva al abrir se muestran los datos guardados.
                    if session.restoringToken == nil { store.disconnect() }
                    return
                }
                store.connect(account: CampusStore.identity(token: token, email: session.email),
                              name: session.displayName, username: session.email.isEmpty ? session.username : session.email)
                await refreshCampus(store, session)
            }
            .task(id: store.account) {
                miuv.connect(account: store.account)
                await miuv.refreshIfStale()
            }
            .task(id: store.rejectedToken) {
                // Cualquier consulta rechazada (también la del perfil) pide un token nuevo.
                guard let rejected = store.rejectedToken else { return }
                _ = await session.refreshedToken(rejectedToken: rejected)
            }
            .task(id: SystemSyncKey(account: store.account, revision: store.agendaRevision, updated: store.lastUpdated,
                                   preferences: ios.preferences, loading: store.loading)) {
                guard !isolated, !store.loading else { return }
                await ios.synchronize(store.systemAgenda)
            }
            .task(id: phase) {
                guard !isolated, phase == .active else { return }
                ios.consumeOpenRequest()
                while !Task.isCancelled {
                    // Sin conexión al vencer el token: reintenta mientras se ven los datos guardados.
                    if !store.isSample, session.restoringToken != nil { session.renewIfNeeded() }
                    await ios.updateStatus()
                    if !store.loading { await ios.synchronize(store.systemAgenda) }
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                }
            }
            .onOpenURL { url in
                if GlassLink(url: url) != nil { ios.pendingURL = url }
            }
            .onReceive(NotificationCenter.default.publisher(for: .glassOpenRequested)) { _ in
                ios.consumeOpenRequest()
            }
            .onChange(of: phase) { _, phase in
                if phase == .background, !isolated, store.signedIn { ios.scheduleRefresh() }
                guard phase == .active, !store.isSample else { return }
                session.renewIfNeeded()
                // Al volver a la app, consulta otra vez si pasaron unos minutos.
                guard !store.loading, session.token != nil,
                      let updated = store.lastUpdated, updated.timeIntervalSinceNow < -300 else { return }
                Task { await refreshCampus(store, session) }
            }
        }
        .commands { CampusMenuCommands() }
        .backgroundTask(.appRefresh(IOSIntegration.refreshIdentifier)) {
            guard !isolated else { return }
            await refreshInBackground(store: store, session: session, ios: ios)
        }
    }

    private var customAccentColor: Color? {
        guard accent == "custom" else { return nil }
        return UIColor(hex: customAccent).map { Color($0) }
    }
}

private struct SystemSyncKey: Hashable {
    let account: String
    let revision: Int
    let updated: Date?
    let preferences: GlassPreferences
    let loading: Bool
}

@MainActor
private func refreshInBackground(store: CampusStore, session: EminusSession, ios: IOSIntegration) async {
    guard store.signedIn else { return }
    defer { if store.signedIn { ios.scheduleRefresh() } }
    guard !store.loading else { return }
    if session.token == nil || session.token.flatMap({ EminusJWT($0) }) == nil {
        guard session.keepsSession, await session.renew() else { return }
    }
    guard let token = session.token, !Task.isCancelled else { return }
    await store.refresh(token: token)
    if store.needsLogin, let renewed = await session.refreshedToken(rejectedToken: token) {
        await store.refresh(token: renewed)
    }
    guard !Task.isCancelled else { return }
    await ios.synchronize(store.systemAgenda)
}

enum AppAccent: String, CaseIterable, Identifiable {
    case blue, indigo, purple, green, teal, orange, pink, red
    var id: Self { self }
    var title: String {
        switch self {
        case .blue: return "Azul"
        case .indigo: return "Índigo"
        case .purple: return "Morado"
        case .green: return "Verde"
        case .teal: return "Turquesa"
        case .orange: return "Naranja"
        case .pink: return "Rosa"
        case .red: return "Rojo"
        }
    }
    var color: Color {
        switch self {
        case .blue: return .blue
        case .indigo: return .indigo
        case .purple: return .purple
        case .green: return .green
        case .teal: return .teal
        case .orange: return .orange
        case .pink: return .pink
        case .red: return .red
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case today, activities, courses, grades, miuv
    var id: Self { self }
    var title: String {
        switch self {
        case .today: return "Hoy"
        case .activities: return "Actividades"
        case .courses: return "Cursos"
        case .grades: return "Calificaciones"
        case .miuv: return "MiUV"
        }
    }
}

struct MainView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(MiUVStore.self) private var miuv
    @Environment(IOSIntegration.self) private var ios
    @State private var router = AppNavigationRouter(
        selection: AppTab(rawValue: UserDefaults.standard.string(forKey: "startTab") ?? "") ?? .today
    )
    @State private var showProfile = false
    @State private var showCredential = false
    @State private var selectedActivityID: String?
    @State private var selectedCourseID: String?

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.selection) {
            Tab("Hoy", systemImage: "sun.max", value: .today) {
                NavigationStack(path: $router.todayPath) {
                    TodayView(showProfile: $showProfile).campusRoutes().searchToolbar()
                }
            }
            Tab("Actividades", systemImage: "checklist", value: .activities) {
                NavigationStack(path: $router.activitiesPath) {
                    ActivitiesView(selectedActivityID: $selectedActivityID)
                        .campusRoutes()
                        .searchToolbar()
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) { ProfileButton(isPresented: $showProfile) }
                        }
                }
            }
            Tab("Cursos", systemImage: "books.vertical", value: .courses) {
                NavigationStack(path: $router.coursesPath) {
                    CoursesView(showProfile: $showProfile, selectedCourseID: $selectedCourseID)
                        .campusRoutes()
                        .searchToolbar()
                }
            }
            Tab("Calificaciones", systemImage: "chart.bar", value: .grades) {
                NavigationStack(path: $router.gradesPath) {
                    GradesView(showProfile: $showProfile).campusRoutes().searchToolbar()
                }
            }
            Tab("MiUV", systemImage: "graduationcap", value: .miuv) {
                NavigationStack(path: $router.miuvPath) {
                    MiUVView()
                        .campusRoutes()
                        .searchToolbar()
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) { ProfileButton(isPresented: $showProfile) }
                        }
                }
            }
        }
        // En iPad la barra de pestañas puede convertirse en barra lateral.
        .tabViewStyle(.sidebarAdaptable)
        .tabBarMinimizeBehavior(.onScrollDown)
        .environment(router)
        .environment(\.selectAppTab, SelectAppTabAction(router: router))
        .focusedSceneValue(\.campusCommands, CampusCommandActions(
            select: { router.select($0) },
            search: {
                showProfile = false
                router.openSearch()
            },
            refresh: {
                if router.selection == .miuv {
                    guard !miuv.loading, !miuv.needsPassword else { return }
                    Task { await miuv.refresh() }
                } else {
                    guard !store.isSample, !store.loading, session.token != nil else { return }
                    Task { await refreshCampus(store, session) }
                }
            },
            profile: { showProfile = true },
            credential: miuv.snapshot?.card != nil ? { showProfile = false; showCredential = true } : nil
        ))
        // Con una hoja abierta, el aviso se muestra dentro de ella y no detrás.
        .noticeToast(suppressed: showProfile || showCredential || session.destination != nil)
        .task(id: ios.pendingURL) { openPendingLink() }
        .onChange(of: store.hasLoaded) { _, _ in openPendingLink() }
        .onChange(of: store.loading) { _, _ in openPendingLink() }
        .onChange(of: session.destination?.id) { _, _ in openPendingLink() }
        .onChange(of: store.account) { _, _ in
            router.clearAllPaths()
            selectedActivityID = nil
            selectedCourseID = nil
            openPendingLink()
        }
        .sheet(isPresented: $showProfile) {
            ProfileSheetView()
                .noticeToast(bottomInset: 12)
        }
        .fullScreenCover(isPresented: $showCredential) {
            if let card = miuv.snapshot?.card {
                MiUVFullCard(card: card)
            }
        }
    }

    private func openPendingLink() {
        guard let url = ios.pendingURL, let link = GlassLink(url: url) else { return }
        // Conserva el editor abierto; procesa el enlace cuando la persona lo cierre.
        guard session.destination == nil else { return }
        // Espera la caché o la primera consulta sin perder el enlace del widget.
        if case .activity = link, !store.hasLoaded { return }
        if link == .next, !store.hasLoaded || store.loading { return }
        ios.pendingURL = nil
        showProfile = false
        switch link {
        case .today: router.selection = .today; router.todayPath = []
        case .courses: router.selection = .courses; router.coursesPath = []
        case .grades: router.selection = .grades; router.gradesPath = []
        case .miuv: router.selection = .miuv; router.miuvPath = []
        case .settings: showProfile = true
        case .next:
            router.selection = .activities
            // ActivitiesView decide si la muestra al lado de la lista o la abre encima.
            router.activitiesPath = []
            selectedActivityID = store.nextDue()?.id
        case let .activity(account, id):
            guard account == GlassAgenda.accountKey(store.account) else {
                store.notice = "Este enlace pertenece a otra cuenta de Eminus."
                return
            }
            router.selection = .activities
            router.activitiesPath = []
            selectedActivityID = id
        }
    }
}

// MARK: menú y atajos de teclado (iPad con teclado)

struct CampusCommandActions {
    let select: (AppTab) -> Void
    let search: () -> Void
    let refresh: () -> Void
    let profile: () -> Void
    let credential: (() -> Void)?
}

extension FocusedValues {
    @Entry var campusCommands: CampusCommandActions?
}

struct CampusMenuCommands: Commands {
    @FocusedValue(\.campusCommands) private var actions
    @FocusedValue(\.focusedActivity) private var activity

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Perfil y ajustes…") { actions?.profile() }
                .keyboardShortcut(",", modifiers: .command)
                .disabled(actions == nil)
        }
        CommandMenu("Ir") {
            ForEach(Array(AppTab.allCases.enumerated()), id: \.element) { index, tab in
                Button(tab.title) { actions?.select(tab) }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                    .disabled(actions == nil)
            }
            Divider()
            Button("Buscar") { actions?.search() }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(actions == nil)
            Button("Actualizar") { actions?.refresh() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(actions == nil)
            if let credential = actions?.credential {
                Divider()
                Button("Credencial UV") { credential() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
            }
        }
        CommandMenu("Actividad") {
            Button(activity?.isReady == true ? "Quitar de listas" : "Marcar lista para enviar") {
                activity?.toggleReady()
            }
            .keyboardShortcut("l", modifiers: .command)
            .disabled(activity == nil || activity?.activity.submitted == true)

            Button(activity?.isArchived == true ? "Desarchivar" : "Archivar") {
                activity?.toggleArchived()
            }
            .keyboardShortcut("a", modifiers: [.command, .shift])
            .disabled(activity == nil)

            Divider()

            Button(activity?.activity.submitted == true ? "Ver mi entrega" : "Preparar entrega") {
                activity?.openDelivery()
            }
            .keyboardShortcut("e", modifiers: .command)
            .disabled(activity == nil)
        }
    }
}
