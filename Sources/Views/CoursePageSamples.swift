import Foundation

enum CoursePageSamples {
    static let unreadMessageID = "sample-message"

    static func resources(_ page: CoursePage, teacher: String?) -> [CampusResource] {
        let name = teacher ?? "Mariana Hernández"
        let guide = CampusFile(name: "Guía de prácticas.pdf", url: URL(string: "https://example.com/guia.pdf")!)
        switch page {
        case .content:
            return [
                CampusResource(id: "sample-unit-1", title: "Introducción a las redes", text: "Conceptos, lecturas y práctica guiada."),
                CampusResource(id: "sample-unit-2", title: "Protocolos y servicios", text: "Direccionamiento, DNS y herramientas de diagnóstico.")
            ]
        case .members:
            return [
                CampusResource(id: "teacher", title: name, subtitle: "Facilitador", email: "docente@uv.mx",
                               lastAccess: .now.addingTimeInterval(-3600)),
                CampusResource(id: "student", title: "Ana Sofía Martínez López", subtitle: "Estudiante",
                               email: "zs00000000@estudiantes.uv.mx"),
                CampusResource(id: "student-2", title: "Diego Cruz Ramos", subtitle: "Estudiante",
                               email: "zs00000001@estudiantes.uv.mx", lastAccess: .now.addingTimeInterval(-7200))
            ]
        case .forums:
            let reply = CampusResource(id: "forum-reply", title: "Respuesta", subtitle: "\(name) · \(date(hours: -12))",
                                       text: "<p>Sí. Incluye cuándo lo observaste y cómo lo resolviste.</p>")
            let comment = CampusResource(id: "forum-comment", title: "Comentario",
                                         subtitle: "Ana Sofía Martínez López · \(date(hours: -24))",
                                         text: "<p>¿Podemos hablar de un problema con la red de casa?</p>", responses: [reply])
            return [
                CampusResource(id: "forum-discussion", title: "Problemas de conexión",
                               text: "<p>Describe un problema de red que hayas observado y cómo lo diagnosticarías.</p>", responses: [comment]),
                CampusResource(id: "forum-questions", title: "Dudas sobre las prácticas",
                               text: "<p>Comparte tus preguntas sobre las guías y los ejercicios de la unidad.</p>")
            ]
        case .messages:
            let reply = CampusResource(id: "mail-reply", title: "Respuesta", subtitle: "Ana Sofía Martínez López · \(date(hours: -8))",
                                       text: "<p>Gracias. Revisaré la primera práctica antes de la sesión.</p>")
            return [
                CampusResource(id: unreadMessageID, title: "Material para la próxima clase",
                               subtitle: "\(name) · \(date(hours: -10))",
                               text: "<p>Lee la guía adjunta antes de clase. Revisaremos el ejercicio de la primera página.</p>",
                               files: [guide], replyTo: [:], responses: [reply]),
                CampusResource(id: "sample-news", title: "Bienvenida al curso", subtitle: "\(name) · \(date(hours: -48))",
                               text: "<p>El programa y las fechas de evaluación están en Contenido.</p>", replyTo: [:])
            ]
        case .exams:
            return [
                exam("exam-1", "Protocolos de red", from: -2, to: 24, duration: 45, grade: "Sin calificación"),
                exam("exam-2", "Direccionamiento y DNS", from: 72, to: 96, duration: 60, grade: "Sin calificación"),
                exam("exam-3", "Conceptos básicos", from: -72, to: -24, duration: 30, grade: "Calificación: 9 / 10")
            ]
        case .tracking:
            return [
                CampusResource(id: "summary", title: "Mi avance", subtitle: "Recursos: 3 / 5 · Puntos: 28 / 50"),
                CampusResource(id: "actividades1", title: "Diagnóstico de red", subtitle: "10 de 10 puntos · Realizada"),
                CampusResource(id: "actividades2", title: "Práctica de DNS", subtitle: "Sin realizar"),
                CampusResource(id: "foros1", title: "Problemas de conexión", subtitle: "9 de 10 puntos · Realizado"),
                CampusResource(id: "examenes1", title: "Conceptos básicos", subtitle: "9 de 10 puntos · Realizado"),
                CampusResource(id: "examenes2", title: "Direccionamiento y DNS", subtitle: "Sin realizar")
            ]
        case .lounge:
            return [
                CampusResource(id: "room-teams", title: "Asesoría semanal", subtitle: date(hours: 24),
                               link: URL(string: "https://teams.microsoft.com/")),
                CampusResource(id: "room-zoom", title: "Revisión de prácticas", subtitle: date(hours: 72),
                               link: URL(string: "https://zoom.us/")),
                CampusResource(id: "room-meet", title: "Tutoría de redes", subtitle: date(hours: 96),
                               link: URL(string: "https://meet.google.com/"))
            ]
        case .activities, .library:
            return []
        }
    }

    static func unitCount(_ unit: CampusResource) -> Int? {
        guard unit.id.hasPrefix("sample-unit-") else { return nil }
        return elements(unit.id).count
    }

    static func elements(_ unit: String) -> [CampusResource] {
        if unit == "0" {
            return [CampusResource(id: "sample", title: "Instrucciones del curso",
                                   text: "<p>Aquí aparecen los materiales publicados por el docente.</p>")]
        }
        if unit == "sample-unit-2" {
            return [
                CampusResource(id: "dns", title: "Introducción a DNS",
                               text: "<p>Revisa los tipos de registros antes de hacer la práctica.</p>",
                               link: URL(string: "https://www.iana.org/help/nameserver-requirements"))
            ]
        }
        return [
            CampusResource(id: "notes", title: "Conceptos de redes", text: """
                <h2>Antes de empezar</h2>
                <p>Una red permite intercambiar datos entre dispositivos. En esta unidad veremos cómo se identifican y se conectan.</p>
                <ul><li>Identifica la dirección IP de tu equipo.</li><li>Describe qué hace el <strong>router</strong>.</li></ul>
                """),
            CampusResource(id: "handout", title: "Guía de prácticas", text: "<p>Descarga la guía para preparar el primer ejercicio.</p>",
                           files: [CampusFile(name: "Guía de prácticas.pdf", url: URL(string: "https://example.com/guia.pdf")!)]),
            CampusResource(id: "video", title: "Cómo funciona internet", text: "<p>Repasa cómo se enrutan los paquetes.</p>",
                           link: URL(string: "https://www.youtube.com/watch?v=Dxcc6ycZ73M"))
        ]
    }

    static func post(_ text: String) -> CampusResource {
        CampusResource(id: UUID().uuidString, title: "Comentario", subtitle: "Tú · \(date(hours: 0))", text: EminusAPI.html(text))
    }

    private static func exam(_ id: String, _ title: String, from start: Int, to end: Int, duration: Int, grade: String) -> CampusResource {
        CampusResource(id: id, title: title, subtitle: grade,
                       text: "Inicio: \(date(hours: start))\nFin: \(date(hours: end))\nDuración: \(duration)")
    }

    private static func date(hours: Int) -> String {
        Date.now.addingTimeInterval(Double(hours) * 3600).ISO8601Format()
    }
}
