import Foundation

/// Servicio de un enlace externo, para mostrar su icono y su nombre en lugar de la dirección.
enum LinkKind: Hashable {
    case youtube, googleDocs, googleSheets, googleSlides, googleDrive, form, teams, zoom, meet,
         microsoft365, uv, pdf, wikipedia, github, video, mail, web

    init(_ url: URL) {
        let host = (url.host ?? "").lowercased()
        let path = url.path.lowercased()
        func on(_ domain: String) -> Bool { host == domain || host.hasSuffix("." + domain) }
        if url.scheme?.lowercased() == "mailto" { self = .mail }
        else if on("youtube.com") || on("youtu.be") || on("youtube-nocookie.com") { self = .youtube }
        else if on("docs.google.com") {
            if path.hasPrefix("/spreadsheets") { self = .googleSheets }
            else if path.hasPrefix("/presentation") { self = .googleSlides }
            else if path.hasPrefix("/forms") { self = .form }
            else { self = .googleDocs }
        }
        else if on("forms.gle") || on("forms.office.com") || on("forms.microsoft.com") { self = .form }
        else if on("drive.google.com") { self = .googleDrive }
        else if on("teams.microsoft.com") || on("teams.live.com") { self = .teams }
        else if on("zoom.us") { self = .zoom }
        else if on("meet.google.com") { self = .meet }
        else if on("sharepoint.com") || on("onedrive.live.com") || on("1drv.ms") || on("office.com") { self = .microsoft365 }
        else if path.hasSuffix(".pdf") { self = .pdf }
        else if on("uv.mx") { self = .uv }
        else if on("wikipedia.org") { self = .wikipedia }
        else if on("github.com") { self = .github }
        else if on("vimeo.com") || ["mp4", "mov", "m4v", "webm"].contains((path as NSString).pathExtension) { self = .video }
        else { self = .web }
    }

    /// SF Symbol del servicio.
    var symbol: String {
        switch self {
        case .youtube, .video: return "play.rectangle.fill"
        case .googleDocs: return "doc.text.fill"
        case .googleSheets: return "tablecells.fill"
        case .googleSlides: return "rectangle.on.rectangle.angled.fill"
        case .googleDrive: return "externaldrive.fill"
        case .form: return "checklist"
        case .teams, .zoom, .meet: return "video.fill"
        case .microsoft365: return "folder.fill"
        case .uv: return "building.columns.fill"
        case .pdf: return "doc.richtext.fill"
        case .wikipedia: return "book.closed.fill"
        case .github: return "chevron.left.forwardslash.chevron.right"
        case .mail: return "envelope.fill"
        case .web: return "globe"
        }
    }

    /// Nombre del servicio, o nil si es una página cualquiera.
    var service: String? {
        switch self {
        case .youtube: return "YouTube"
        case .googleDocs: return "Documentos de Google"
        case .googleSheets: return "Hojas de cálculo de Google"
        case .googleSlides: return "Presentaciones de Google"
        case .googleDrive: return "Google Drive"
        case .form: return "Formulario"
        case .teams: return "Microsoft Teams"
        case .zoom: return "Zoom"
        case .meet: return "Google Meet"
        case .microsoft365: return "OneDrive"
        case .uv: return "Universidad Veracruzana"
        case .pdf: return "PDF"
        case .wikipedia: return "Wikipedia"
        case .github: return "GitHub"
        case .video: return "Video"
        case .mail: return "Correo"
        case .web: return nil
        }
    }

    /// Una reunión o un video: la acción principal es unirse o ver.
    var action: String {
        switch self {
        case .teams, .zoom, .meet: return "Unirse"
        case .youtube, .video: return "Ver"
        case .form: return "Responder"
        case .mail: return "Escribir"
        default: return "Abrir"
        }
    }

    static func displayHost(_ url: URL) -> String {
        if url.scheme?.lowercased() == "mailto" { return url.absoluteString.replacingOccurrences(of: "mailto:", with: "") }
        let host = url.host ?? url.absoluteString
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Título legible cuando el HTML no da uno: el nombre del archivo, el servicio o el dominio.
    static func title(for url: URL) -> String {
        let kind = LinkKind(url)
        switch kind {
        case .youtube: return "Video de YouTube"
        case .teams, .zoom, .meet: return "Reunión de \(kind.service!)"
        case .googleDocs, .googleSheets, .googleSlides, .googleDrive, .form, .microsoft365: return kind.service!
        default: break
        }
        let last = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
        if last != "/", !last.isEmpty, last.contains("."), last.count <= 80 {
            return last.replacingOccurrences(of: "_", with: " ")
        }
        return displayHost(url)
    }
}
