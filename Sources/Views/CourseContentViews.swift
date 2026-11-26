import SwiftUI

struct CourseUnits: View {
    @Environment(CampusStore.self) private var store
    let courseID: String
    let units: [CampusResource]

    private var tint: Color { store.coursesByID[courseID]?.tint ?? .accentColor }

    var body: some View {
        CourseCardLink {
            CourseUnitView(courseID: courseID, unitID: "0", title: "Inicio del curso")
        } label: {
            CourseCardHeading("Inicio del curso", symbol: "house", tint: tint)
        }
        .accessibilityLabel("Inicio del curso")

        let otherUnits = units.filter { $0.id != "0" }
        if !otherUnits.isEmpty {
            SectionHeader(title: "Unidades", count: otherUnits.count)
            ForEach(Array(otherUnits.enumerated()), id: \.element.id) { index, unit in
                CourseCardLink {
                    CourseUnitView(courseID: courseID, unitID: unit.id, title: unit.title)
                } label: {
                    let count = CoursePageSamples.unitCount(unit)
                    CourseCardHeading(
                        unit.title,
                        symbol: "folder",
                        number: index + 1,
                        subtitle: count.map { $0 == 1 ? "1 recurso" : "\($0) recursos" },
                        tint: tint
                    )
                    CourseTextPreview(html: unit.text)
                }
            }
        }
    }
}

private struct CourseUnitView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    let courseID: String
    let unitID: String
    let title: String

    private var course: Course? { store.coursesByID[courseID] }
    private var tint: Color { course?.tint ?? .accentColor }

    var body: some View {
        CourseResourceList(emptyTitle: "Sin contenido", symbol: "doc.text", tint: tint, fetch: load) { items in
            SectionHeader(title: "Recursos", count: items.count)
            ForEach(items) { item in
                CourseCardLink {
                    CourseElementView(courseID: courseID, resource: item)
                } label: {
                    let kind = CourseElementKind(item)
                    CourseCardHeading(item.title, symbol: kind.symbol, subtitle: kind.label, tint: tint)
                    CourseTextPreview(html: item.text)
                    CourseAttachmentCount(count: item.files.count)
                }
            }
        }
        .navigationTitle(EminusText.plain(title))
        .navigationSubtitle(course?.displayTitle ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .tint(tint)
    }

    private func load() async throws -> [CampusResource] {
        if store.isSample { return CoursePageSamples.elements(unitID) }
        guard let token = session.token else { throw EminusError.signedOut }
        return try await EminusAPI().elements(course: courseID, unit: unitID, token: token)
    }
}

private struct CourseElementView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @State private var request = CoursePageRequest<CampusResource>()
    let courseID: String
    let resource: CampusResource

    private var course: Course? { store.coursesByID[courseID] }
    private var tint: Color { course?.tint ?? .accentColor }

    var body: some View {
        let item = request.value ?? resource
        let kind = CourseElementKind(item)
        CoursePageScroll(tint: tint) {
            Card {
                VStack(alignment: .leading, spacing: 16) {
                    CourseCardHeading(item.title, symbol: kind.symbol, subtitle: kind.label, tint: tint, detail: true)
                    CourseResourceText(html: item.text, link: item.link)
                }
            }
            if let failure = request.failure {
                EmptyStateCard(
                    title: "No se pudo cargar el recurso",
                    symbol: "wifi.exclamationmark",
                    description: failure,
                    color: .orange,
                    actionTitle: "Reintentar",
                    actionSymbol: "arrow.clockwise"
                ) {
                    Task { await request.load(load) }
                }
            } else if request.value == nil && !store.isSample {
                LoadingPlaceholder(title: "Cargando recurso", style: .coursePage)
            }
            if !item.files.isEmpty {
                Card { CourseFileSection(item: item) }
            }
        }
        .navigationTitle("Contenido")
        .navigationSubtitle(course?.displayTitle ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .tint(tint)
        .task { await request.load(load) }
        .refreshable { await request.load(load) }
    }

    private func load() async throws -> CampusResource {
        if store.isSample { return resource }
        guard let token = session.token else { throw EminusError.signedOut }
        var item = try await EminusAPI().element(course: courseID, id: resource.id, token: token)
        if item.title == "Recurso" { item.title = resource.title }
        return item
    }
}

private enum CourseElementKind {
    case text, file, link, video

    init(_ item: CampusResource) {
        let url = item.link ?? EminusText.links(in: item.text).first
        let kind = url.map(LinkKind.init)
        let videoExtensions = ["mp4", "mov", "m4v", "webm"]
        let fileIsVideo = item.files.contains {
            videoExtensions.contains($0.url.pathExtension.lowercased())
                || videoExtensions.contains(($0.name as NSString).pathExtension.lowercased())
        }
        if kind == .youtube || kind == .video || url?.host == "video.uv.mx" || fileIsVideo {
            self = .video
        } else if !item.files.isEmpty {
            self = .file
        } else if url != nil {
            self = .link
        } else {
            self = .text
        }
    }

    var symbol: String {
        switch self {
        case .text: "doc.text"
        case .file: "paperclip"
        case .link: "link"
        case .video: "play.rectangle"
        }
    }

    var label: String {
        switch self {
        case .text: "Texto"
        case .file: "Archivo"
        case .link: "Enlace"
        case .video: "Video"
        }
    }
}
