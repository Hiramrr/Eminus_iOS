import SwiftUI

extension View {
    func searchToolbar() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink(value: Route.search) {
                    Label("Buscar", systemImage: "magnifyingglass")
                }
                .hoverEffect(.highlight)
                .accessibilityIdentifier("open-search")
            }
        }
    }
}

struct SearchView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var query = ""
    @State private var searchPresented = true
    @State private var scope: SearchScope = .all
    @State private var customizingCourse: Course?
    @State private var width: CGFloat = 0

    private enum SearchScope: String, CaseIterable, Identifiable {
        case all = "Todo"
        case courses = "Cursos"
        case activities = "Actividades"
        var id: Self { self }
    }

    private var usesGrid: Bool {
        sizeClass == .regular && width >= 720 && !dynamicTypeSize.isAccessibilitySize
    }

    private var columns: [GridItem] {
        usesGrid ? [GridItem(.adaptive(minimum: 320), spacing: 12)] : [GridItem(.flexible())]
    }

    var body: some View {
        let now = Date.now
        let results = store.search(query)
        let courses = scope == .activities ? [] : results.courses
        let activities = scope == .courses ? [] : results.activities
        let trimmed = query.trimmingCharacters(in: .whitespaces)

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if trimmed.isEmpty {
                    suggestions(now: now)
                } else {
                    scopePicker(courses: results.courses.count, activities: results.activities.count)

                    if results.courses.isEmpty && results.activities.isEmpty {
                        EmptyStateCard(
                            title: "Sin resultados",
                            symbol: "magnifyingglass",
                            description: "No encontramos cursos ni actividades que coincidan con «\(trimmed)».",
                            color: .secondary
                        )
                        .padding(.top, 16)
                    } else if scope == .courses && courses.isEmpty {
                        EmptyStateCard(
                            title: "Sin cursos para esta búsqueda",
                            symbol: "books.vertical",
                            description: "Encontramos \(results.activities.count) \(results.activities.count == 1 ? "actividad" : "actividades") que coinciden.",
                            color: .accentColor,
                            actionTitle: "Ver actividades (\(results.activities.count))",
                            actionSymbol: "checklist"
                        ) {
                            withAnimation(.snappy) { scope = .activities }
                        }
                        .padding(.top, 12)
                    } else if scope == .activities && activities.isEmpty {
                        EmptyStateCard(
                            title: "Sin actividades para esta búsqueda",
                            symbol: "checklist",
                            description: "Encontramos \(results.courses.count) \(results.courses.count == 1 ? "curso" : "cursos") que coinciden.",
                            color: .accentColor,
                            actionTitle: "Ver cursos (\(results.courses.count))",
                            actionSymbol: "books.vertical"
                        ) {
                            withAnimation(.snappy) { scope = .courses }
                        }
                        .padding(.top, 12)
                    } else {
                        if !courses.isEmpty {
                            SectionHeader(title: "Cursos", count: courses.count)
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                                ForEach(courses) { CourseCard(course: $0) { customizingCourse = $0 } }
                            }
                        }
                        if !activities.isEmpty {
                            SectionHeader(title: "Actividades", count: activities.count)
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                                ForEach(activities) { ActivityRow(activity: $0, now: now) }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth(usesGrid ? 1040 : 720)
        }
        .measureWidth($width)
        .background { AmbientBackground() }
        .navigationTitle("Buscar")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, isPresented: $searchPresented, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Cursos, actividades o docentes")
        .refreshable { await refreshCampus(store, session) }
        .sensoryFeedback(.selection, trigger: scope)
        .sheet(item: $customizingCourse) { CourseAppearanceEditor(course: $0) }
    }

    @ViewBuilder private func scopePicker(courses: Int, activities: Int) -> some View {
        let picker = Picker("Filtrar resultados", selection: $scope.animation(.snappy)) {
            Text("Todo (\(courses + activities))").tag(SearchScope.all)
            Text("Cursos (\(courses))").tag(SearchScope.courses)
            Text("Actividades (\(activities))").tag(SearchScope.activities)
        }
        if dynamicTypeSize.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    @ViewBuilder private func suggestions(now: Date) -> some View {
        let upcoming = Array(store.agenda(.pending, now: now).filter { !$0.hasDeadline || $0.deadline >= now }.prefix(3))
        if store.currentCourses.isEmpty && upcoming.isEmpty {
            EmptyStateCard(
                title: "Busca en Eminus",
                symbol: "magnifyingglass",
                description: "Escribe el nombre de un curso, una actividad o un docente."
            )
            .padding(.top, 16)
        } else {
            if !store.currentCourses.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Tus cursos", count: store.currentCourses.count)
                    FlowChips(items: store.currentCourses) { course in
                        NavigationLink(value: Route.course(course.id)) {
                            HStack(spacing: 6) {
                                Image(systemName: course.symbol)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(course.tint)
                                Text(course.displayTitle).lineLimit(1)
                            }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                            .overlay {
                                Capsule().strokeBorder(course.tint.opacity(0.24), lineWidth: 1)
                            }
                            .contentShape(Capsule())
                        }
                        .buttonStyle(CardPressStyle())
                        .hoverEffect(.highlight)
                    }
                }
            }
            if !upcoming.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Próximas entregas", count: upcoming.count)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                        ForEach(upcoming) { ActivityRow(activity: $0, now: now) }
                    }
                }
            }
        }
    }
}

/// Fila de chips que salta de línea.
private struct FlowChips<Item: Identifiable, Chip: View>: View {
    let items: [Item]
    @ViewBuilder let chip: (Item) -> Chip

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items) { chip($0) }
        }
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: rows.last.map { $0.y + $0.height } ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.init(width: bounds.width, height: nil))
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: .init(width: min(size.width, bounds.width), height: size.height))
                x += min(size.width, bounds.width) + spacing
            }
        }
    }

    private struct Row { var indices: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.init(width: width, height: nil))
            let itemWidth = min(size.width, width)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + itemWidth > width {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height + spacing))
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + itemWidth
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}
