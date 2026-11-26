import SwiftUI

struct CourseMembers: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var textSize
    let items: [CampusResource]
    let search: String

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = items.filter { item in
            query.isEmpty || [item.title, item.subtitle, role(item), item.email].contains {
                $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
        let roles = Dictionary(grouping: matches, by: role)
        let order = roles.keys.sorted { lhs, rhs in
            if lhs == "Docentes" { return rhs != lhs }
            if rhs == "Docentes" { return false }
            return lhs.localizedStandardCompare(rhs) == .orderedAscending
        }
        if matches.isEmpty {
            EmptyStateCard(
                title: "Sin coincidencias",
                symbol: "magnifyingglass",
                description: query.isEmpty ? "No hay integrantes en este curso." : "No encontramos integrantes que coincidan con «\(query)».",
                color: .secondary
            )
        }
        ForEach(order, id: \.self) { role in
            let members = roles[role, default: []].sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
            SectionHeader(title: role, count: members.count)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                ForEach(members) { item in
                    CourseMemberCard(item: item)
                }
            }
        }
    }

    private var columns: [GridItem] {
        if sizeClass == .regular && !textSize.isAccessibilitySize {
            return [GridItem(.adaptive(minimum: 320, maximum: 480), spacing: 12, alignment: .topLeading)]
        }
        return [GridItem(.flexible(), alignment: .topLeading)]
    }

    private func role(_ item: CampusResource) -> String {
        let role = item.subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        switch role.lowercased() {
        case "facilitador", "facilitadora", "docente", "profesor", "profesora": return "Docentes"
        case "alumno", "alumna", "estudiante": return "Estudiantes"
        case "": return "Sin rol"
        default: return role
        }
    }
}

private struct CourseMemberCard: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.appCardStyle) private var cardStyle
    let item: CampusResource
    @State private var photo: Data?

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    Avatar(name: item.title, photo: photo, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title).font(.headline)
                        if !item.subtitle.isEmpty {
                            Text(item.subtitle).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if let date = item.lastAccess {
                            Label("Último acceso: \(DueFormat.recent(date))", systemImage: "clock")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("member-access-\(item.id)")
                        }
                    }
                }
                if let url = item.mailURL {
                    let shape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
                    Link(destination: url) {
                        HStack(spacing: 8) {
                            Label(item.email, systemImage: "envelope")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 8)
                            Text("Escribir")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.tint.opacity(0.12), in: Capsule())
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(minHeight: 44)
                        .background(Color(.tertiarySystemGroupedBackground), in: shape)
                        .contentShape(shape)
                    }
                    .buttonStyle(CardPressStyle())
                    .hoverEffect(.highlight)
                    .contextMenu {
                        Button("Copiar correo", systemImage: "doc.on.doc") {
                            UIPasteboard.general.string = item.email
                            store.showNotice("Correo copiado.", kind: .success)
                        }
                    }
                    .accessibilityLabel("Enviar correo a \(item.title)")
                    .accessibilityValue(item.email)
                    .accessibilityIdentifier("member-mail-\(item.id)")
                } else if !item.email.isEmpty {
                    Label(item.email, systemImage: "envelope")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .task(id: item.photoURL, priority: .utility) {
            photo = nil
            guard let url = item.photoURL, url.lastPathComponent != "usuario_generico.svg" else { return }
            let result = try? await EminusAPI().image(at: url)
            if !Task.isCancelled { photo = result }
        }
    }
}

struct CourseExams: View {
    let items: [CampusResource]

