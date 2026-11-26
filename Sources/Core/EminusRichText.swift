import Foundation

/// Texto con formato de un fragmento de HTML de Eminus. Se interpreta sin WebKit ni scripts:
/// solo se conservan párrafos, títulos, listas, tablas, citas, código, imágenes y enlaces.
struct RichSpan: Hashable {
    var text: String
    var bold = false
    var italic = false
    var underline = false
    var strike = false
    var code = false
    var link: URL? = nil

    func sameStyle(_ other: RichSpan) -> Bool {
        bold == other.bold && italic == other.italic && underline == other.underline
            && strike == other.strike && code == other.code && link == other.link
    }
}

struct RichListItem: Hashable {
    var level: Int
    var ordered: Bool
    var number: Int
    var spans: [RichSpan]
}

enum RichBlock: Hashable {
    case paragraph([RichSpan])
    case heading(level: Int, [RichSpan])
    case list([RichListItem])
    case quote([RichSpan])
    case code(String)
    case table([[[RichSpan]]])
    case image(URL, alt: String)
    case rule
}

extension RichBlock {
    /// Todo el texto con formato del bloque, para buscar enlaces o leerlo en voz alta.
    var spans: [RichSpan] {
        switch self {
        case let .paragraph(spans), let .heading(_, spans), let .quote(spans): return spans
        case let .list(items): return items.flatMap(\.spans)
        case let .table(rows): return rows.flatMap { $0.flatMap { $0 } }
        case .code, .image, .rule: return []
        }
    }
}

struct RichLink: Hashable {
    var url: URL
    var title: String?
}

struct RichDocument: Hashable {
    var blocks: [RichBlock] = []
    /// Enlaces externos en orden de aparición, sin repetir.
    var links: [RichLink] = []

    var isEmpty: Bool { blocks.isEmpty && links.isEmpty }

    private static let cache = NSCache<NSString, Box>()
    private final class Box { let value: RichDocument; init(_ value: RichDocument) { self.value = value } }

    /// Igual que `parse`, pero recuerda los últimos documentos: las vistas lo piden en cada redibujo.
    static func cached(_ html: String) -> RichDocument {
        let key = html as NSString
        if let hit = cache.object(forKey: key) { return hit.value }
        let document = parse(html)
        cache.setObject(Box(document), forKey: key, cost: html.utf16.count)
        return document
    }

    static func parse(_ html: String) -> RichDocument {
        var parser = RichParser()
        parser.run(html)
        var document = parser.document
        // Las direcciones escritas como texto también van a la lista de enlaces.
        var seen = Set(document.links.map(\.url.absoluteString))
        for block in document.blocks {
            for span in block.spans where span.link?.scheme?.lowercased().hasPrefix("http") == true {
                if let url = span.link, seen.insert(url.absoluteString).inserted { document.links.append(RichLink(url: url, title: nil)) }
            }
        }
        return document
    }
}

/// Destinos que se pueden abrir con apps del sistema.
enum RichURL {
    static func external(_ raw: String) -> URL? {
        let text = EminusText.decodeEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text) ?? text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed).flatMap(URL.init(string:)),
              let scheme = url.scheme?.lowercased() else { return nil }
        switch scheme {
        case "https", "http": return url.host?.isEmpty == false ? url : nil
        case "mailto": return url
        default: return nil
        }
    }

    /// Un vídeo incrustado se abre como enlace normal: `youtube.com/embed/ID` pasa a `watch?v=ID`.
    static func unembed(_ url: URL) -> URL {
        guard let host = url.host?.lowercased(), host.hasSuffix("youtube.com") || host.hasSuffix("youtube-nocookie.com"),
              url.path.hasPrefix("/embed/") else { return url }
        let id = url.path.dropFirst("/embed/".count)
        return URL(string: "https://www.youtube.com/watch?v=\(id)") ?? url
    }
}

private struct RichParser {
    var document = RichDocument()
    private var spans: [RichSpan] = []
    private var bold = 0, italic = 0, underline = 0, strike = 0, code = 0
    /// Etiquetas que abren estilo y cuánto suman al cerrarse (span, font).
    private var styledSpans: [(bold: Bool, italic: Bool, underline: Bool)] = []
    private var anchors: [(url: URL?, start: Int)] = []
    private var anchorText = ""
    private var heading: Int?
    private var quote = 0
    private var pre: String?
    private var lists: [(ordered: Bool, counter: Int)] = []
    private var listItems: [RichListItem] = []
    private var item: (level: Int, ordered: Bool, number: Int)?
    private var tableDepth = 0
    private var rows: [[[RichSpan]]] = []
    private var row: [[RichSpan]]?
    private var inCell = false
    private var seenLinks: Set<String> = []

