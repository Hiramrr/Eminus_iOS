import SwiftUI

struct TodayView: View {
    @Environment(CampusStore.self) private var store
    @Environment(MiUVStore.self) private var miuv
    @Environment(EminusSession.self) private var session
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var showProfile: Bool
    @State private var filter: AgendaFilter = .pending
    @State private var width: CGFloat = 0
    @AppStorage("today.showSummary") private var showSummary = true
    @AppStorage("today.showClasses") private var showClasses = true
    @AppStorage("today.showNextDue") private var showNextDue = true
    @AppStorage("profile.preferredName") private var preferredName = ""

    private var usesDashboardSplit: Bool {
        sizeClass == .regular && width >= 860 && !dynamicTypeSize.isAccessibilitySize
    }

    private var usesSideBySideCards: Bool {
        sizeClass == .regular && width >= 660 && !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            content(now: context.date)
        }
        .measureWidth($width)
        .background { AmbientBackground() }
        .navigationTitle("Hoy")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // En iPad el saludo ya es el título de la página y la barra lateral marca «Hoy».
            if sizeClass == .regular {
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
            }
            ToolbarItem(placement: .topBarTrailing) { ProfileButton(isPresented: $showProfile) }
        }
        .refreshable { await refreshCampus(store, session) }
        .sensoryFeedback(.selection, trigger: filter)
    }

    private func content(now: Date) -> some View {
        let pending = store.grouped(.pending, now: now)
        let groups = filter == .pending ? pending : store.grouped(filter, now: now)
        let next = pending.first { $0.group != .overdue && $0.group != .undated }?.items.first
        let nextDue = showNextDue && filter == .pending ? next : nil
        let hasSidebarCards = showClasses || nextDue != nil
        return ScrollViewReader { proxy in ScrollView {
            if usesDashboardSplit, hasSidebarCards, !store.isLoadingInitialActivities {
                // iPad ancho: dos columnas desde arriba. A la izquierda el saludo, el resumen y la agenda;
                // a la derecha lo de ahora (siguiente entrega y clases). Cada columna alinea sus bordes.
                HStack(alignment: .top, spacing: 24) {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        header(now: now)
                        SyncBanner()
                        if showSummary {
                            summary(groups: pending) { group in show(group, proxy: proxy) }
                                .accessibilityIdentifier("today-summary")
                        }
                        agendaFilterPicker
                            .padding(.top, 4)
                        list(groups: groups, now: now)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 20) {
                        if let nextDue { NextDueCard(activity: nextDue, now: now) }
                        if showClasses { MiUVTodayCard(now: now) }
                    }
                    // Cada tarjeta toma su altura natural; sin esto se estiran hasta el largo de la agenda.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: min(max(width * 0.34, 320), 380))
                    .padding(.top, 6)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
                .readableWidth(1180)
            } else {
            LazyVStack(alignment: .leading, spacing: 14) {
                header(now: now)
                if store.isLoadingInitialActivities {
                    LoadingPlaceholder(title: "Consultando actividades", style: .agenda)
                } else {
                    SyncBanner()
                    // Las tarjetas de arriba llevan más aire entre sí que la agenda.
                    VStack(alignment: .leading, spacing: 20) {
                        if showSummary {
                            summary(groups: pending) { group in show(group, proxy: proxy) }
                                .accessibilityIdentifier("today-summary")
                        }
                        // En iPad mediano la siguiente entrega y las clases van lado a lado con igual altura.
                        // Lado a lado solo si la tarjeta de clases tiene algo que mostrar.
                        if usesSideBySideCards, showClasses, MiUVTodayCard.isVisible(miuv, now: now), let nextDue {
                            HStack(alignment: .top, spacing: 16) {
                                NextDueCard(activity: nextDue, now: now, fillsHeight: true)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                                MiUVTodayCard(now: now, fillsHeight: true)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        } else {
                            if let nextDue { NextDueCard(activity: nextDue, now: now) }
                            if showClasses { MiUVTodayCard(now: now) }
                        }
                    }
                    agendaFilterPicker
                        .padding(.top, 10)
                    list(groups: groups, now: now)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth(sizeClass == .regular ? 960 : 720)
            }
        } }
    }

    @ViewBuilder private var agendaFilterPicker: some View {
        let picker = Picker("Mostrar", selection: $filter.animation(.snappy)) {
            ForEach(AgendaFilter.allCases) { Text($0.rawValue).tag($0) }
        }
        .accessibilityIdentifier("agenda-filter")
        if dynamicTypeSize.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    /// Lleva la lista a la sección de una cifra.
    private func show(_ group: DueGroup, proxy: ScrollViewProxy) {
        let scroll = { withAnimation(.smooth) { proxy.scrollTo(group, anchor: .top) } }
        guard filter != .pending else { return scroll() }
        filter = .pending
        // La sección aparece en la siguiente actualización.
        DispatchQueue.main.async(execute: scroll)
    }

    private func header(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting(now: now))
                .displayFont(.largeTitle)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(DueFormat.today(now))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if store.loading {
                SyncIndicator()
            } else if !store.isSample, let updated = store.lastUpdated {
                Text("Actualizado " + DueFormat.ago(updated, now: now))
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .accessibilityIdentifier("last-updated")
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 2)
        .accessibilityElement(children: .combine)
    }

    private func greeting(now: Date) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        let salute = hour < 12 ? "Buenos días" : hour < 19 ? "Buenas tardes" : "Buenas noches"
        let custom = preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = custom.isEmpty ? store.firstName : custom
        return first.isEmpty ? salute : "\(salute), \(first)"
    }

    /// Resumen en una sola tarjeta: tres cifras separadas, sin cajas vacías.
    /// Con texto de accesibilidad usa las tarjetas grandes, que se apilan.
    @ViewBuilder private func summary(groups: [(group: DueGroup, items: [Activity])], show: @escaping (DueGroup) -> Void) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            stats(groups: groups, show: show)
        } else {
            let count = groups.reduce(0) { $0 + $1.items.count }
            let overdue = groups.first { $0.group == .overdue }?.items.count ?? 0
            let week = groups.filter { [.today, .tomorrow, .week].contains($0.group) }.reduce(0) { $0 + $1.items.count }
            let first = groups.first?.group
            let firstThisWeek = groups.first { [.today, .tomorrow, .week].contains($0.group) }?.group
            Card(padding: 0) {
                HStack(spacing: 0) {
                    SummaryCell(value: count, title: "Pendientes",
                                action: first.map { group in { show(group) } })
                    Divider().padding(.vertical, 14)
                    SummaryCell(value: week, title: "Próximos 7 días",
                                action: firstThisWeek.map { group in { show(group) } })
                    Divider().padding(.vertical, 14)
                    SummaryCell(value: overdue, title: "Vencidas", urgent: overdue > 0,
                                action: overdue > 0 ? { show(.overdue) } : nil)
                }
            }
        }
    }

    private func stats(groups: [(group: DueGroup, items: [Activity])], show: @escaping (DueGroup) -> Void) -> some View {
        let count = groups.reduce(0) { $0 + $1.items.count }
        let overdue = groups.first { $0.group == .overdue }?.items.count ?? 0
        let week = groups.filter { [.today, .tomorrow, .week].contains($0.group) }.reduce(0) { $0 + $1.items.count }
        let first = groups.first?.group
        let firstThisWeek = groups.first { [.today, .tomorrow, .week].contains($0.group) }?.group
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            StatTile(value: "\(count)", title: "Pendientes", symbol: "tray.full.fill", color: .accentColor,
                     action: first.map { group in { show(group) } })
            StatTile(value: "\(week)", title: "Próximos 7 días", symbol: "calendar", color: .blue,
                     action: firstThisWeek.map { group in { show(group) } })
            StatTile(value: "\(overdue)", title: "Vencidas", symbol: "exclamationmark.circle.fill", color: overdue > 0 ? .red : .secondary,
                     action: overdue > 0 ? { show(.overdue) } : nil)
        }
    }

    @ViewBuilder private func list(groups: [(group: DueGroup, items: [Activity])], now: Date) -> some View {
        if groups.isEmpty {
            empty
        } else {
            ForEach(groups, id: \.group) { section in
                SectionHeader(title: section.group.rawValue, count: section.items.count)
                    .id(section.group)
                RowGroup {
                    ForEach(section.items) { activity in
                        ActivityRow(activity: activity, now: now)
                            .transition(.opacity)
                    }
                }
            }
        }
    }

    @ViewBuilder private var empty: some View {
        if filter == .pending, (!store.failedCourseIDs.isEmpty || store.syncError != nil) {
            EmptyStateCard(
                title: "No se pudieron consultar algunos cursos",
                symbol: "wifi.exclamationmark",
                description: "No pudimos comprobar si tienes entregas pendientes.",
                color: .orange,
                actionTitle: "Reintentar",
                actionSymbol: "arrow.clockwise"
            ) {
                Task { await refreshCampus(store, session) }
            }
            .padding(.top, 8)
        } else {
            let (title, symbol, text, color): (String, String, String, Color) = switch filter {
            case .pending: ("Todo al día", "checkmark.seal.fill", "No tienes entregas pendientes en tus cursos actuales.", .green)
            case .ready: ("Nada marcado", "circle.dashed", "Toca el círculo de una actividad cuando ya la tengas lista para enviar.", .accentColor)
            case .archived: ("Sin archivadas", "archivebox", "Archiva lo que no quieras ver en la agenda.", .secondary)
            }
            EmptyStateCard(title: title, symbol: symbol, description: text, color: color)
                .padding(.top, 8)
        }
    }
}

