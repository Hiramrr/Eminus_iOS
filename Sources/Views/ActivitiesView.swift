import SwiftUI

private enum ActivityListFilter: String, CaseIterable, Identifiable {
    case all = "Todas"
    case pending = "Pendientes"
    case submitted = "Entregadas"
    var id: Self { self }
}

struct ActivitiesView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var course: Course? = nil
    @Binding var selectedActivityID: String?
    @State private var filter: ActivityListFilter = .all
    @State private var courseFilterID: String?
    @State private var width: CGFloat = 0
    /// Plegadas por omisión: ya no requieren nada. Se recuerda entre aperturas.
    @AppStorage("activities.showSubmitted") private var showSubmitted = false

    init(course: Course? = nil, selectedActivityID: Binding<String?> = .constant(nil)) {
        self.course = course
        _selectedActivityID = selectedActivityID
    }

    private var usesSplitLayout: Bool {
        course == nil && sizeClass == .regular && width >= 780 && !dynamicTypeSize.isAccessibilitySize
    }

    private var pushedSelection: Binding<String?> {
        Binding(get: { usesSplitLayout ? nil : selectedActivityID },
                set: { selectedActivityID = $0 })
    }

    private var syncSubtitle: String {
        // Dentro de un curso, el subtítulo conserva su nombre.
        if let course { return course.displayTitle }
        if store.loading { return "Actualizando…" }
        if !store.isSample, let updated = store.lastUpdated {
            return "Actualizado \(DueFormat.ago(updated))"
        }
        return ""
    }

    var body: some View {
        // Cada minuto, para que «Hoy, 23:59» pase a «Venció» sin recargar.
        TimelineView(.everyMinute) { context in
            if usesSplitLayout {
                splitContent(now: context.date)
            } else {
                list(now: context.date, selectable: false)
                    .accessibilityIdentifier("activities-list")
                    .refreshable { await refreshCampus(store, session) }
            }
        }
        .measureWidth($width)
        // Un enlace o widget elige la actividad: sin columnas, se abre encima de la lista.
        .navigationDestination(item: pushedSelection) { id in ActivityDetailView(activityID: id) }
        .background { AmbientBackground(color: course?.tint ?? .accentColor) }
        .navigationTitle("Actividades")
        .navigationSubtitle(syncSubtitle)
        .navigationBarTitleDisplayMode(course == nil && !usesSplitLayout ? .large : .inline)
        .onChange(of: selectedActivityID, initial: true) { _, newID in
            revealSelectedIfNeeded(newID)
        }
        .sensoryFeedback(.selection, trigger: filter)
        .sensoryFeedback(.selection, trigger: showSubmitted)
        .sensoryFeedback(.selection, trigger: courseFilterID)
    }

    /// Si una actividad llega desde un widget o enlace profundo, ajusta los filtros para mostrarla.
    private func revealSelectedIfNeeded(_ id: String?) {
        guard let id, let activity = store.activitiesByID[id] else { return }
        if course == nil {
            // Un curso anterior no aparece en «todos los actuales»: se filtra por ese curso.
            if store.coursesByID[activity.courseID]?.current != true {
                courseFilterID = activity.courseID
            } else if let courseFilterID, courseFilterID != activity.courseID {
                self.courseFilterID = nil
            }
        }
        if activity.submitted {
            if filter == .pending { filter = .all }
            if filter == .all && !showSubmitted { showSubmitted = true }
        } else if filter == .submitted {
            filter = .all
        }
    }

    private struct FilteredData {
        let activities: [Activity]
        let upcoming: [Activity]
        let missed: [Activity]
        let submitted: [Activity]
        let activeCourse: Course?

        func visible(for filter: ActivityListFilter, showSubmitted: Bool) -> [Activity] {
            switch filter {
            case .pending: return upcoming + missed
            case .submitted: return submitted
            case .all: return upcoming + missed + (showSubmitted ? submitted : [])
            }
        }
    }

    private func filteredActivities(now: Date) -> FilteredData {
        let activeCourse = course ?? courseFilterID.flatMap { store.coursesByID[$0] }
        let all = activeCourse.map { store.activities(in: $0) }
            ?? store.activities.filter { store.coursesByID[$0.courseID]?.current == true }
        // Las archivadas solo aparecen en Hoy › Archivadas.
        let activities = all.filter { !store.isArchived($0) }
        let pending = activities.filter { !$0.submitted }
        // Lo próximo primero. Lo vencido sin entregar va aparte para no tapar lo que sí se puede entregar.
        let upcoming = pending.filter { !$0.hasDeadline || $0.deadline >= now }
            .sorted { $0.hasDeadline != $1.hasDeadline ? $0.hasDeadline : $0.deadline < $1.deadline }
        let missed = pending.filter { $0.hasDeadline && $0.deadline < now }.sorted { $0.deadline > $1.deadline }
        let submitted = activities.filter(\.submitted).sorted { $0.deadline > $1.deadline }
        return FilteredData(activities: activities, upcoming: upcoming, missed: missed, submitted: submitted, activeCourse: activeCourse)
    }

    private func splitContent(now: Date) -> some View {
        let data = filteredActivities(now: now)
        let visible = data.visible(for: filter, showSubmitted: showSubmitted)
        let visibleIDs = Set(visible.map(\.id))
        let activeID: String? = {
            if let selectedActivityID, visibleIDs.contains(selectedActivityID) {
                return selectedActivityID
            }
            // Una archivada no entra en la lista, pero si se pidió por enlace se muestra igual.
            if let selectedActivityID, let selected = store.activitiesByID[selectedActivityID], store.isArchived(selected) {
                return selectedActivityID
            }
            return visible.first?.id
        }()
        let sidebarWidth = min(max(width * 0.42, 340), 430)

        return HStack(spacing: 0) {
            list(now: now, selectable: true, activeSelectionID: activeID)
                .accessibilityIdentifier("activities-list")
                .refreshable { await refreshCampus(store, session) }
                .frame(width: sidebarWidth)
            Divider()
            Group {
                if let activeID {
                    ActivityDetailView(activityID: activeID, embedded: true)
                        .id(activeID)
                } else {
                    EmptyStateCard(
                        title: "Selecciona una actividad",
                        symbol: "checklist",
                        description: "Elige una actividad de la lista para ver sus instrucciones y entrega."
                    )
                    .padding(24)
                    .frame(maxWidth: 420)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func list(now: Date, selectable: Bool, activeSelectionID: String? = nil) -> some View {
        let data = filteredActivities(now: now)
        let activities = data.activities
        let upcoming = data.upcoming
        let missed = data.missed
        let submitted = data.submitted
        let pendingCount = upcoming.count + missed.count
        let displayCourse = data.activeCourse
        let completion = activities.isEmpty ? 0 : Double(submitted.count) / Double(activities.count)
        let accent = displayCourse?.tint ?? .accentColor

        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if store.isLoadingInitialActivities {
                    LoadingPlaceholder(title: "Consultando actividades", style: .activities)
                } else {
                    SyncBanner()

                    Card(padding: 18, tint: displayCourse?.tint) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 12) {
                                if let displayCourse {
                                    CourseBadge(course: displayCourse, size: 46)
                                } else {
                                    ZStack {
                                        ProgressRing(progress: completion, color: accent, lineWidth: 5)
                                        Text("\(Int((completion * 100).rounded()))%")
                                            .font(.caption2.bold().monospacedDigit())
                                            .foregroundStyle(accent)
                                    }
                                    .frame(width: 46, height: 46)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(displayCourse?.displayTitle ?? "Cursos actuales")
                                        .font(.headline)
                                        .lineLimit(2)
                                    Text("\(submitted.count) de \(activities.count) entregadas")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }

                            if displayCourse != nil {
                                ProgressView(value: Double(submitted.count), total: Double(max(activities.count, 1)))
                                    .tint(accent)
                                    .accessibilityLabel("Avance de entregas")
                            }

                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 8) { summaryPills(upcoming: upcoming.count, missed: missed.count, submitted: submitted.count, accent: accent) }
                                VStack(alignment: .leading, spacing: 6) { summaryPills(upcoming: upcoming.count, missed: missed.count, submitted: submitted.count, accent: accent) }
                            }
                        }
                    }

                    if dynamicTypeSize.isAccessibilitySize {
                        filters(total: activities.count, pending: pendingCount, submitted: submitted.count).pickerStyle(.menu)
                    } else {
                        filters(total: activities.count, pending: pendingCount, submitted: submitted.count).pickerStyle(.segmented)
                    }
                    // Con un filtro activo (por ejemplo, desde un enlace a un curso anterior) siempre hay salida.
                    if course == nil, store.currentCourses.count > 1 || courseFilterID != nil {
                        courseFilterBar
                    }

                    if activities.isEmpty {
                        let courseFailed = displayCourse.map { store.failedCourseIDs.contains($0.id) }
                            ?? (!store.failedCourseIDs.isEmpty || store.syncError != nil)
                        EmptyStateCard(
                            title: courseFailed ? "No se pudieron consultar" : "Sin actividades",
                            symbol: courseFailed ? "wifi.exclamationmark" : "checklist",
                            description: courseFailed
                                ? "Falló la consulta de actividades en Eminus."
                                : displayCourse == nil ? "Tus cursos actuales aún no tienen actividades." : "Este curso aún no tiene actividades.",
                            color: courseFailed ? .orange : accent,
                            actionTitle: courseFailed ? "Reintentar" : nil,
                            actionSymbol: courseFailed ? "arrow.clockwise" : nil,
                            action: courseFailed ? { Task { await refreshCampus(store, session) } } : nil
                        )
                    } else if filter == .pending && pendingCount == 0 {
                        // Si falló algún curso, no se puede afirmar que todo está entregado.
                        // En un curso concreto solo importa su propio fallo o un fallo general (sin cursos señalados).
                        let generalFailure = store.generalSyncFailed
                        let incomplete = generalFailure
                            || (displayCourse.map { store.failedCourseIDs.contains($0.id) } ?? !store.failedCourseIDs.isEmpty)
                        EmptyStateCard(
                            title: incomplete ? "Sin pendientes en lo consultado" : "Todo entregado",
                            symbol: incomplete ? "exclamationmark.triangle.fill" : "checkmark.seal.fill",
                            description: incomplete
                                ? "Falló la consulta de algún curso. Puede haber pendientes que aún no se ven."
                                : displayCourse == nil ? "No tienes actividades pendientes en tus cursos actuales." : "No tienes actividades pendientes en este curso.",
                            color: incomplete ? .orange : .green,
                            actionTitle: incomplete ? "Reintentar" : nil,
                            actionSymbol: incomplete ? "arrow.clockwise" : nil,
                            action: incomplete ? { Task { await refreshCampus(store, session) } } : nil
                        )
                    } else if filter == .submitted && submitted.isEmpty {
                        EmptyStateCard(
                            title: "Sin entregas",
                            symbol: "tray",
                            description: "Las actividades que entregues aparecerán aquí.",
                            color: .secondary
                        )
                    } else {
                        if filter != .submitted, !upcoming.isEmpty {
                            SectionHeader(title: "Por entregar", count: upcoming.count)
                            RowGroup {
                                ForEach(upcoming) { item in
                                    row(item, now: now, showCourse: displayCourse == nil, selectable: selectable, activeSelectionID: activeSelectionID)
                                }
                            }
                        }
                        if filter != .submitted, !missed.isEmpty {
                            SectionHeader(title: "Vencidas sin entregar", count: missed.count)
                            RowGroup {
                                ForEach(missed) { item in
                                    row(item, now: now, showCourse: displayCourse == nil, selectable: selectable, activeSelectionID: activeSelectionID)
                                }
                            }
                        }
                        if filter == .submitted {
                            SectionHeader(title: "Entregadas", count: submitted.count)
                            RowGroup {
                                ForEach(submitted) { item in
                                    row(item, now: now, showCourse: displayCourse == nil, selectable: selectable, activeSelectionID: activeSelectionID)
                                }
                            }
                        } else if filter == .all, !submitted.isEmpty {
                            CollapsibleSectionHeader(
                                title: "Entregadas",
                                count: submitted.count,
                                isExpanded: $showSubmitted,
                                expandedHint: "Oculta las entregadas",
                                collapsedHint: "Muestra las entregadas",
                                identifier: "toggle-submitted"
                            )
                            if showSubmitted {
                                RowGroup {
                                    ForEach(submitted) { item in
                                        row(item, now: now, showCourse: displayCourse == nil, selectable: selectable, activeSelectionID: activeSelectionID)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
            .readableWidth(selectable ? 520 : 720)
        }
    }

    @ViewBuilder private func summaryPills(upcoming: Int, missed: Int, submitted: Int, accent: Color) -> some View {
        InfoPill(text: "\(upcoming) por entregar", symbol: "clock", color: accent)
        if missed > 0 {
            InfoPill(text: "\(missed) \(missed == 1 ? "vencida" : "vencidas")", symbol: "exclamationmark.circle.fill", color: .red)
        }
        InfoPill(text: "\(submitted) \(submitted == 1 ? "entregada" : "entregadas")", symbol: "checkmark.circle.fill", color: .green)
    }

    private func row(_ activity: Activity, now: Date, showCourse: Bool, selectable: Bool, activeSelectionID: String?) -> some View {
        ActivityRow(
            activity: activity,
            now: now,
            showCourse: showCourse,
            selected: selectable && activeSelectionID == activity.id,
            onSelect: selectable ? {
                withAnimation(.snappy) { selectedActivityID = activity.id }
            } : nil
        )
    }

    private var courseFilterBar: some View {
        let selectedCourse = courseFilterID.flatMap { store.coursesByID[$0] }
        return HStack(spacing: 8) {
            FilterMenuChip(
                title: selectedCourse?.displayTitle ?? "Todos los cursos",
                symbol: selectedCourse?.symbol ?? "line.3.horizontal.decrease.circle",
                tint: selectedCourse?.tint ?? .accentColor,
                highlighted: selectedCourse != nil,
                accessibilityLabelText: "Filtrar por curso",
                accessibilityValueText: selectedCourse?.displayTitle ?? "Todos los cursos",
                identifier: "activities-course-filter"
            ) {
                Button {
                    withAnimation(.snappy) { courseFilterID = nil }
                } label: {
                    Label("Todos los cursos", systemImage: courseFilterID == nil ? "checkmark" : "books.vertical")
                }
                Divider()
                ForEach(store.currentCourses) { item in
                    Button {
                        withAnimation(.snappy) { courseFilterID = item.id }
                    } label: {
                        Label(item.displayTitle, systemImage: courseFilterID == item.id ? "checkmark" : item.symbol)
                    }
                }
            }

            if courseFilterID != nil {
                Button {
                    withAnimation(.snappy) { courseFilterID = nil }
                } label: {
                    Label("Limpiar", systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("Mostrar todos los cursos")
            }
            Spacer(minLength: 0)
        }
    }

    private func filters(total: Int, pending: Int, submitted: Int) -> some View {
        Picker("Mostrar actividades", selection: $filter.animation(.snappy)) {
            Text("Todas (\(total))").tag(ActivityListFilter.all)
            Text("Pendientes (\(pending))").tag(ActivityListFilter.pending)
            Text("Entregadas (\(submitted))").tag(ActivityListFilter.submitted)
        }
        .accessibilityIdentifier("activities-filter")
    }
}
