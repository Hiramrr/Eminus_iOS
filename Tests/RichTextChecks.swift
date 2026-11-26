// Pruebas del texto con formato y los enlaces. Compilar y correr en la Mac:
//
//   swiftc -parse-as-library Sources/Core/EminusText.swift Sources/Core/EminusRichText.swift Sources/Core/LinkKind.swift \
//     Tests/RichTextChecks.swift -o /tmp/eminus-glass-richtext && /tmp/eminus-glass-richtext

import Foundation

@main
struct RichTextChecks {
    static func text(_ spans: [RichSpan]) -> String { spans.map(\.text).joined() }

    static func main() {
        // Párrafos, estilos y enlaces dentro del texto.
        var doc = RichDocument.parse("<p>Lee el <strong>capítulo 2</strong> y <a href=\"https://drive.google.com/file/d/abc/view\">la guía</a>.</p><p>&nbsp;</p><p>Entrega&nbsp;el viernes</p>")
        precondition(doc.blocks.count == 2, "\(doc.blocks)")
        guard case let .paragraph(first) = doc.blocks[0] else { fatalError() }
        precondition(text(first) == "Lee el capítulo 2 y la guía.")
        precondition(first.contains { $0.bold && $0.text == "capítulo 2" })
        precondition(first.contains { $0.link?.host == "drive.google.com" && $0.text == "la guía" })
        precondition(doc.links == [RichLink(url: URL(string: "https://drive.google.com/file/d/abc/view")!, title: "la guía")])
        guard case let .paragraph(second) = doc.blocks[1] else { fatalError() }
        precondition(text(second) == "Entrega el viernes")

        // Saltos de línea, listas anidadas y numeradas.
        doc = RichDocument.parse("Uno<br>Dos<ul><li>A</li><li>B<ol><li>B1</li><li><p>B2</p></li></ol></li></ul><ol start=\"3\"><li>Tres</li></ol>")
        guard case let .paragraph(lines) = doc.blocks[0] else { fatalError("\(doc.blocks)") }
        precondition(text(lines) == "Uno\nDos")
        guard case let .list(items) = doc.blocks[1] else { fatalError("\(doc.blocks)") }
        precondition(items.map { text($0.spans) } == ["A", "B", "B1", "B2"])
        precondition(items.map(\.level) == [0, 0, 1, 1])
        precondition(items[2].ordered && items[2].number == 1 && items[3].number == 2)
        guard case let .list(started) = doc.blocks[2] else { fatalError() }
        precondition(started[0].number == 3)

        // Títulos, tablas, citas, código, imágenes, separadores y vídeos incrustados.
        doc = RichDocument.parse("""
        <h2>Rúbrica</h2><table><tr><th>Criterio</th><th>Puntos</th></tr><tr><td>Formato</td><td>2</td></tr></table>
        <blockquote>Cita</blockquote><pre>let x = 1\n  x + 1</pre><img src="/thumbnail/a.png" alt="Diagrama"><hr>
        <iframe src="https://www.youtube.com/embed/xyz123" title="Clase 1"></iframe>
        <script>alert(1)</script><style>p{}</style><!-- nota -->
        """)
        guard case let .heading(level, title) = doc.blocks[0], level == 2, text(title) == "Rúbrica" else { fatalError("\(doc.blocks)") }
        guard case let .table(rows) = doc.blocks[1] else { fatalError("\(doc.blocks)") }
        precondition(rows.map { $0.map(text) } == [["Criterio", "Puntos"], ["Formato", "2"]])
        precondition(rows[0][0].allSatisfy(\.bold))
        guard case let .quote(cited) = doc.blocks[2], text(cited) == "Cita" else { fatalError() }
        guard case let .code(source) = doc.blocks[3], source == "let x = 1\n  x + 1" else { fatalError("\(doc.blocks[3])") }
        guard case let .image(image, alt) = doc.blocks[4], image.absoluteString == "https://eminus.uv.mx/thumbnail/a.png", alt == "Diagrama" else { fatalError() }
        guard case .rule = doc.blocks[5] else { fatalError() }
        precondition(doc.blocks.count == 6, "\(doc.blocks)")
        precondition(doc.links == [RichLink(url: URL(string: "https://www.youtube.com/watch?v=xyz123")!, title: "Clase 1")])
        precondition(!doc.blocks.flatMap(\.spans).contains { $0.text.contains("alert") })

        // Estilos en span, enlaces inseguros, direcciones en texto y una tabla de una celda.
        doc = RichDocument.parse("<table><tr><td><span style=\"font-weight: 700\">Aviso</span> <a href=\"javascript:alert(1)\">clic</a> ver https://uv.mx/x y www.google.com</td></tr></table>")
        guard case let .paragraph(cell) = doc.blocks[0] else { fatalError("\(doc.blocks)") }
        precondition(cell.first?.bold == true && cell.first?.text == "Aviso")
        precondition(!cell.contains { $0.link?.scheme == "javascript" })
        precondition(cell.contains { $0.link?.absoluteString == "https://uv.mx/x" })
        precondition(doc.links.map(\.url.host) == ["uv.mx", "www.google.com"], "\(doc.links)")

        // Texto sin HTML: los saltos se conservan.
        doc = RichDocument.parse("Hola\nsegunda línea\n\nOtro párrafo &amp; más")
        precondition(doc.blocks.map { text($0.spans) } == ["Hola\nsegunda línea", "Otro párrafo & más"], "\(doc.blocks)")
        precondition(RichDocument.parse("<p> </p><div><br></div>").isEmpty)
        precondition(RichDocument.cached("<b>x</b>") == RichDocument.parse("<b>x</b>"))

        // Un enlace cuyo texto es la propia dirección no se usa como título.
        doc = RichDocument.parse("<a href=\"https://teams.microsoft.com/l/meetup-join/1\">https://teams.microsoft.com/l/meetup-join/1</a>")
        precondition(doc.links.first?.title == nil)

        // Tipo de enlace: icono y nombre del servicio.
        let cases: [(String, LinkKind)] = [
            ("https://youtu.be/abc", .youtube), ("https://www.youtube.com/watch?v=1", .youtube),
            ("https://docs.google.com/document/d/1/edit", .googleDocs), ("https://docs.google.com/spreadsheets/d/1", .googleSheets),
            ("https://docs.google.com/presentation/d/1", .googleSlides), ("https://docs.google.com/forms/d/1", .form),
            ("https://forms.office.com/r/1", .form), ("https://drive.google.com/file/d/1", .googleDrive),
            ("https://teams.microsoft.com/l/1", .teams), ("https://uv-mx.zoom.us/j/1", .zoom), ("https://meet.google.com/abc", .meet),
            ("https://uvmx-my.sharepoint.com/x", .microsoft365), ("https://www.uv.mx/bvirtual/", .uv),
            ("https://example.com/files/guia.PDF", .pdf), ("https://es.wikipedia.org/wiki/Red", .wikipedia),
            ("https://github.com/a/b", .github), ("https://example.com", .web),
        ]
        for (raw, kind) in cases { precondition(LinkKind(URL(string: raw)!) == kind, "\(raw) → \(LinkKind(URL(string: raw)!))") }
        precondition(LinkKind.title(for: URL(string: "https://example.com/docs/Gu%C3%ADa_final.pdf")!) == "Guía final.pdf")
        precondition(LinkKind.title(for: URL(string: "https://www.youtube.com/watch?v=1")!) == "Video de YouTube")
        precondition(LinkKind.title(for: URL(string: "https://www.example.com/")!) == "example.com")
        precondition(LinkKind.displayHost(URL(string: "https://www.example.com/a")!) == "example.com")
        print("Rich text checks passed: paragraphs, styles, inline links, lists, headings, tables, quotes, code, images, embeds, unsafe links, autolinks, plain text, link kinds and titles")
    }
}
