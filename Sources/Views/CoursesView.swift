import SwiftUI

struct CoursesView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var showProfile: Bool
    @Binding var selectedCourseID: String?
    @State private var showPast = false
    @State private var customizingCourse: Course?
    @State private var detailPath: [Route] = []
    @State private var width: CGFloat = 0

    init(showProfile: Binding<Bool>, selectedCourseID: Binding<String?> = .constant(nil)) {
        _showProfile = showProfile
        _selectedCourseID = selectedCourseID
    }

    private var usesSplitLayout: Bool {
        sizeClass == .regular && width >= 820 && !dynamicTypeSize.isAccessibilitySize
    }

    /// En iPad mediano las tarjetas forman una cuadrícula; en iPhone o barra lateral, una columna.
    private var columns: [GridItem] {
        if !usesSplitLayout && sizeClass == .regular && width >= 600 && !dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.adaptive(minimum: 300), spacing: 12)]
        }
        return [GridItem(.flexible())]
    }

    private var syncSubtitle: String {
        if store.loading { return "Actualizando…" }
        if !store.isSample, let updated = store.lastUpdated {
            return "Actualizado \(DueFormat.ago(updated))"
        }
        return ""
    }

    var body: some View {
        Group {
            if usesSplitLayout, store.hasLoaded, !store.courses.isEmpty {
                splitContent
            } else {
                courseList(selectable: false, activeSelectionID: nil)
                    .refreshable { await refreshCampus(store, session) }
            }
        }
        .measureWidth($width)
        .background { AmbientBackground() }
        .navigationTitle("Cursos")
        .navigationSubtitle(syncSubtitle)
        .navigationBarTitleDisplayMode(usesSplitLayout ? .inline : .large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { ProfileButton(isPresented: $showProfile) }
        }
        .onChange(of: selectedCourseID, initial: true) { _, newID in
            if let newID, let course = store.coursesByID[newID], !course.current {
                showPast = true
            }
            // Sin cursos actuales, el curso elegido por omisión es anterior: su grupo debe verse.
            if store.currentCourses.isEmpty, !store.courses.isEmpty { showPast = true }
        }
        // Los cursos pueden llegar después de abrir la pantalla.
        .onChange(of: store.courses.count) { _, _ in
            if store.currentCourses.isEmpty, !store.courses.isEmpty { showPast = true }
        }
        .sensoryFeedback(.selection, trigger: showPast)
        .sheet(item: $customizingCourse) { CourseAppearanceEditor(course: $0) }
    }

    private var splitContent: some View {
        let favorites = store.courses.filter { $0.current && $0.favorite }
        let current = store.courses.filter { $0.current && !$0.favorite }
        let past = store.courses.filter { !$0.current }
        let defaultID = favorites.first?.id ?? current.first?.id ?? past.first?.id
        let activeID: String? = {
            if let selectedCourseID, store.coursesByID[selectedCourseID] != nil {
                return selectedCourseID
            }
            return defaultID
        }()
        let sidebarWidth = min(max(width * 0.36, 310), 390)

        return HStack(spacing: 0) {
            courseList(selectable: true, activeSelectionID: activeID)
                .refreshable { await refreshCampus(store, session) }
                .frame(width: sidebarWidth)
            Divider()
            Group {
                if let activeID {
                    NavigationStack(path: $detailPath) {
                        CourseDetailView(courseID: activeID, embedded: true)
                            .id(activeID)
                            .campusRoutes()
                    }
                    // Al cambiar de curso se vacía la pila, salvo que ya apunte al curso nuevo
                    // (el menú contextual elige curso y sección a la vez).
                    .onChange(of: activeID) { _, newID in
                        if case let .coursePage(id, _)? = detailPath.first, id == newID { return }
                        detailPath = []
                    }
                } else {
                    EmptyStateCard(
                        title: "Selecciona un curso",
                        symbol: "books.vertical",
                        description: "Elige un curso de la lista para ver sus secciones y actividades."
                    )
                    .padding(24)
                    .frame(maxWidth: 420)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func courseList(selectable: Bool, activeSelectionID: String?) -> some View {
        let favorites = store.courses.filter { $0.current && $0.favorite }
        let current = store.courses.filter { $0.current && !$0.favorite }
        let past = store.courses.filter { !$0.current }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if !store.hasLoaded && store.syncError == nil && !store.needsLogin {
                    LoadingPlaceholder(title: "Consultando cursos", style: .courses)
                } else if store.courses.isEmpty {
                    SyncBanner()
                    EmptyStateCard(
                        title: "Sin cursos",
                        symbol: "books.vertical",
                        description: "Eminus no devolvió cursos para tu cuenta.",
                        actionTitle: store.syncError != nil ? "Reintentar" : nil,
                        actionSymbol: store.syncError != nil ? "arrow.clockwise" : nil,
                        action: store.syncError != nil ? { Task { await refreshCampus(store, session) } } : nil
                    )
                } else {
                    SyncBanner()
                    if !favorites.isEmpty {
                        SectionHeader(title: "Favoritos", count: favorites.count)
                        cards(favorites, selectable: selectable, activeSelectionID: activeSelectionID)
                    }
                    if !current.isEmpty {
                        SectionHeader(title: favorites.isEmpty ? "Cursos actuales" : "Otros cursos actuales", count: current.count)
                        cards(current, selectable: selectable, activeSelectionID: activeSelectionID)
                    }
                    if !past.isEmpty {
                        CollapsibleSectionHeader(
                            title: "Anteriores",
                            count: past.count,
                            isExpanded: $showPast,
                            expandedValue: "Visibles",
                            collapsedValue: "Ocultos",
                            expandedHint: "Oculta los cursos anteriores",
                            collapsedHint: "Muestra los cursos anteriores",
                            identifier: "toggle-past"
                        )
                        if showPast {
                            cards(past, selectable: selectable, activeSelectionID: activeSelectionID)
                                .transition(.opacity)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, selectable ? 8 : 0)
            .padding(.bottom, 24)
            .readableWidth(selectable ? 480 : sizeClass == .regular ? 1100 : 720)
        }
    }

    private func cards(_ courses: [Course], selectable: Bool, activeSelectionID: String?) -> some View {
        LazyVGrid(columns: selectable ? [GridItem(.flexible())] : columns, alignment: .leading, spacing: 12) {
            ForEach(courses) { course in
                CourseCard(
                    course: course,
                    selected: selectable && activeSelectionID == course.id,
                    onSelect: selectable ? {
                        withAnimation(.snappy) { selectedCourseID = course.id }
                    } : nil,
                    onOpenPage: selectable ? { page in
                        selectedCourseID = course.id
                        detailPath = [.coursePage(course.id, page)]
                    } : nil
                ) {
                    customizingCourse = $0
                }
            }
        }
    }
}

struct CourseCard: View {
    @Environment(CampusStore.self) private var store
    @Environment(AppNavigationRouter.self) private var router
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let course: Course
    var selected = false
    var onSelect: (() -> Void)? = nil
    var onOpenPage: ((CoursePage) -> Void)? = nil
    let customize: (Course) -> Void

    var body: some View {
        let now = Date.now
        let pending = store.pending(in: course, now: now)
        let all = store.activities(in: course)
        let submitted = all.filter(\.submitted).count
        let next = pending.first { $0.hasDeadline && $0.deadline >= now }
        let shape = RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous)
        let dragText = course.teacher.isEmpty
            ? course.displayTitle
            : "\(course.displayTitle)\nDocente: \(course.displayTeacher)"

        Group {
            if let onSelect {
                Button(action: onSelect) {
                    cardBody(pending: pending, all: all, submitted: submitted, next: next, now: now, shape: shape)
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
            } else {
                NavigationLink(value: Route.course(course.id)) {
                    cardBody(pending: pending, all: all, submitted: submitted, next: next, now: now, shape: shape)
                }
            }
        }
        .buttonStyle(CardPressStyle())
        .hoverEffect(onSelect != nil ? .highlight : .lift)
        .draggable(dragText) {
            Label(course.displayTitle, systemImage: course.symbol)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .accessibilityIdentifier("course-\(course.id)")
        .contextMenu {
            Button("Cambiar icono y color", systemImage: "paintpalette") { customize(course) }
            Divider()
            Button("Contenido", systemImage: CoursePage.content.symbol) {
                open(.content)
            }
            Button("Integrantes", systemImage: CoursePage.members.symbol) {
                open(.members)
            }
            Button("Foros", systemImage: CoursePage.forums.symbol) {
                open(.forums)
            }
            Divider()
            Button("Copiar nombre", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = dragText
                store.showNotice("Curso copiado al portapapeles.", kind: .success)
            }
        }
    }

    private func open(_ page: CoursePage) {
        if let onOpenPage {
            onOpenPage(page)
        } else {
            router.openCoursePage(course.id, page)
        }
    }

    private func cardBody(pending: [Activity], all: [Activity], submitted: Int, next: Activity?, now: Date, shape: RoundedRectangle) -> some View {
        let accessible = dynamicTypeSize.isAccessibilitySize
        let progress = all.isEmpty ? 0 : Double(submitted) / Double(all.count)
        return HStack(spacing: 14) {
            if !accessible {
                CourseBadge(course: course, size: 54)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(course.displayTitle)
                        .font(.headline)
                        .multilineTextAlignment(.leading)
                        .lineLimit(accessible ? 3 : 2)
                    if course.favorite, !accessible {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .accessibilityHidden(true)
                    }
                }
                if !course.teacher.isEmpty {
                    Text(course.displayTeacher)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(accessible ? 2 : 1)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        statusLabel(pending: pending)
                        if let next {
                            Text("·").foregroundStyle(.tertiary)
                            Text(DueFormat.chip(next, now: now)).lineLimit(1)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        statusLabel(pending: pending)
                        if let next {
                            Text(DueFormat.chip(next, now: now)).lineLimit(1)
                        }
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if !accessible, !all.isEmpty {
                ZStack {
                    ProgressRing(progress: progress, color: course.tint, lineWidth: 4)
                    Text("\(Int((progress * 100).rounded()))%")
                        .font(.caption2.bold().monospacedDigit())
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 2)
                }
                .frame(width: 40, height: 40)
                .accessibilityLabel("\(submitted) de \(all.count) entregadas")
            }
        }
        .padding(14)
        // Iguala la altura de las tarjetas de una misma fila en iPad.
        .frame(maxHeight: .infinity)
        .background {
            shape.fill(selected ? course.tint.opacity(0.14) : Color(.secondarySystemGroupedBackground))
        }
        .overlay {
            shape.strokeBorder(
                selected ? course.tint.opacity(0.55) : Color.primary.opacity(cardStyle == .soft ? 0.06 : 0.1),
                lineWidth: selected ? 1.5 : 1
            )
        }
        .contentShape(shape)
    }

    @ViewBuilder private func statusLabel(pending: [Activity]) -> some View {
        // Si la última consulta falló, avisa que lo mostrado puede estar viejo.
        if store.failedCourseIDs.contains(course.id) {
            Label("Sin actualizar", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                .foregroundStyle(.orange)
                .fixedSize()
        } else if !course.current {
            Text("Concluido")
        } else if pending.isEmpty {
            Label("Al día", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        } else {
            Label("\(pending.count) \(pending.count == 1 ? "pendiente" : "pendientes")", systemImage: "tray.full.fill")
                .foregroundStyle(course.tint)
                .fixedSize()
        }
    }
}

struct ProgressRing: View {
    let progress: Double
    let color: Color
    var lineWidth: CGFloat = 4

    var body: some View {
        let clamped = max(0, min(progress, 1))
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            if clamped > 0 {
                Circle()
                    .trim(from: 0, to: clamped)
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .animation(.smooth(duration: 0.4), value: clamped)
    }
}

struct CourseDetailView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let courseID: String
    var embedded = false
    @State private var editingAppearance = false
    @State private var coverData: Data?
    @State private var showSubmitted = false
    @State private var width: CGFloat = 0

    private var sectionColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible())]
        }
        if width >= 660 {
            return [GridItem(.adaptive(minimum: 118), spacing: 10)]
        }
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
    }

    var body: some View {
        if let course = store.coursesByID[courseID] {
            TimelineView(.everyMinute) { context in
                content(course, now: context.date)
            }
            .task(id: course.imageURL, priority: .utility) {
                coverData = nil
                guard !store.isSample, let url = course.imageURL else { return }
                let loaded = try? await EminusAPI().image(at: url)
                withAnimation(.easeInOut(duration: 0.3)) { coverData = loaded }
            }
        } else {
            EmptyStateCard(
                title: "Curso no disponible",
                symbol: "books.vertical",
                description: "Ya no aparece en tu lista de Eminus."
            )
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if !embedded { Color(.systemGroupedBackground).ignoresSafeArea() } }
        }
    }

    private func content(_ course: Course, now: Date) -> some View {
        let all = store.activities(in: course)
        let pending = store.pending(in: course, now: now)
        let upcoming = pending.filter { !$0.hasDeadline || $0.deadline >= now }
        let overdue = pending.filter { $0.hasDeadline && $0.deadline < now }
        let submitted = all.filter(\.submitted).sorted { $0.deadline > $1.deadline }
        let average = store.average(in: course)
        let completion = all.isEmpty ? 0 : Double(submitted.count) / Double(all.count)
        let statsLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(course, submittedCount: submitted.count, totalCount: all.count, completion: completion)

                statsLayout {
                    StatTile(value: "\(pending.count)", title: "Pendientes", symbol: "tray.full.fill", color: course.tint)
                    StatTile(value: "\(submitted.count)", title: "Entregadas", symbol: "checkmark.circle.fill", color: .green)
                    StatTile(value: average.map(Grade.average) ?? "—", title: "Promedio", symbol: "chart.bar.fill",
                             color: average.map(Grade.color) ?? .secondary)
                }
                .padding(.horizontal, 16)

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Secciones del curso")
                    LazyVGrid(columns: sectionColumns, spacing: 10) {
                        ForEach(CoursePage.allCases) { page in
                            let badge = sectionBadge(for: page, totalActivities: all.count, pendingCount: pending.count, completion: completion)
                            NavigationLink(value: Route.coursePage(course.id, page)) {
                                if dynamicTypeSize.isAccessibilitySize {
                                    sectionAccessibleRow(page, course: course, badge: badge)
                                } else {
                                    sectionTile(page, course: course, badge: badge)
                                }
                            }
                            .buttonStyle(CardPressStyle())
                            .hoverEffect(.lift)
                            .accessibilityIdentifier("page-\(page.eminusSection)")
                        }
                    }
                }
                .padding(.horizontal, 16)

                VStack(alignment: .leading, spacing: 10) {
                    if store.isLoadingInitialActivities && all.isEmpty {
                        LoadingPlaceholder(title: "Consultando actividades", style: .activities)
                    } else {
                        if !upcoming.isEmpty {
                            SectionHeader(title: "Próximas actividades", count: upcoming.count)
                            RowGroup { ForEach(upcoming) { ActivityRow(activity: $0, now: now, showCourse: false) } }
                        }
                        if !overdue.isEmpty {
                            SectionHeader(title: "Vencidas sin entregar", count: overdue.count)
                            RowGroup { ForEach(overdue) { ActivityRow(activity: $0, now: now, showCourse: false) } }
                        }
                        if !submitted.isEmpty {
                            let expandByDefault = upcoming.isEmpty && overdue.isEmpty
                            if expandByDefault {
                                SectionHeader(title: "Entregadas", count: submitted.count)
                                RowGroup { ForEach(submitted) { ActivityRow(activity: $0, now: now, showCourse: false) } }
                            } else {
                                CollapsibleSectionHeader(
                                    title: "Entregadas",
                                    count: submitted.count,
                                    isExpanded: $showSubmitted,
                                    expandedHint: "Oculta las entregadas",
                                    collapsedHint: "Muestra las entregadas"
                                )
                                if showSubmitted {
                                    RowGroup { ForEach(submitted) { ActivityRow(activity: $0, now: now, showCourse: false) } }
                                        .transition(.opacity)
                                }
                            }
                        }
                        if upcoming.isEmpty && overdue.isEmpty && submitted.isEmpty {
                            let failed = store.failedCourseIDs.contains(course.id)
                            EmptyStateCard(
                                title: failed ? "No se pudieron consultar" : "Sin actividades",
                                symbol: failed ? "wifi.exclamationmark" : "checklist",
                                description: failed
                                    ? "Falló la consulta de actividades de este curso."
                                    : "Este curso aún no tiene actividades.",
                                color: failed ? .orange : course.tint,
                                actionTitle: failed ? "Reintentar" : nil,
                                actionSymbol: failed ? "arrow.clockwise" : nil,
                                action: failed ? { Task { await refreshCampus(store, session) } } : nil
                            )
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 28)
            .readableWidth(sizeClass == .regular ? 900 : 720)
        }
        .measureWidth($width)
        .background {
            if !embedded {
                AmbientBackground(color: course.tint)
            }
        }
        .navigationTitle(embedded ? "" : course.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !embedded {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Personalizar", systemImage: "paintpalette") { editingAppearance = true }
                        .hoverEffect(.highlight)
                        .accessibilityIdentifier("customize-course")
                }
            }
        }
        .sheet(isPresented: $editingAppearance) { CourseAppearanceEditor(course: course) }
        .refreshable { await refreshCampus(store, session) }
        .sensoryFeedback(.selection, trigger: showSubmitted)
    }

    private func sectionBadge(for page: CoursePage, totalActivities: Int, pendingCount: Int, completion: Double) -> String? {
        switch page {
        case .activities:
            guard totalActivities > 0 else { return nil }
            if pendingCount > 0 {
                return pendingCount == 1 ? "1 pendiente" : "\(pendingCount) pendientes"
            }
            return "\(totalActivities)"
        case .tracking:
            guard totalActivities > 0 else { return nil }
            return "\(Int((completion * 100).rounded()))%"
        default:
            return nil
        }
    }

    private func sectionBadgePillText(for page: CoursePage, badge: String) -> String {
        if page == .activities, let number = badge.split(separator: " ").first {
            return String(number)
        }
        return badge
    }

    private func sectionTile(_ page: CoursePage, course: Course, badge: String?) -> some View {
        let shape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
        return VStack(spacing: 8) {
            IconBadge(symbol: page.symbol, color: course.tint, size: 38)
            Text(page.rawValue)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 84)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(Color(.secondarySystemGroupedBackground), in: shape)
        .overlay(alignment: .topTrailing) {
            if page == .library {
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(course.tint)
                    .padding(7)
                    .accessibilityHidden(true)
            } else if let badge {
                Text(sectionBadgePillText(for: page, badge: badge))
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(page == .activities && badge.contains("pendiente") ? Color.contrastingForeground(for: course.tint) : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        page == .activities && badge.contains("pendiente")
                            ? AnyShapeStyle(course.tint)
                            : AnyShapeStyle(Color.secondary.opacity(0.14)),
                        in: Capsule()
                    )
                    .padding(7)
                    .accessibilityHidden(true)
            }
        }
        .overlay {
            shape.strokeBorder(Color.primary.opacity(cardStyle == .soft ? 0.06 : 0.1), lineWidth: 1)
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(badge.map { "\(page.rawValue), \($0)" } ?? (page == .library ? "\(page.rawValue), se abre fuera de Eminus" : page.rawValue))
    }

    private func sectionAccessibleRow(_ page: CoursePage, course: Course, badge: String?) -> some View {
        let shape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
        return HStack(spacing: 12) {
            IconBadge(symbol: page.symbol, color: course.tint, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.rawValue)
                    .font(.headline)
                    .foregroundStyle(.primary)
                if let badge {
                    Text(badge)
                        .font(.subheadline)
                        .foregroundStyle(page == .activities && badge.contains("pendiente") ? course.tint : .secondary)
                } else if page == .library {
                    Text("Se abre fuera de Eminus")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: page == .library ? "arrow.up.right" : "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: shape)
        .overlay {
            shape.strokeBorder(Color.primary.opacity(cardStyle == .soft ? 0.06 : 0.1), lineWidth: 1)
        }
        .contentShape(shape)
    }

    private func header(_ course: Course, submittedCount: Int, totalCount: Int, completion: Double) -> some View {
        let coverImage = coverData.flatMap(UIImage.init(data:))
        return HeroCard(
            course: course,
            coverImage: coverImage,
            watermarkOffset: CGSize(width: 30, height: -10),
            padding: 20
        ) { theme in
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 10) {
                    let symbolRadius = cardStyle.emblemRadius(for: 54)
                    Group {
                        if cardStyle == .simple {
                            Image(systemName: course.symbol)
                                .font(.system(size: 24, weight: .semibold))
                                .frame(width: 54, height: 54)
                                .background(theme.subtlePillBackground, in: RoundedRectangle(cornerRadius: symbolRadius, style: .continuous))
                        } else {
                            Image(systemName: course.symbol)
                                .font(.system(size: 24, weight: .semibold))
                                .frame(width: 54, height: 54)
                                .glassEffect(.regular.tint(.white.opacity(0.12)), in: RoundedRectangle(cornerRadius: symbolRadius, style: .continuous))
                        }
                    }
                    .accessibilityHidden(true)

                    Spacer(minLength: 8)

                    HStack(spacing: 8) {
                        if course.favorite {
                            Label("Favorito", systemImage: "star.fill")
                                .labelStyle(.iconOnly)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.yellow)
                                .frame(width: 34, height: 34)
                                .background(theme.pillBackground, in: Circle())
                                .accessibilityLabel("Curso favorito")
                        }
                        if embedded {
                            Button {
                                editingAppearance = true
                            } label: {
                                Label("Personalizar", systemImage: "paintpalette")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(theme.pillBackground, in: Capsule())
                            }
                            .buttonStyle(CardPressStyle())
                            .hoverEffect(.highlight)
                            .accessibilityIdentifier("customize-course")
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(course.displayTitle)
                        .displayFont(.title)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if !course.teacher.isEmpty {
                        Label(course.displayTeacher, systemImage: "person.fill")
                            .font(.subheadline.weight(.medium))
                            .opacity(0.92)
                    }
                    if let end = course.endsAt {
                        Label((course.current ? "Termina el " : "Terminó el ") + end.formatted(.dateTime.day().month(.wide).year()),
                              systemImage: "flag.checkered")
                            .font(.footnote.weight(.medium))
                            .opacity(0.85)
                    } else if !course.current {
                        Label("Curso concluido", systemImage: "archivebox")
                            .font(.footnote.weight(.medium))
                            .opacity(0.85)
                    }
                }

                if totalCount > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Avance de entregas")
                                .font(.caption.weight(.semibold))
                                .opacity(0.88)
                            Spacer()
                            Text("\(submittedCount) de \(totalCount) · \(Int((completion * 100).rounded()))%")
                                .font(.caption.weight(.bold).monospacedDigit())
                        }
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(theme.foreground.opacity(0.24))
                                Capsule().fill(theme.foreground)
                                    .frame(width: proxy.size.width * max(0, min(completion, 1)))
                            }
                        }
                        .frame(height: 6)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(theme.pillBackground, in: RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, embedded ? 12 : 8)
    }
}