/// La próxima entrega, con el color de su curso.
struct NextDueCard: View {
    @Environment(CampusStore.self) private var store
    let activity: Activity
    let now: Date
    var fillsHeight = false

    var body: some View {
        let course = store.coursesByID[activity.courseID]
        NavigationLink(value: Route.activity(activity.id)) {
            HeroCard(
                course: course,
                watermarkAlignment: .bottomTrailing,
                watermarkOffset: CGSize(width: 24, height: 30),
                padding: 18,
                fillsHeight: fillsHeight
            ) { _ in
                VStack(alignment: .leading, spacing: 4) {
                    Text("Siguiente entrega")
                        .font(.footnote.weight(.semibold))
                        .opacity(0.8)
                    Text(activity.title)
                        .displayFont(.title2)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                    if let course {
                        Text(course.displayTitle)
                            .font(.subheadline)
                            .opacity(0.8)
                            .lineLimit(1)
                    }

                    // Solo se estira cuando debe igualar la altura de la tarjeta de al lado.
                    Spacer(minLength: 14)
                        .frame(maxHeight: fillsHeight ? .infinity : 14)

                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(DueFormat.remaining(until: activity.deadline, now: now))
                                .font(.headline.monospacedDigit())
                            Spacer(minLength: 8)
                            Text(DueFormat.chip(activity, now: now))
                                .font(.subheadline)
                                .opacity(0.8)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(DueFormat.remaining(until: activity.deadline, now: now))
                                .font(.headline.monospacedDigit())
                            Text(DueFormat.chip(activity, now: now))
                                .font(.subheadline)
                                .opacity(0.8)
                        }
                    }
                }
            }
        }
        .buttonStyle(CardPressStyle())
        .hoverEffect(.lift)
        .draggable(ActivityShare.summary(activity, course: course))
        .contextMenu { ActivityActions(activity: activity) }
        .accessibilityIdentifier("next-due")
    }
}

/// Una cifra del resumen de Hoy. Si tiene acción, lleva la lista a esa sección.
private struct SummaryCell: View {
    @State private var tapped = 0
    let value: Int
    let title: String
    var urgent = false
    var action: (() -> Void)?

    var body: some View {
        let label = HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(value)")
                    .displayFont(.title2).monospacedDigit()
                    .foregroundStyle(urgent ? AnyShapeStyle(.red) : value == 0 ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                    .contentTransition(.numericText())
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())

        Group {
            if let action {
                Button {
                    tapped += 1
                    action()
                } label: { label }
                .buttonStyle(CardPressStyle())
                .hoverEffect(.highlight)
                .sensoryFeedback(.impact(weight: .light), trigger: tapped)
                .accessibilityHint("Muestra estas actividades en la lista")
            } else {
                label
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(value) \(title)")
    }
}