    var body: some View {
        ForEach(items) { item in
            let exam = CourseExamInfo(item)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    CourseCardHeading(item.title, symbol: "doc.questionmark", detail: true)
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        let status = exam.status(at: context.date)
                        StatusChip(title: status.title, symbol: status.symbol, color: status.color)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        if let start = exam.startLabel {
                            Label("Inicio: \(start)", systemImage: "calendar")
                        }
                        if let end = exam.endLabel {
                            Label("Cierre: \(end)", systemImage: "calendar.badge.clock")
                        }
                        if !exam.duration.isEmpty {
                            Label("Duración: \(exam.duration)", systemImage: "timer")
                        }
                        if !item.subtitle.isEmpty {
                            Label(item.subtitle, systemImage: "checkmark.seal")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                    if !EminusText.plain(exam.description).isEmpty || item.link != nil {
                        Divider()
                        CourseResourceText(html: exam.description, link: item.link)
                    }
                    CourseFileSection(item: item)
                }
            }
        }
        if !items.isEmpty {
            Text("Por ahora los exámenes se responden en eminus.uv.mx.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
        }
    }
}

private struct CourseExamInfo {
    let description: String
    let start: String
    let end: String
    let duration: String
    let startDate: Date?
    let endDate: Date?

    init(_ item: CampusResource) {
        // NativeAPI añade estos tres datos al final del HTML.
        let parts = item.text.components(separatedBy: "\n")
        let fields = Array(parts.suffix(3))
        if fields.count == 3, fields[0].hasPrefix("Inicio: "), fields[1].hasPrefix("Fin: "),
           fields[2].hasPrefix("Duración: ") {
            description = parts.dropLast(3).joined(separator: "\n")
            start = String(fields[0].dropFirst("Inicio: ".count))
            end = String(fields[1].dropFirst("Fin: ".count))
            let value = String(fields[2].dropFirst("Duración: ".count))
            duration = Int(value).map { "\($0) min" } ?? value
        } else {
            description = item.text
            start = ""
            end = ""
            duration = ""
        }
        startDate = courseDate(start)
        endDate = courseDate(end)
    }

    var startLabel: String? { dateLabel(startDate, raw: start) }
    var endLabel: String? { dateLabel(endDate, raw: end) }

    private func dateLabel(_ date: Date?, raw: String) -> String? {
        if let date { return date.formatted(date: .abbreviated, time: .shortened) }
        return raw.isEmpty || raw.hasPrefix("0001-") ? nil : raw
    }

    func status(at now: Date) -> (title: String, symbol: String, color: Color) {
        if let end = endDate, end <= now { return ("Cerrado", "lock.fill", .gray) }
        if let start = startDate {
            if now < start { return ("Próximo", "clock.fill", .blue) }
            if endDate != nil { return ("Abierto", "lock.open.fill", .green) }
        }
        return ("Vigencia sin confirmar", "calendar.badge.exclamationmark", .orange)
    }
}

func courseDate(_ raw: String) -> Date? {
    guard !raw.isEmpty, !raw.hasPrefix("0001-") else { return nil }
    return (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(raw))
        ?? (try? Date.ISO8601FormatStyle().parse(raw))
        ?? EminusAPI.memberAccessDate(raw)
}

struct CourseTracking: View {
    let items: [CampusResource]

    var body: some View {
        let categories: [(key: String, title: String, symbol: String)] = [
            ("actividades", "Actividades", "checklist"),
            ("foros", "Foros", "bubble.left.and.bubble.right"),
            ("examenes", "Exámenes", "doc.questionmark")
        ]
        if let summary = items.first(where: { $0.id == "summary" }) {
            let parts = summary.subtitle.components(separatedBy: " · ")
            Card {
                VStack(alignment: .leading, spacing: 16) {
                    CourseCardHeading("Mi avance", symbol: "chart.bar", detail: true)
                    if parts.count == 2, parts[0].hasPrefix("Recursos: "), parts[1].hasPrefix("Puntos: ") {
                        CourseProgress(title: "Recursos consultados", value: String(parts[0].dropFirst("Recursos: ".count)))
                        CourseProgress(title: "Puntos registrados", value: String(parts[1].dropFirst("Puntos: ".count)))
                    } else if !summary.subtitle.isEmpty {
                        Text(summary.subtitle).foregroundStyle(.secondary)
                    }
                }
            }
        }
        ForEach(categories, id: \.key) { category in
            group(category.title, symbol: category.symbol, items: items.filter { $0.id.hasPrefix(category.key) })
        }
        let other = items.filter { item in
            item.id != "summary" && !categories.contains { item.id.hasPrefix($0.key) }
        }
        group("Otros recursos", symbol: "folder", items: other)
    }

