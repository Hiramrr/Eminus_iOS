import SwiftUI

struct CoursePageScroll<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    var tint: Color = .accentColor
    var wide = false
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(16)
            .readableWidth(wide && sizeClass == .regular ? 960 : 720)
        }
        .background { AmbientBackground(color: tint) }
    }
}

@MainActor
@Observable
final class CoursePageRequest<Value> {
    private(set) var value: Value?
    private(set) var failure: String?
    private var requestID: UUID?

    func load(_ fetch: () async throws -> Value) async {
        let id = UUID()
        requestID = id
        failure = nil
        defer { if requestID == id { requestID = nil } }
        do {
            let result = try await fetch()
            try Task.checkCancellation()
            if requestID == id { value = result }
        } catch is CancellationError {
        } catch {
            if requestID == id && !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}

struct CourseResourceList<Content: View>: View {
    let emptyTitle: String
    let symbol: String
    var tint: Color = .accentColor
    var showWhenEmpty = false
    let fetch: () async throws -> [CampusResource]
    @ViewBuilder let content: ([CampusResource]) -> Content
    @State private var request = CoursePageRequest<[CampusResource]>()

    var body: some View {
        CoursePageScroll(tint: tint, wide: true) {
            if let failure = request.failure {
                EmptyStateCard(
                    title: "No se pudo cargar",
                    symbol: "wifi.exclamationmark",
                    description: failure,
                    color: .orange,
                    actionTitle: "Reintentar",
                    actionSymbol: "arrow.clockwise"
                ) {
                    Task { await request.load(fetch) }
                }
            }
            if let items = request.value {
                if !items.isEmpty || showWhenEmpty {
                    content(items)
                } else if request.failure == nil {
                    EmptyStateCard(
                        title: emptyTitle,
                        symbol: symbol,
                        color: tint
                    )
                }
            } else if request.failure == nil {
                LoadingPlaceholder(title: "Cargando contenido", style: .coursePage)
            }
        }
        .task { await request.load(fetch) }
        .refreshable { await request.load(fetch) }
    }
}

struct CourseCardHeading: View {
    let title: String
    let symbol: String
    var number: Int?
    var subtitle: String?
    var tint: Color = .accentColor
    var detail = false

    init(_ title: String, symbol: String, number: Int? = nil, subtitle: String? = nil, tint: Color = .accentColor, detail: Bool = false) {
        self.title = title
        self.symbol = symbol
        self.number = number
        self.subtitle = subtitle
        self.tint = tint
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconBadge(symbol: symbol, number: number, color: tint, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                if let number {
                    Text("Unidad \(number)").font(.caption).foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                Text(EminusText.plain(title))
                    .font(detail ? .title2.bold() : .headline)
                    .accessibilityAddTraits(detail ? .isHeader : [])
                    .accessibilityLabel(number.map { "Unidad \($0), \(EminusText.plain(title))" } ?? EminusText.plain(title))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct CourseCardLink<LabelContent: View, Destination: View>: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @ViewBuilder let destination: () -> Destination
    @ViewBuilder let label: () -> LabelContent

    var body: some View {
        NavigationLink(destination: destination) {
            Card {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 8, content: label)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !textSize.isAccessibilitySize {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .foregroundStyle(.primary)
        }
        .buttonStyle(CardPressStyle())
        .hoverEffect(.highlight)
    }
}

struct CourseTextPreview: View {
    let html: String
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let preview = EminusText.plain(html)
        if !preview.isEmpty {
            Text(preview)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(textSize.isAccessibilitySize ? 3 : 2)
        }
    }
}

struct CourseAttachmentCount: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Label(count == 1 ? "1 adjunto" : "\(count) adjuntos", systemImage: "paperclip")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

struct CourseResourceText: View {
    let html: String
    let link: URL?

    var body: some View {
        if !html.isEmpty { NativeRichText(html: html) }
        if let link, !NativeRichText.links(in: html).contains(where: { $0.url == link }) {
            LinkCard(url: link)
        }
    }
}

struct CourseFileSection: View {
    let item: CampusResource
    var showTitle = true

    var body: some View {
        if !item.files.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if showTitle {
                    Text("Archivos").font(.headline).accessibilityAddTraits(.isHeader)
                }
                NativeFiles(files: item.files, archiveTitle: EminusText.plain(item.title))
            }
        }
    }
}
