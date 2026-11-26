import SwiftUI

struct GradesView: View {
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(MiUVStore.self) private var miuv
    @Binding var showProfile: Bool
    @State private var expanded: Set<String> = []
    @State private var width: CGFloat = 0

    private var usesTwoColumnLayout: Bool {
        sizeClass == .regular && width >= 820 && !dynamicTypeSize.isAccessibilitySize
    }

    private var syncSubtitle: String {
        if store.loading { return "Actualizando…" }
        if !store.isSample, let updated = store.lastUpdated {
            return "Actualizado \(DueFormat.ago(updated))"
        }
        return ""
    }

    var body: some View {
        let rows = store.courses.compactMap { course -> (Course, Double?, [Activity])? in
            let graded = store.graded(in: course)
            guard course.current || !graded.isEmpty else { return nil }
            return (course, store.average(in: course), graded)
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if store.isLoadingInitialActivities {
                    LoadingPlaceholder(title: "Consultando calificaciones", style: .grades)
                } else {
                    SyncBanner()
                    if usesTwoColumnLayout {
                        HStack(alignment: .top, spacing: 20) {
                            VStack(alignment: .leading, spacing: 12) {
                                summary
                                miuvGradesLink
                            }
                            .frame(width: min(max(width * 0.34, 310), 360))

                            LazyVStack(alignment: .leading, spacing: 12) {
                                coursesSection(rows: rows)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        summary
                        miuvGradesLink
                        coursesSection(rows: rows)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth(usesTwoColumnLayout ? 1120 : 720)
        }
        .measureWidth($width)
        .background { AmbientBackground(color: store.overallAverage.map(Grade.color) ?? .green) }
        .navigationTitle("Calificaciones")
        .navigationSubtitle(syncSubtitle)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { ProfileButton(isPresented: $showProfile) }
        }
        .refreshable { await refreshCampus(store, session) }
        .sensoryFeedback(.selection, trigger: expanded)
    }

    private var miuvGradesLink: some View {
        let summaryText = miuv.snapshot.map { MiUVRoute.grades.summary($0, now: .now) }
            ?? "Calificaciones del kárdex por periodo"
        return NavigationLink { MiUVDetail(route: .grades) } label: {
            Card(padding: 0) {
                HStack(spacing: 14) {
                    IconBadge(symbol: MiUVRoute.grades.symbol, color: MiUVRoute.grades.color, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kárdex en MiUV").font(.body.weight(.semibold)).foregroundStyle(.primary)
                        Text(summaryText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
        }
        .buttonStyle(CardPressStyle())
        .hoverEffect(.highlight)
        .accessibilityIdentifier("miuv-grades-link")
    }

    @ViewBuilder private func coursesSection(rows: [(Course, Double?, [Activity])]) -> some View {
        let currentRows = rows.filter { $0.0.current }
        let pastRows = rows.filter { !$0.0.current }
        if rows.allSatisfy({ $0.2.isEmpty }) {
            let failed = !store.failedCourseIDs.isEmpty || store.syncError != nil
            EmptyStateCard(
                title: failed ? "No se pudieron consultar las calificaciones" : "Sin calificaciones",
                symbol: failed ? "wifi.exclamationmark" : "chart.bar",
                description: failed
                    ? "Falló la consulta de algunos cursos en Eminus."
                    : "Aparecerán cuando tus docentes califiquen en Eminus.",
                color: failed ? .orange : .green,
                actionTitle: failed ? "Reintentar" : nil,
                actionSymbol: failed ? "arrow.clockwise" : nil,
                action: failed ? { Task { await refreshCampus(store, session) } } : nil
            )
            .padding(.top, 8)
        } else {
            let expandable = Set(rows.filter { !$0.2.isEmpty }.map(\.0.id))
            let allOpen = expandable.isSubset(of: expanded)
            let headerLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(alignment: .lastTextBaseline))
            if !currentRows.isEmpty {
                headerLayout {
                    SectionHeader(title: "Cursos actuales", count: currentRows.count)
                    Button(allOpen ? "Ocultar notas" : "Ver todas las notas") {
                        withAnimation(.snappy) { expanded = allOpen ? [] : expandable }
                    }
                    .font(.subheadline.weight(.medium))
                    .hoverEffect(.highlight)
                    .accessibilityIdentifier("grades-expand-all")
                }
                ForEach(currentRows, id: \.0.id) { course, average, graded in
                    CourseGradeCard(course: course, average: average, graded: graded,
                                    expanded: expanded.contains(course.id)) {
                        toggleCourse(course.id)
                    }
                }
            }
            if !pastRows.isEmpty {
                SectionHeader(title: "Cursos anteriores", count: pastRows.count)
                ForEach(pastRows, id: \.0.id) { course, average, graded in
                    CourseGradeCard(course: course, average: average, graded: graded,
                                    expanded: expanded.contains(course.id)) {
                        toggleCourse(course.id)
                    }
                }
            }
        }
    }

    private func toggleCourse(_ id: String) {
        withAnimation(.snappy) {
            if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
        }
    }

    private var summary: some View {
        let average = store.overallAverage
        let current = store.currentCourses
        let graded = current.flatMap { store.graded(in: $0) }.count
        let submitted = current.reduce(0) { $0 + store.submittedCount(in: $1) }
        let color = average.map(Grade.color) ?? .secondary
        let accessible = dynamicTypeSize.isAccessibilitySize
        let layout = accessible
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 18))

        return Card(padding: 18, tint: average != nil ? color : nil) {
            VStack(alignment: .leading, spacing: 14) {
                layout {
                    if let average {
                        if accessible {
                            Text("\(Grade.average(average)) de 10")
                                .displayFont(.title).monospacedDigit()
                                .foregroundStyle(color)
                                .accessibilityIdentifier("overall-average")
                        } else {
                            ZStack {
                                ProgressRing(progress: average / 10, color: color, lineWidth: 9)
                                VStack(spacing: 0) {
                                    Text(Grade.average(average))
                                        .displayFont(.title).monospacedDigit()
                                        .contentTransition(.numericText())
                                        .accessibilityIdentifier("overall-average")
                                    Text("de 10").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 96, height: 96)
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("Promedio \(Grade.average(average)) de 10")
                        }
                    } else {
                        Text("Sin promedio")
                            .displayFont(.title3)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("overall-average")
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Promedio de actividades en Eminus").font(.headline)
                        Text("Promedio simple de \(graded) \(graded == 1 ? "actividad calificada" : "actividades calificadas") en \(current.count) \(current.count == 1 ? "curso actual" : "cursos actuales").")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Calculado en la app con lo que registra Eminus.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !accessible {
                        Spacer(minLength: 0)
                    }
                }

                if graded > 0 {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            InfoPill(text: "\(graded) calificadas", symbol: "star.fill", color: color)
                            InfoPill(text: "\(submitted) entregas", symbol: "checkmark.circle.fill", color: .secondary)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            InfoPill(text: "\(graded) calificadas", symbol: "star.fill", color: color)
                            InfoPill(text: "\(submitted) entregas", symbol: "checkmark.circle.fill", color: .secondary)
                        }
                    }
                }
            }
        }
    }
}

private struct CourseGradeCard: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let course: Course
    let average: Double?
    let graded: [Activity]
    let expanded: Bool
    let toggle: () -> Void

    var body: some View {
        let accessible = dynamicTypeSize.isAccessibilitySize
        let shape = RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous)
        let progress = max(0, min((average ?? 0) / 10, 1))
        let gradeColor = average.map(Grade.color) ?? .secondary

        VStack(alignment: .leading, spacing: 12) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    if !accessible {
                        CourseBadge(course: course, size: 42)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(course.displayTitle)
                                .font(.subheadline.weight(.semibold))
                                .multilineTextAlignment(.leading)
                                .lineLimit(accessible ? 3 : 1)
                            if !course.current {
                                InfoPill(text: "Anterior", color: .secondary)
                            }
                            if !graded.isEmpty, !accessible {
                                Text(graded.count == 1 ? "1 nota" : "\(graded.count) notas")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(gradeColor.opacity(0.16))
                                Capsule().fill(gradeColor)
                                    .frame(width: proxy.size.width * progress)
                                    .animation(.smooth(duration: 0.4), value: progress)
                            }
                        }
                        .frame(height: 8)
                    }
                    Text(average.map(Grade.average) ?? "—")
                        .displayFont(.title3).monospacedDigit()
                        .foregroundStyle(gradeColor)
                        .frame(minWidth: 44, alignment: .trailing)
                    if !graded.isEmpty {
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(expanded ? 0 : -90))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(CardPressStyle())
            .disabled(graded.isEmpty)
            .hoverEffect(.highlight)
            .accessibilityValue(graded.isEmpty ? "Sin calificaciones" : expanded ? "Notas visibles" : "Notas ocultas")
            .accessibilityHint(graded.isEmpty ? "" : expanded ? "Oculta las calificaciones del curso" : "Muestra las calificaciones del curso")
            .accessibilityIdentifier("grades-\(course.id)")

            if expanded {
                VStack(spacing: 0) {
                    ForEach(graded) { activity in
                        let itemColor = activity.score.map { Grade.color($0 * 10) } ?? .primary
                        NavigationLink(value: Route.activity(activity.id)) {
                            let rowLayout = accessible
                                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
                            rowLayout {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(activity.title)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(accessible ? 3 : 2)
                                        .multilineTextAlignment(.leading)
                                    if activity.hasDeadline {
                                        Text(DueFormat.compact(activity.deadline))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                if !accessible { Spacer(minLength: 8) }
                                InfoPill(
                                    text: Grade.text(activity.grade ?? 0, of: activity.maximumGrade),
                                    color: itemColor
                                )
                                .monospacedDigit()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(CardPressStyle())
                        .hoverEffect(.highlight)
                        .contextMenu { ActivityActions(activity: activity) }
                        if activity.id != graded.last?.id { Divider() }
                    }
                }
                .padding(.leading, accessible ? 0 : 54)
                .transition(.opacity)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: shape)
        .overlay {
            shape.strokeBorder(Color.primary.opacity(cardStyle == .soft ? 0.06 : 0.1), lineWidth: 1)
        }
        .contextMenu {
            if let average {
                Button("Copiar promedio", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = "\(course.displayTitle): \(Grade.average(average))"
                    store.showNotice("Promedio copiado al portapapeles.", kind: .success)
                }
            }
            if !graded.isEmpty {
                Button(expanded ? "Ocultar notas" : "Ver notas", systemImage: expanded ? "chevron.up" : "chevron.down") {
                    toggle()
                }
            }
        }
    }
}
