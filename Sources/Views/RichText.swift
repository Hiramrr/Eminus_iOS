import SwiftUI
import UIKit

/// HTML de Eminus como vistas nativas: párrafos, títulos, listas, tablas, citas, código, imágenes
/// y enlaces que se pueden tocar. Los enlaces abren la app del sistema.
struct NativeRichText: View {
    let html: String
    /// Tarjetas de enlace al final. Desactívalas si la pantalla ya las muestra en otra sección.
    var showsLinkCards = true

    /// Enlaces del HTML, para mostrarlos en una sección propia.
    static func links(in html: String) -> [RichLink] { RichDocument.cached(html).links }

    var body: some View {
        let document = RichDocument.cached(html)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(document.blocks.enumerated()), id: \.offset) { _, block in
                RichBlockView(block: block)
            }
            if showsLinkCards, !document.links.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(document.links, id: \.url) { link in
                        LinkCard(url: link.url, title: link.title)
                    }
                }
                .padding(.top, document.blocks.isEmpty ? 0 : 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func attributed(_ spans: [RichSpan]) -> AttributedString {
        var result = AttributedString()
        for span in spans {
            var part = AttributedString(span.text)
            var intent: InlinePresentationIntent = []
            if span.bold { intent.insert(.stronglyEmphasized) }
            if span.italic { intent.insert(.emphasized) }
            if span.code { intent.insert(.code) }
            if span.strike { intent.insert(.strikethrough) }
            if !intent.isEmpty { part.inlinePresentationIntent = intent }
            if span.underline || span.link != nil { part.underlineStyle = .single }
            if let link = span.link { part.link = link }
            result += part
        }
        return result
    }
}

private struct RichBlockView: View {
    @Environment(\.appCardStyle) private var cardStyle
    let block: RichBlock

    var body: some View {
        switch block {
        case let .paragraph(spans):
            Text(NativeRichText.attributed(spans))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        case let .heading(level, spans):
            Text(NativeRichText.attributed(spans))
                .font(level <= 1 ? .title2.bold() : level == 2 ? .title3.weight(.semibold) : .headline)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
        case let .list(items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(marker(item))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 18, alignment: .trailing)
                            .accessibilityHidden(!item.ordered)
                        Text(NativeRichText.attributed(item.spans))
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .padding(.leading, CGFloat(min(item.level, 4)) * 18)
                }
            }
        case let .quote(spans):
            HStack(alignment: .top, spacing: 12) {
                Capsule().fill(.tint).frame(width: 3)
                Text(NativeRichText.attributed(spans))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .padding(.vertical, 2)
        case let .code(source):
            ScrollView(.horizontal, showsIndicators: true) {
                Text(source)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(12)
            }
            .background(
                Color(.tertiarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
            )
        case let .table(rows):
            RichTable(rows: rows)
        case let .image(url, alt):
            RichImage(url: url, alt: alt)
        case .rule:
            Divider().padding(.vertical, 4)
        }
    }

    private func marker(_ item: RichListItem) -> String {
        if item.ordered { return "\(item.number)." }
        return ["•", "◦", "▪"][item.level % 3]
    }
}

/// Tabla con encabezado. Si no cabe, se desplaza de lado con indicador visible.
private struct RichTable: View {
    @Environment(\.appCardStyle) private var cardStyle
    let rows: [[[RichSpan]]]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
        ScrollView(.horizontal, showsIndicators: true) {
            Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider() }
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            Text(NativeRichText.attributed(cell))
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(minWidth: 72, maxWidth: 240, alignment: .leading)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                        }
                    }
                    .background(index == 0 ? Color.primary.opacity(0.06) : .clear)
                }
            }
            .overlay(shape.strokeBorder(.separator))
            .clipShape(shape)
        }
    }
}