    @ViewBuilder
    private func group(_ title: String, symbol: String, items: [CampusResource]) -> some View {
        if !items.isEmpty {
            SectionHeader(title: title, count: items.count)
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        if index > 0 { Divider() }
                        let done = isCompleted(item.subtitle)
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: done ? "checkmark.circle.fill" : "circle.dashed")
                                .font(.title3)
                                .foregroundStyle(done ? Color.green : Color.secondary)
                                .frame(width: 24, height: 24)
                                .accessibilityLabel(done ? "Realizado" : "Sin realizar")
                            VStack(alignment: .leading, spacing: 4) {
                                Text(EminusText.plain(item.title))
                                    .font(.headline)
                                if !item.subtitle.isEmpty {
                                    Text(item.subtitle)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                CourseResourceText(html: item.text, link: item.link)
                                CourseFileSection(item: item)
                            }
                        }
                    }
                }
            }
        }
    }

    private func isCompleted(_ subtitle: String) -> Bool {
        let lower = subtitle.lowercased()
        return (lower.contains("realizado") || lower.contains("realizada")) && !lower.contains("sin realizar")
    }
}

private struct CourseProgress: View {
    let title: String
    let value: String

    var body: some View {
        if let progress {
            ProgressView(value: progress) {
                Text(title).font(.subheadline.weight(.semibold))
            } currentValueLabel: {
                Text(value).font(.subheadline.monospacedDigit())
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(value.isEmpty ? "Sin datos" : value).font(.subheadline).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var progress: Double? {
        let sides = value.split(separator: "/")
        if sides.count == 2, let done = EminusAPI.number(String(sides[0])),
           let total = EminusAPI.number(String(sides[1])), total > 0, done >= 0 {
            return min(done / total, 1)
        }
        if value.hasSuffix("%"), let percent = EminusAPI.number(String(value.dropLast())), percent >= 0 {
            return min(percent / 100, 1)
        }
        return nil
    }
}

struct CourseMeetings: View {
    @Environment(CampusStore.self) private var store
    let items: [CampusResource]

    var body: some View {
        ForEach(Array(items.enumerated()), id: \.offset) { _, meeting in
            let links = NativeRichText.links(in: meeting.text)
            let url = meeting.link ?? links.first { LinkKind($0.url).action == "Unirse" }?.url
            let extraLinks = links.filter { $0.url != url }
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Text(EminusText.plain(meeting.title))
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    if !meeting.subtitle.isEmpty {
                        Label(courseDate(meeting.subtitle)?.formatted(date: .abbreviated, time: .shortened) ?? meeting.subtitle,
                              systemImage: "calendar")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let url {
                        LinkCard(url: url, title: joinTitle(for: url))
                            .accessibilityLabel("Unirse a \(EminusText.plain(meeting.title))")
                            .disabled(store.isSample)
                    } else {
                        Text("Enlace de reunión no disponible")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if !meeting.text.isEmpty {
                        NativeRichText(html: meeting.text, showsLinkCards: false)
                    }
                    if !extraLinks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(extraLinks, id: \.url) { link in
                                LinkCard(url: link.url, title: link.title)
                            }
                        }
                    }
                    CourseFileSection(item: meeting)
                }
            }
            .id(meeting.id)
        }
    }

    private func joinTitle(for url: URL) -> String {
        switch LinkKind(url) {
        case .teams: return "Unirse en Teams"
        case .zoom: return "Unirse en Zoom"
        case .meet: return "Unirse en Meet"
        default: return "Unirse a la reunión"
        }
    }
}