    private static let tag = try! NSRegularExpression(pattern: "<!--.*?-->|<(/?)([A-Za-z][A-Za-z0-9]*)((?:\"[^\"]*\"|'[^']*'|[^'\">])*)>", options: [.dotMatchesLineSeparators])
    private static let attribute = try! NSRegularExpression(pattern: "([A-Za-z-]+)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))")
    private static let blockTags: Set<String> = ["p", "div", "section", "article", "header", "footer", "center", "figure", "figcaption", "main", "aside", "nav", "address", "dl", "dt", "dd"]

    mutating func run(_ html: String) {
        let clean = html.replacingOccurrences(of: "(?is)<(script|style|head|title|noscript)\\b[^>]*>.*?</\\1\\s*>", with: "", options: .regularExpression)
        let source = clean as NSString
        let matches = Self.tag.matches(in: clean, range: NSRange(location: 0, length: source.length))
        if matches.isEmpty {
            plainText(clean)
            return
        }
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                text(source.substring(with: NSRange(location: cursor, length: match.range.location - cursor)))
            }
            cursor = match.range.location + match.range.length
            guard match.range(at: 2).location != NSNotFound else { continue } // comentario
            let closing = source.substring(with: match.range(at: 1)) == "/"
            let name = source.substring(with: match.range(at: 2)).lowercased()
            let rawAttributes = match.range(at: 3).location == NSNotFound ? "" : source.substring(with: match.range(at: 3))
            closing ? close(name) : open(name, attributes: Self.attributes(rawAttributes))
        }
        if cursor < source.length { text(source.substring(from: cursor)) }
        finish()
    }

    /// Texto sin etiquetas: los saltos de línea separan párrafos.
    private mutating func plainText(_ raw: String) {
        let decoded = EminusText.decodeEntities(raw).replacingOccurrences(of: "\r\n", with: "\n")
        for paragraph in decoded.components(separatedBy: "\n\n") {
            let lines = paragraph.split(separator: "\n", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            spans = [RichSpan(text: text)]
            flush()
        }
        finish()
    }

    private static func attributes(_ raw: String) -> [String: String] {
        let source = raw as NSString
        var result: [String: String] = [:]
        for match in attribute.matches(in: raw, range: NSRange(location: 0, length: source.length)) {
            let key = source.substring(with: match.range(at: 1)).lowercased()
            let value = (2...4).lazy.map { match.range(at: $0) }.first { $0.location != NSNotFound }.map { source.substring(with: $0) } ?? ""
            result[key] = value
        }
        return result
    }

    // MARK: texto

    private mutating func text(_ raw: String) {
        if pre != nil {
            pre! += EminusText.decodeEntities(raw)
            return
        }
        var value = EminusText.decodeEntities(raw).replacingOccurrences(of: "\u{00A0}", with: " ")
        value = value.replacingOccurrences(of: "[\\s]+", with: " ", options: .regularExpression)
        guard !value.isEmpty else { return }
        // Fuera de un bloque, el espacio entre etiquetas no cuenta.
        if value == " ", spans.isEmpty || spans.last?.text.hasSuffix(" ") == true || spans.last?.text.hasSuffix("\n") == true { return }
        append(value)
    }

    private mutating func append(_ value: String) {
        let span = RichSpan(text: value, bold: bold > 0, italic: italic > 0, underline: underline > 0, strike: strike > 0,
                            code: code > 0, link: anchors.last?.url ?? nil)
        if !anchors.isEmpty { anchorText += value }
        if let last = spans.last, last.sameStyle(span) { spans[spans.count - 1].text += value }
        else { spans.append(span) }
    }

    private mutating func lineBreak() {
        if pre != nil { pre! += "\n"; return }
        guard !spans.isEmpty else { return }
        if let index = spans.indices.last { spans[index].text = spans[index].text.replacingOccurrences(of: " +$", with: "", options: .regularExpression) }
        append("\n")
    }

    // MARK: etiquetas

    private mutating func open(_ name: String, attributes: [String: String]) {
        switch name {
        case "br": lineBreak()
        case "b", "strong": bold += 1
        case "i", "em", "cite", "var": italic += 1
        case "u", "ins": underline += 1
        case "s", "strike", "del": strike += 1
        case "code", "kbd", "samp", "tt": code += 1
        case "span", "font":
            let style = (attributes["style"] ?? "").lowercased().replacingOccurrences(of: " ", with: "")
            let flags = (bold: style.contains("font-weight:bold") || style.range(of: "font-weight:[6-9]00", options: .regularExpression) != nil,
                         italic: style.contains("font-style:italic"),
                         underline: style.contains("text-decoration:underline") || style.contains("text-decoration-line:underline"))
            styledSpans.append(flags)
            if flags.bold { bold += 1 }
            if flags.italic { italic += 1 }
            if flags.underline { underline += 1 }
        case "a":
            let url = attributes["href"].flatMap(RichURL.external)
            anchors.append((url, spans.count))
            if anchors.count == 1 { anchorText = "" }
        case "h1", "h2", "h3", "h4", "h5", "h6":
            softBreak()
            heading = Int(name.dropFirst()) ?? 2
        case "blockquote":
            flush(); quote += 1
        case "pre":
            flush(); pre = ""
        case "ul", "ol":
            flushItem()
            if lists.isEmpty { flush() }
            lists.append((name == "ol", (Int(attributes["start"] ?? "") ?? 1) - 1))
        case "li":
            flushItem()
            guard !lists.isEmpty else { softBreak(); return }
            lists[lists.count - 1].counter += 1
            item = (lists.count - 1, lists[lists.count - 1].ordered, lists[lists.count - 1].counter)
        case "table":
            tableDepth += 1
            if tableDepth == 1 { flush(); rows = [] }
        case "tr":
            if tableDepth == 1 { finishRow(); row = [] }
        case "td", "th":
            guard tableDepth == 1 else { return }
            finishCell()
            if row == nil { row = [] }
            inCell = true
            if name == "th" { bold += 1 }
        case "img":
            guard let url = attributes["src"].flatMap(Self.imageURL) else {
                if let alt = attributes["alt"], !alt.isEmpty { append(alt) }
                return
            }
            if inCell || item != nil { append(attributes["alt"].map { $0.isEmpty ? "Imagen" : $0 } ?? "Imagen"); return }
            flush()
            document.blocks.append(.image(url, alt: EminusText.decodeEntities(attributes["alt"] ?? "")))
        case "iframe", "video", "audio", "source", "embed":
            if let url = (attributes["src"] ?? attributes["data-src"]).flatMap(RichURL.external) {
                addLink(RichURL.unembed(url), title: attributes["title"])
            }
        case "hr":
            flush(); document.blocks.append(.rule)
        default:
            if Self.blockTags.contains(name) { softBreak() }
        }
    }

    private mutating func close(_ name: String) {
        switch name {
        case "b", "strong": bold = max(0, bold - 1)
        case "i", "em", "cite", "var": italic = max(0, italic - 1)
        case "u", "ins": underline = max(0, underline - 1)
        case "s", "strike", "del": strike = max(0, strike - 1)
        case "code", "kbd", "samp", "tt": code = max(0, code - 1)
        case "span", "font":
            guard let flags = styledSpans.popLast() else { return }
            if flags.bold { bold = max(0, bold - 1) }
            if flags.italic { italic = max(0, italic - 1) }
            if flags.underline { underline = max(0, underline - 1) }
        case "a":
            guard let anchor = anchors.popLast() else { return }
            if let url = anchor.url, anchors.isEmpty { addLink(url, title: anchorText) }
        case "h1", "h2", "h3", "h4", "h5", "h6":
            flush(); heading = nil
        case "blockquote":
            flush(); quote = max(0, quote - 1)
        case "pre":
            if let text = pre {
                let trimmed = text.trimmingCharacters(in: .newlines)
                if !trimmed.trimmingCharacters(in: .whitespaces).isEmpty { document.blocks.append(.code(trimmed)) }
            }
            pre = nil
        case "li":
            flushItem()
        case "ul", "ol":
            flushItem()
            _ = lists.popLast()
            if lists.isEmpty, !listItems.isEmpty {
                document.blocks.append(.list(listItems))
                listItems = []
            }
        case "td", "th":
            guard tableDepth == 1 else { return }
            if name == "th" { bold = max(0, bold - 1) }
            finishCell()
        case "tr":
            if tableDepth == 1 { finishRow() }
        case "table":
            if tableDepth == 1 {
                finishRow()
                // Una tabla de una sola celda suele ser un marco: se lee como párrafos.
                let cells = rows.flatMap { $0 }
                if rows.count == 1, cells.count == 1 { document.blocks.append(.paragraph(cells[0])) }
                else if !rows.isEmpty { document.blocks.append(.table(rows)) }
                rows = []
            }
            tableDepth = max(0, tableDepth - 1)
        default:
            if Self.blockTags.contains(name) { softBreak() }
        }
    }

    /// Un bloque dentro de una lista o celda es un salto de línea; fuera, un párrafo nuevo.
    private mutating func softBreak() {
        if inCell || item != nil { lineBreak() } else { flush() }
    }

    private static func imageURL(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.lowercased().hasPrefix("data:image/") { return text.count < 7_000_000 ? URL(string: text) : nil }
        if text.hasPrefix("/"), !text.hasPrefix("//") { return URL(string: "https://eminus.uv.mx" + text) }
        guard let url = RichURL.external(text), url.scheme?.lowercased().hasPrefix("http") == true else { return nil }
        return url
    }

    private mutating func addLink(_ url: URL, title: String?) {
        guard url.scheme?.lowercased() != "mailto", seenLinks.insert(url.absoluteString).inserted else { return }
        let clean = title.map { EminusText.decodeEntities($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        let meaningful = clean.flatMap { text -> String? in
            guard !text.isEmpty, text.count <= 140, RichURL.external(text) == nil, !text.lowercased().hasPrefix("www.") else { return nil }
            return text
        }
        document.links.append(RichLink(url: url, title: meaningful))
    }

    // MARK: bloques

    private mutating func takeSpans() -> [RichSpan]? {
        var result = spans
        spans = []
        // Se recortan espacios y saltos en los extremos.
        while let first = result.first {
            let trimmed = String(first.text.drop { $0 == " " || $0 == "\n" })
            if trimmed.isEmpty { result.removeFirst() } else { result[0].text = trimmed; break }
        }
        while let last = result.last {
            var text = last.text
            while text.last == " " || text.last == "\n" { text.removeLast() }
            if text.isEmpty { result.removeLast() } else { result[result.count - 1].text = text; break }
        }
        result = Self.linkify(result)
        return result.isEmpty ? nil : result
    }

    private mutating func flush() {
        if inCell || item != nil { return }
        guard let content = takeSpans() else { return }
        if let heading { document.blocks.append(.heading(level: heading, content)) }
        else if quote > 0 { document.blocks.append(.quote(content)) }
        else { document.blocks.append(.paragraph(content)) }
    }

    private mutating func flushItem() {
        guard let current = item else { return }
        item = nil
        if let content = takeSpans() {
            listItems.append(RichListItem(level: current.level, ordered: current.ordered, number: current.number, spans: content))
        }
    }

    private mutating func finishCell() {
        guard inCell else { return }
        inCell = false
        let cell = takeSpans() ?? []
        row?.append(cell)
    }

    private mutating func finishRow() {
        finishCell()
        if let row, row.contains(where: { !$0.isEmpty }) { rows.append(row) }
        row = nil
    }

    private mutating func finish() {
        flushItem()
        if !listItems.isEmpty { document.blocks.append(.list(listItems)); listItems = [] }
        if tableDepth > 0 { finishRow(); if !rows.isEmpty { document.blocks.append(.table(rows)) }; tableDepth = 0 }
        if let text = pre, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { document.blocks.append(.code(text)); pre = nil }
        inCell = false
        flush()
    }

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// Las direcciones escritas como texto también se pueden tocar.
    private static func linkify(_ spans: [RichSpan]) -> [RichSpan] {
        guard let detector else { return spans }
        return spans.flatMap { span -> [RichSpan] in
            guard span.link == nil, !span.code, span.text.contains("://") || span.text.lowercased().contains("www.") else { return [span] }
            let source = span.text as NSString
            var pieces: [RichSpan] = []
            var cursor = 0
            for match in detector.matches(in: span.text, range: NSRange(location: 0, length: source.length)) {
                guard let url = match.url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { continue }
                if match.range.location > cursor {
                    var before = span; before.text = source.substring(with: NSRange(location: cursor, length: match.range.location - cursor)); pieces.append(before)
                }
                var linked = span; linked.text = source.substring(with: match.range); linked.link = url
                pieces.append(linked)
                cursor = match.range.location + match.range.length
            }
            if cursor < source.length { var rest = span; rest.text = source.substring(from: cursor); pieces.append(rest) }
            return pieces.isEmpty ? [span] : pieces
        }
    }
}