/// Imagen del HTML. Las de Eminus y las incrustadas en base64 se cargan sin navegador.
private struct RichImage: View {
    @Environment(\.appCardStyle) private var cardStyle
    let url: URL
    let alt: String
    @State private var image: UIImage?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: min(image.size.width, 900), maxHeight: 480)
                    .clipShape(shape)
                    .accessibilityElement()
                    .accessibilityLabel(alt.isEmpty ? "Imagen" : alt)
                    .accessibilityAddTraits(.isImage)
            } else if failed {
                HStack(spacing: 12) {
                    IconBadge(symbol: "photo", color: .secondary, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No se pudo cargar la imagen")
                            .font(.subheadline.weight(.medium))
                        if !alt.isEmpty {
                            Text(alt).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                    Spacer(minLength: 8)
                    Button("Reintentar") {
                        failed = false
                        attempt += 1
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemGroupedBackground), in: shape)
            } else {
                shape
                    .fill(Color.primary.opacity(0.05))
                    .frame(height: 160)
                    .overlay { ProgressView() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: "\(url.absoluteString)-\(attempt)", priority: .utility) { await load() }
    }

    private func load() async {
        let data: Data?
        if url.scheme == "data" {
            let text = url.absoluteString
            data = text.range(of: ";base64,").flatMap { Data(base64Encoded: String(text[$0.upperBound...]), options: .ignoreUnknownCharacters) }
        } else if url.host == "eminus.uv.mx" {
            data = try? await EminusAPI().image(at: url)
        } else {
            var request = URLRequest(url: url, timeoutInterval: 20)
            request.applyTaskQoS(.utility)
            let response = try? await URLSession.shared.data(for: request)
            data = response.flatMap { ($0.1 as? HTTPURLResponse)?.statusCode == 200 && $0.0.count < 8_000_000 ? $0.0 : nil }
        }
        guard !Task.isCancelled else { return }
        // Se reduce antes de mostrar: una foto de 12 MP no debe ocupar 48 MB en memoria.
        if let data, let decoded = UIImage(data: data) {
            image = await decoded.byPreparingThumbnail(ofSize: Self.fit(decoded.size, max: 1600)) ?? decoded
        } else {
            failed = true
        }
    }

    private static func fit(_ size: CGSize, max side: CGFloat) -> CGSize {
        let scale = min(1, side / Swift.max(size.width, size.height, 1))
        return CGSize(width: size.width * scale, height: size.height * scale)
    }
}

/// Tarjeta de un enlace externo: icono del servicio, título y dominio. Abre en la app del sistema.
struct LinkCard: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.appCardStyle) private var cardStyle
    let url: URL
    var title: String? = nil

    var body: some View {
        let kind = LinkKind(url)
        let name = title ?? LinkKind.title(for: url)
        let host = LinkKind.displayHost(url)
        let detail = [kind.service, host].compactMap { $0 }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let shape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)

        Link(destination: url) {
            HStack(spacing: 12) {
                IconBadge(symbol: kind.symbol, color: kind.color, size: 40, prominent: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                    Text(detail.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 8)
                Text(kind.action)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.tint.opacity(0.12), in: Capsule())
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Color(.tertiarySystemGroupedBackground), in: shape)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
            }
            .contentShape(shape)
        }
        .buttonStyle(CardPressStyle())
        .hoverEffect(.highlight)
        .contextMenu {
            Button("Copiar enlace", systemImage: "doc.on.doc") {
                UIPasteboard.general.url = url
                store.showNotice("Enlace copiado.", kind: .success)
            }
            ShareLink(item: url) { Label("Compartir", systemImage: "square.and.arrow.up") }
        } preview: {
            VStack(alignment: .leading, spacing: 6) {
                Label(name, systemImage: kind.symbol).font(.headline)
                Text(url.absoluteString).font(.caption).foregroundStyle(.secondary).lineLimit(4)
            }
            .padding()
            .frame(width: 320, alignment: .leading)
        }
        .accessibilityLabel(name)
        .accessibilityValue(detail.joined(separator: ", "))
        .accessibilityHint("\(kind.action) en otra app")
    }
}

extension LinkKind {
    var color: Color {
        switch self {
        case .youtube, .pdf: return .red
        case .googleDocs, .zoom, .microsoft365, .mail: return .blue
        case .googleSheets: return .green
        case .googleSlides: return .orange
        case .googleDrive: return Color(red: 0.93, green: 0.58, blue: 0.0)
        case .form: return .purple
        case .teams: return .indigo
        case .meet: return .teal
        case .uv: return Color(red: 0.0, green: 0.32, blue: 0.62)
        case .video: return .pink
        case .wikipedia, .github, .web: return .gray
        }
    }
}
