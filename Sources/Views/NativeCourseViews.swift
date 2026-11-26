import SwiftUI
import QuickLook

struct NativeDestinationView: View {
    @Environment(\.dismiss) private var dismiss
    let destination: CampusDestination
    @State private var busy = false
    @State private var unsaved = false
    @State private var confirmDiscard = false

    var body: some View {
        NavigationStack {
            Group {
                switch destination {
                case let .page(course, page): NativeCoursePage(courseID: course, page: page)
                case let .delivery(activity): NativeDeliveryView(activityID: activity, busy: $busy, unsaved: $unsaved)
                }
            }
            .campusRoutes()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { if unsaved { confirmDiscard = true } else { dismiss() } }
                        .disabled(busy)
                        .confirmationDialog("¿Descartar los cambios?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                            Button("Descartar cambios", role: .destructive) { dismiss() }
                        } message: {
                            Text("El texto y los archivos que no guardaste se perderán.")
                        }
                }
            }
        }
        // Deslizar hacia abajo no borra una entrega a medias.
        .interactiveDismissDisabled(busy || unsaved)
        // En iPad, las entregas usan una hoja amplia.
        .presentationSizing(.page)
    }
}

struct NativeCoursePage: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @State private var search = ""
    let courseID: String
    let page: CoursePage

    private var course: Course? { store.coursesByID[courseID] }
    private var tint: Color { course?.tint ?? .accentColor }

    var body: some View {
        Group {
            switch page {
            case .activities:
                if let course {
                    ActivitiesView(course: course)
                        .refreshable { await refreshCampus(store, session) }
                } else {
                    CoursePageScroll(tint: tint) {
                        EmptyStateCard(title: "Curso no disponible", symbol: page.symbol, color: tint)
                    }
                }
            case .library:
                CoursePageScroll(tint: tint) {
                    Card {
                        VStack(alignment: .leading, spacing: 14) {
                            CourseCardHeading("Biblioteca virtual", symbol: page.symbol, tint: tint, detail: true)
                            Text("Consulta libros, revistas y bases de datos de la Universidad Veracruzana.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            LinkCard(url: URL(string: "https://www.uv.mx/bvirtual/")!, title: "Abrir biblioteca UV")
                            Label("Se abre fuera de Eminus.", systemImage: "arrow.up.right.square")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            case .members:
                resources.searchable(text: $search, prompt: "Nombre, rol o correo")
            default:
                resources
            }
        }
        .tint(tint)
        .navigationTitle(page.rawValue)
        .navigationSubtitle(course?.displayTitle ?? "")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var resources: some View {
        CourseResourceList(
            emptyTitle: "Sin " + (page == .lounge ? "reuniones" : page.rawValue.lowercased()),
            symbol: page.symbol,
            tint: tint,
            showWhenEmpty: page == .content,
            fetch: load
        ) { items in
            switch page {
            case .content:
                CourseUnits(courseID: courseID, units: items)
                Card { CourseContentZip(courseID: courseID, units: items) }
            case .members: CourseMembers(items: items, search: search)
            case .forums: CourseForumList(courseID: courseID, items: items)
            case .messages: CourseInbox(courseID: courseID, items: items)
            case .exams: CourseExams(items: items)
            case .tracking: CourseTracking(items: items)
            case .lounge: CourseMeetings(items: items)
            case .activities, .library: EmptyView()
            }
        }
    }

    private func load() async throws -> [CampusResource] {
        if store.isSample {
            return CoursePageSamples.resources(page, teacher: course?.displayTeacher)
        }
        guard let token = session.token else { throw EminusError.signedOut }
        return try await EminusAPI().resources(page, course: courseID, token: token)
    }
}

struct NativeFiles: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    let files: [CampusFile]
    /// Nombre del ZIP al descargar varios archivos.
    var archiveTitle = "Archivos de Eminus"
    @State private var preview: URL?
    @State private var loading: String?
    @State private var downloadTask: Task<Void, Never>?
    /// Identifica la descarga vigente: una cancelada no limpia el estado de la siguiente.
    @State private var downloadID = UUID()
    @State private var failedFiles: [String: String] = [:]
    @State private var selecting = false
    @State private var selected: Set<String> = []
    @State private var job = ZipJob()

    private static let demoMessage = "Las descargas no están disponibles en el modo de ejemplo."

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(files) { file in
                VStack(alignment: .leading, spacing: 6) {
                    if loading == file.id && !selecting {
                        // Mientras descarga, la fila no es un botón: «Cancelar» queda como control propio.
                        FileCardRow(name: file.name) {
                            HStack(spacing: 4) {
                                ProgressView()
                                    .accessibilityLabel("Descargando \(file.name)")
                                Button {
                                    cancelDownload()
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 44, height: 44)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .hoverEffect(.highlight)
                                .accessibilityLabel("Cancelar descarga de \(file.name)")
                            }
                        }
                        .accessibilityElement(children: .contain)
                    } else {
                        Button {
                            if selecting {
                                if selected.contains(file.id) { selected.remove(file.id) } else { selected.insert(file.id) }
                            } else {
                                open(file)
                            }
                        } label: {
                            FileCardRow(name: file.name) {
                                if selecting {
                                    Image(systemName: selected.contains(file.id) ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(selected.contains(file.id) ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                        .contentTransition(.symbolEffect(.replace))
                                        .frame(width: 32, height: 32)
                                } else {
                                    Image(systemName: "arrow.down.circle")
                                        .font(.title3)
                                        .foregroundStyle(store.isSample ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                                }
                            }
                        }
                        .buttonStyle(CardPressStyle())
                        .hoverEffect(.highlight)
                        .disabled(!selecting && ((loading != nil && loading != file.id) || job.isRunning))
                        .accessibilityHint(selecting ? "Seleccionar para el ZIP" : "Descargar y abrir vista previa")
                        .accessibilityAddTraits(selecting && selected.contains(file.id) ? .isSelected : [])
                        .contextMenu {
                            Button("Abrir", systemImage: "eye") { open(file) }
                            if files.count > 1, !store.isSample {
                                Button("Seleccionar varios", systemImage: "checkmark.circle") { selecting = true; selected = [file.id] }
                            }
                        }
                    }

                    if let error = failedFiles[file.id] {
                        StatusBanner(
                            kind: .error,
                            title: "No se pudo descargar",
                            detail: error,
                            actionTitle: "Reintentar",
                            actionSymbol: "arrow.clockwise"
                        ) {
                            open(file)
                        }
                    }
                }
            }
            .quickLookPreview($preview)

            if store.isSample {
                Text(Self.demoMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            } else if files.count > 1 {
                zipControls
            }
        }
        .onDisappear { cancelDownload() }
    }

    private var zipControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch job.phase {
            case .collecting, .downloading:
                ZipProgress(job: job)
            default:
                zipButtons
            }
            ZipResult(
                job: job,
                onOpen: { url in preview = url },
                onRetryFailed: { job.retryFailed(token: session.token) }
            )
        }
        .sensoryFeedback(.selection, trigger: selected)
        .sensoryFeedback(.success, trigger: job.created) { _, archive in archive?.isComplete == true }
        .sensoryFeedback(.warning, trigger: job.created) { _, archive in archive?.isComplete == false }
        .onChange(of: job.created) { _, archive in
            if let archive, archive.isComplete { preview = archive.url }
        }
    }

    private var zipButtons: some View {
        HStack(spacing: 12) {
            Button(selecting ? "Descargar \(selected.count) en ZIP" : "Descargar todo en ZIP", systemImage: "doc.zipper") {
                let chosen = selecting ? files.filter { selected.contains($0.id) } : files
                let entries = chosen.map { FileBundle.Entry(file: $0) }
                job.start(title: archiveTitle, token: session.token) { _ in entries }
                selecting = false
            }
            .disabled(selecting && selected.isEmpty)
            Spacer(minLength: 0)
            if selecting {
                Button(selected.count == files.count ? "Quitar selección" : "Seleccionar todos") {
                    selected = selected.count == files.count ? [] : Set(files.map(\.id))
                }
            }
            Button(selecting ? "Cancelar" : "Seleccionar") { selecting.toggle(); selected = [] }
        }
        .font(.subheadline.weight(.medium))
        .buttonStyle(.borderless)
        .frame(minHeight: 44)
    }

    private func cancelDownload() {
        downloadTask?.cancel()
        downloadTask = nil
        loading = nil
    }

    private func open(_ file: CampusFile) {
        if store.isSample {
            store.showNotice(Self.demoMessage, kind: .info)
            return
        }
        if loading == file.id { return }
        cancelDownload()
        failedFiles.removeValue(forKey: file.id)
        loading = file.id
        let id = UUID()
        downloadID = id
        downloadTask = Task {
            defer {
                if downloadID == id {
                    loading = nil
                    downloadTask = nil
                }
            }
            do {
                guard let token = session.token else { throw EminusError.signedOut }
                let url = try await EminusAPI().download(file, token: token)
                try Task.checkCancellation()
                guard downloadID == id else { return }
                preview = url
            } catch is CancellationError {
            } catch {
                // Cancelar corta la petición con un error de red: no es un fallo que mostrar.
                guard !Task.isCancelled, downloadID == id else { return }
                failedFiles[file.id] = error.localizedDescription
            }
        }
    }
}

/// Avance de un ZIP con botón para detenerlo.
struct ZipProgress: View {
    let job: ZipJob

    var body: some View {
        HStack(spacing: 12) {
            switch job.phase {
            case let .downloading(done, total):
                ProgressView(value: Double(done), total: Double(max(total, 1))) {
                    Text("Descargando \(done) de \(total)…").font(.subheadline)
                }
            default:
                ProgressView()
                Text("Buscando archivos…").font(.subheadline)
            }
            Spacer(minLength: 0)
            Button {
                job.cancel()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Detener descarga")
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
    }
}

/// ZIP terminado: muestra primero si está completo o parcial, permite abrir Quick Look, compartir o reintentar faltantes.
struct ZipResult: View {
    @Environment(\.appCardStyle) private var cardStyle
    let job: ZipJob
    var onOpen: ((URL) -> Void)? = nil
    var onRetryFailed: (() -> Void)? = nil

    var body: some View {
        switch job.phase {
        case let .finished(archive):
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: archive.isComplete ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(archive.isComplete ? .green : .orange)
                    Text(archive.isComplete
                         ? "ZIP completo · \(archive.saved == 1 ? "1 archivo" : "\(archive.saved) archivos")"
                         : "ZIP parcial · \(archive.saved) de \(archive.total) archivos")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(archive.isComplete ? .green : .orange)
                }

                if let error = job.lastError {
                    Label("El reintento no funcionó: \(error)", systemImage: "exclamationmark.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                if !archive.failed.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Faltaron por descargar:")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        ForEach(archive.failed, id: \.self) { name in
                            HStack(spacing: 8) {
                                Image(systemName: FileIcon.symbol(name))
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                                Text(name)
                                    .font(.footnote)
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous))
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { resultActions(archive) }
                    VStack(alignment: .leading, spacing: 8) { resultActions(archive) }
                }
            }
            .padding(.top, 4)
        case let .failed(message):
            StatusBanner(kind: .error, title: "No se pudo crear el ZIP", detail: message)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private func resultActions(_ archive: FileBundle.Archive) -> some View {
        if let onOpen {
            Button("Ver ZIP", systemImage: "eye") { onOpen(archive.url) }
                .buttonStyle(.glass)
                .controlSize(.small)
        }
        ShareLink(item: archive.url) {
            Label("Compartir o guardar", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(.glass)
        .controlSize(.small)
        if !archive.failedEntries.isEmpty, let onRetryFailed {
            Button("Reintentar faltantes", systemImage: "arrow.clockwise") { onRetryFailed() }
                .buttonStyle(.glass)
                .controlSize(.small)
        }
    }
}

/// Todo el contenido de un curso en un ZIP, con una carpeta por unidad.
private struct CourseContentZip: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    let courseID: String
    let units: [CampusResource]
    @State private var job = ZipJob()
    @State private var preview: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if job.isRunning {
                ZipProgress(job: job)
            } else {
                Button("Descargar todo el contenido en ZIP", systemImage: "doc.zipper") {
                    if store.isSample {
                        store.showNotice("Las descargas no están disponibles en el modo de ejemplo.", kind: .info)
                        return
                    }
                    let course = courseID, units = units
                    let title = "Contenido - " + (store.coursesByID[courseID]?.displayTitle ?? "Curso")
                    job.start(title: title, token: session.token) { token in
                        try await FileBundle.courseContent(course: course, units: units, token: token)
                    }
                }
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44, alignment: .leading)
            }
            ZipResult(
                job: job,
                onOpen: { url in preview = url },
                onRetryFailed: { job.retryFailed(token: session.token) }
            )
            Text(store.isSample
                 ? "Las descargas no están disponibles en el modo de ejemplo."
                 : "Reúne los archivos de todas las unidades, cada una en su carpeta.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .quickLookPreview($preview)
        .sensoryFeedback(.success, trigger: job.created) { _, archive in archive?.isComplete == true }
        .sensoryFeedback(.warning, trigger: job.created) { _, archive in archive?.isComplete == false }
        .onChange(of: job.created) { _, archive in
            if let archive, archive.isComplete { preview = archive.url }
        }
    }
}

struct NativeComposer: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appCardStyle) private var cardStyle
    let title: String
    var contextLabel: String? = nil
    var placeholder: String = "Escribe tu mensaje…"
    let send: (String) async throws -> Void
    @State private var text = ""
    @State private var sending = false
    @State private var failure: String?
    @State private var confirmDiscard = false
    @FocusState private var focused: Bool

    private var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let contextLabel, !contextLabel.isEmpty {
                        Text(contextLabel)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }

                    let shape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $text)
                            .frame(minHeight: 200)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .focused($focused)
                            .accessibilityLabel("Texto")
                            .disabled(sending)
                        if text.isEmpty {
                            Text(placeholder)
                                .font(.body)
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 16)
                                .allowsHitTesting(false)
                        }
                    }
                    .background(Color(.secondarySystemGroupedBackground), in: shape)
                    .overlay {
                        shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    }

                    if let failure {
                        StatusBanner(kind: .error, title: "No se pudo enviar", detail: failure)
                    }
                }
                .padding(16)
                .readableWidth(680)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") {
                        if hasText { confirmDiscard = true } else { dismiss() }
                    }
                    .disabled(sending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(sending ? "Enviando…" : "Enviar") {
                        Task {
                            sending = true; failure = nil
                            defer { sending = false }
                            do { try await send(text); dismiss() }
                            catch { failure = error.localizedDescription }
                        }
                    }
                    .disabled(sending || !hasText)
                }
            }
            .confirmationDialog("¿Descartar texto?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Descartar texto", role: .destructive) { dismiss() }
                Button("Seguir escribiendo", role: .cancel) {}
            } message: {
                Text("Se perderá lo que escribiste.")
            }
            .interactiveDismissDisabled(sending || hasText)
            .onAppear { focused = true }
        }
    }
}
