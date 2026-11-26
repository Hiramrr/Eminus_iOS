import SwiftUI
import UniformTypeIdentifiers

struct NativeDeliveryView: View {
    private enum LoadState { case loading, loaded, failed }
    private enum SaveAction { case draft, send }
    private enum Retry {
        case load, save(draft: Bool), check(draft: Bool)
        var title: String {
            if case .check = self { return "Volver a consultar" }
            return "Reintentar"
        }
        var isCheck: Bool {
            if case .check = self { return true }
            return false
        }
    }

    private static let maxAttachmentBytes = 25_000_000

    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let activityID: String
    @Binding var busy: Bool
    @Binding var unsaved: Bool
    @State private var delivery = CampusDelivery()
    @State private var text = ""
    /// El texto tal como lo devolvió Eminus, para saber si hay cambios.
    @State private var savedText = ""
    @State private var sent = 0
    @State private var failed = 0
    @State private var selectedFiles: [URL] = []
    @State private var importing = false
    @State private var dropTargeted = false
    @State private var loadState: LoadState = .loading
    /// Lo que se mandó en el último guardado: la verificación compara la entrega leída con esto.
    @State private var pendingCheck: (text: String, files: Int, names: [String])?
    @State private var failure: String?
    @State private var status: String?
    @State private var progressStep: String?
    @State private var activeAction: SaveAction?
    @State private var confirmSend = false
    @State private var width: CGFloat = 0
    @FocusState private var editingText: Bool
    /// Lo que repite «Reintentar» tras un error.
    @State private var retry: Retry? = .load

    var body: some View {
        Group {
            if let activity = store.activitiesByID[activityID] {
                content(activity)
            } else {
                EmptyStateCard(
                    title: "Actividad no disponible",
                    symbol: "doc.text",
                    description: "Ya no aparece en Eminus."
                )
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemGroupedBackground).ignoresSafeArea())
            }
        }
        .navigationTitle("Mi entrega")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .onChange(of: hasChanges, initial: true) { _, changed in unsaved = changed }
        .sensoryFeedback(.success, trigger: sent)
        .sensoryFeedback(.error, trigger: failed)
        .sensoryFeedback(.selection, trigger: selectedFiles.count)
    }

    private var hasChanges: Bool {
        loadState == .loaded && (
            text.trimmingCharacters(in: .whitespacesAndNewlines) != savedText.trimmingCharacters(in: .whitespacesAndNewlines)
            || !selectedFiles.isEmpty
        )
    }

    private func content(_ activity: Activity) -> some View {
        let now = Date.now
        let notOpenedYet = activity.startsAt.map { $0 > now } ?? false
        let open = (!activity.hasDeadline || activity.deadline > now) && !notOpenedYet
        let course = store.coursesByID[activity.courseID]
        let deliveryStatus = ActivityDeliveryStatus(activity: activity, delivery: loadState == .loaded ? delivery : nil, now: now)
        let accent = course?.tint ?? .accentColor
        let totalAttachmentCount = delivery.files.count + selectedFiles.count

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard(activity, course: course, status: deliveryStatus, now: now)

                switch loadState {
                case .loading:
                    Card {
                        LoadingPlaceholder(title: "Consultando entrega", style: .instructions)
                    }
                case .failed:
                    EmptyStateCard(
                        title: "No pudimos consultar tu entrega",
                        symbol: "wifi.exclamationmark",
                        description: failure ?? "Revisa tu conexión e inténtalo de nuevo.",
                        color: .orange,
                        actionTitle: "Reintentar",
                        actionSymbol: "arrow.clockwise"
                    ) {
                        Task { await load() }
                    }
                    .accessibilityIdentifier("native-delivery-failure")
                case .loaded:
                    if !open {
                        StatusBanner(
                            kind: .warning,
                            title: notOpenedYet ? "La entrega aún no abre" : "La entrega está cerrada",
                            detail: notOpenedYet
                                ? activity.startsAt.map { "Abre el " + DueFormat.full($0) + "." }
                                : (activity.hasDeadline ? "El plazo terminó el " + DueFormat.full(activity.deadline) + "." : nil),
                            symbol: notOpenedYet ? "clock.fill" : "lock.fill"
                        )
                    }
                    if store.isSample {
                        StatusBanner(
                            kind: .info,
                            title: "Modo de ejemplo",
                            detail: "En el modo de ejemplo no se guardan ni envían entregas.",
                            symbol: "info.circle.fill"
                        )
                    }

                    if !delivery.feedback.isEmpty || delivery.grade != nil {
                        reviewCard(activity)
                    }

                    editorCard(activity, open: open, accent: accent)

                    if !delivery.files.isEmpty {
                        savedFilesCard(activity, accent: accent)
                    }

                    attachmentsCard(open: open, accent: accent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
            .readableWidth(760)
        }
        .measureWidth($width)
        .background { AmbientBackground(color: accent) }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") { editingText = false }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if loadState == .loaded {
                bottomBar(activity, open: open, accent: accent)
            }
        }
        .confirmationDialog(
            activity.submitted ? "¿Actualizar en Eminus?" : "¿Enviar a Eminus?",
            isPresented: $confirmSend,
            titleVisibility: .visible
        ) {
            Button(activity.submitted ? "Actualizar en Eminus" : "Enviar a Eminus") {
                Task { await save(activity, draft: false) }
            }
            .accessibilityIdentifier("native-delivery-confirm")
        } message: {
            let filesSummary = totalAttachmentCount == 0
                ? "Sin archivos adjuntos"
                : totalAttachmentCount == 1 ? "1 archivo adjunto" : "\(totalAttachmentCount) archivos adjuntos"
            Text("\(activity.title) · \(filesSummary). Después de enviar, la app consulta tu entrega para verificarla.")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): addFiles(urls)
            case .failure(let error): retry = nil; status = nil; failure = error.localizedDescription; failed += 1
            }
        }
    }

    // MARK: secciones

    private func headerCard(_ activity: Activity, course: Course?, status: ActivityDeliveryStatus, now: Date) -> some View {
        Card(tint: course?.tint) {
            VStack(alignment: .leading, spacing: 12) {
                if let course {
                    HStack(spacing: 10) {
                        CourseBadge(course: course, size: 32)
                        Text(course.displayTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Text(activity.title)
                    .displayFont(.title2)
                    .fixedSize(horizontal: false, vertical: true)
                let chipsLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 8))
                chipsLayout {
                    StatusChip(status: status)
                    DueChip(activity: activity, now: now)
                    if hasChanges {
                        InfoPill(text: "Sin guardar", symbol: "pencil", color: .orange)
                    }
                }
            }
        }
    }

    private func editorCard(_ activity: Activity, open: Bool, accent: Color) -> some View {
        let editorShape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
        let editable = open && !store.isSample && !busy
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconBadge(symbol: open ? "text.alignleft" : "lock.fill", color: open ? accent : .secondary, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Texto de entrega").font(.headline)
                        Text(open ? "Puedes guardar un borrador antes de enviar."
                             : notOpenedYet(activity) ? "Solo lectura hasta que abra la entrega." : "Solo lectura porque la entrega está cerrada.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text)
                        .frame(minHeight: 190)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .focused($editingText)
                        .accessibilityLabel("Texto de entrega")
                        .disabled(!editable)
                    if text.isEmpty {
                        Text(open ? "Escribe tu respuesta o comentarios para el docente…" : "Sin texto registrado.")
                            .font(.body)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
                .background(Color(.tertiarySystemGroupedBackground), in: editorShape)
                .overlay {
                    editorShape.strokeBorder(
                        editingText ? accent.opacity(0.6) : Color.primary.opacity(0.08),
                        lineWidth: editingText ? 1.5 : 1
                    )
                }
                .opacity(open ? 1 : 0.65)
            }
        }
    }

    private func savedFilesCard(_ activity: Activity, accent: Color) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconBadge(symbol: "checkmark.circle.fill", color: .green, size: 32)
                    Text("Archivos guardados").font(.headline)
                    Spacer(minLength: 0)
                    InfoPill(text: "\(delivery.files.count)", color: .green)
                }
                NativeFiles(files: delivery.files, archiveTitle: "Entrega - \(activity.title)")
            }
        }
    }

    private func attachmentsCard(open: Bool, accent: Color) -> some View {
        let dropShape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
        let editable = open && !store.isSample && !busy
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconBadge(symbol: "paperclip", color: open ? accent : .secondary, size: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Adjuntar archivos").font(.headline)
                        Text(AppDevice.isPad && open && !store.isSample
                             ? "Hasta 25 MB por archivo · Arrastra desde Archivos o Safari."
                             : "Hasta 25 MB por archivo")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if !selectedFiles.isEmpty {
                        InfoPill(text: "\(selectedFiles.count) por subir", color: accent)
                    }
                }

                if !selectedFiles.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(selectedFiles, id: \.self) { file in
                            FileCardRow(
                                name: file.lastPathComponent,
                                subtitle: attachmentSubtitle(for: file)
                            ) {
                                Button {
                                    withAnimation(.snappy) { selectedFiles.removeAll { $0 == file } }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 44, height: 44)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .hoverEffect(.highlight)
                                .accessibilityLabel("Quitar \(file.lastPathComponent)")
                                .disabled(busy)
                            }
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        }
                    }
                }

                Button {
                    importing = true
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: dropTargeted ? "arrow.down.doc.fill" : "plus.circle.fill")
                            .font(.title3)
                        Text(dropTargeted ? "Suelta aquí para adjuntar" : open ? "Elegir archivos" : closedLabel)
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(editable ? accent : .secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.vertical, 6)
                    .background(
                        (dropTargeted ? accent.opacity(0.16) : (editable ? accent.opacity(0.08) : Color.secondary.opacity(0.08))),
                        in: dropShape
                    )
                    .overlay {
                        dropShape.strokeBorder(
                            (editable ? accent : Color.secondary).opacity(dropTargeted ? 0.8 : 0.25),
                            style: StrokeStyle(lineWidth: dropTargeted ? 2 : 1, dash: [6, 4])
                        )
                    }
                }
                .buttonStyle(CardPressStyle())
                .hoverEffect(.highlight)
                .disabled(!editable)
            }
        }
        .opacity(open ? 1 : 0.65)
        .dropDestination(for: DroppedAttachment.self) { items, _ in
            guard editable else { return false }
            return addFiles(items.map(\.url))
        } isTargeted: { targeted in
            withAnimation(.snappy) { dropTargeted = targeted }
        }
    }

    private func reviewCard(_ activity: Activity) -> some View {
        let gradeColor: Color = {
            guard let grade = delivery.grade else { return .green }
            let maxScore = (activity.maximumGrade ?? 0) > 0 ? activity.maximumGrade! : 10
            return Grade.color((grade / maxScore) * 10)
        }()
        return Card(tint: gradeColor) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    IconBadge(symbol: "checkmark.seal.fill", color: gradeColor, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Revisión del docente").font(.headline)
                        if let grade = delivery.grade {
                            Text("Calificación: " + Grade.text(grade, of: activity.maximumGrade))
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(gradeColor)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if !EminusText.plain(delivery.feedback).isEmpty {
                    Divider()
                    NativeRichText(html: delivery.feedback)
                        .font(.body)
                        .lineSpacing(4)
                }
            }
        }
    }

    private func bottomBar(_ activity: Activity, open: Bool, accent: Color) -> some View {
        let stackButtons = dynamicTypeSize.isAccessibilitySize || (width > 0 && width < 380)
        let actionsLayout = stackButtons
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))

        return VStack(spacing: 10) {
            if let failure {
                StatusBanner(
                    kind: retry?.isCheck == true ? .warning : .error,
                    title: status ?? "No se pudo completar",
                    detail: failure,
                    actionTitle: retry?.title,
                    actionSymbol: "arrow.clockwise",
                    actionDisabled: busy
                ) {
                    if let retry { Task { await again(activity, retry) } }
                }
                .accessibilityIdentifier("native-delivery-failure")
            } else if let status {
                StatusBanner(
                    kind: .success,
                    title: status,
                    symbol: "checkmark.circle.fill"
                )
                .accessibilityIdentifier("native-delivery-status")
            }

            actionsLayout {
                Button {
                    Task { await save(activity, draft: true) }
                } label: {
                    HStack(spacing: 8) {
                        if busy && activeAction == .draft {
                            ProgressView().controlSize(.small)
                            Text(progressStep ?? "Guardando borrador…")
                        } else {
                            Label("Guardar borrador", systemImage: "square.and.arrow.down")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .hoverEffect(.highlight)
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!canSave || !open)
                .accessibilityIdentifier("native-delivery-draft")

                Button {
                    confirmSend = true
                } label: {
                    HStack(spacing: 8) {
                        if busy && activeAction == .send {
                            ProgressView().tint(.white).controlSize(.small)
                            Text(progressStep ?? "Confirmando entrega…")
                        } else {
                            Label(activity.submitted ? "Actualizar entrega" : "Enviar", systemImage: "paperplane.fill")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .tint(accent)
                .hoverEffect(.lift)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!canSave || !open)
                .accessibilityIdentifier("native-delivery-send")
            }
        }
        .animation(.snappy, value: failure)
        .animation(.snappy, value: status)
        .animation(.snappy, value: progressStep)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .readableWidth(760)
        .background(.ultraThinMaterial)
    }

    // MARK: archivos locales

    @discardableResult
    private func addFiles(_ urls: [URL]) -> Bool {
        var added = false
        var rejected: [String] = []
        for url in urls {
            guard !selectedFiles.contains(url) else { continue }
            if let size = fileSizeBytes(url), size > Self.maxAttachmentBytes {
                rejected.append(url.lastPathComponent)
            } else {
                withAnimation(.snappy) { selectedFiles.append(url) }
                added = true
            }
        }
        if !rejected.isEmpty {
            retry = nil
            status = nil
            failed += 1
            failure = rejected.count == 1
                ? "«\(rejected[0])» supera el límite de 25 MB."
                : "\(rejected.count) archivos superan el límite de 25 MB."
        }
        return added
    }

    private func fileSizeBytes(_ url: URL) -> Int? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
    }

    private func attachmentSubtitle(for url: URL) -> String {
        let ext = url.pathExtension.uppercased()
        let kind = ext.isEmpty ? FileIcon.kind(url.lastPathComponent) : ext
        if let bytes = fileSizeBytes(url), bytes > 0 {
            let formatted = Self.byteFormatter.string(fromByteCount: Int64(bytes))
            return "\(kind) · \(formatted)"
        }
        return "\(kind) · Por subir"
    }

    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB]
        formatter.countStyle = .file
        return formatter
    }()

    // MARK: acciones y red

    private func again(_ activity: Activity, _ retry: Retry) async {
        switch retry {
        case .load:
            failure = nil
            await load()
        case .save(let draft):
            await save(activity, draft: draft)
        case .check(let draft):
            busy = true
            activeAction = draft ? .draft : .send
            progressStep = "Verificando entrega…"
            failure = nil
            defer { busy = false; activeAction = nil; progressStep = nil }
            await verifyAfterSave(activity, draft: draft)
        }
    }

    private var canSave: Bool {
        loadState == .loaded && !busy && !store.isSample && (
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !selectedFiles.isEmpty
            || !delivery.files.isEmpty
        )
    }

    private func load() async {
        guard let activity = store.activitiesByID[activityID] else { loadState = .failed; return }
        if loadState != .loaded { loadState = .loading }
        retry = .load
        // Borrar todo el texto también cuenta como edición local.
        let hadLocalEdits = text != savedText

        guard !store.isSample else {
            let sample = "Texto y archivos de la entrega de ejemplo."
            if !hadLocalEdits { text = sample }
            savedText = sample
            loadState = .loaded
            return
        }
        guard let token = session.token else {
            status = nil
            failure = EminusError.signedOut.localizedDescription
            if loadState != .loaded { loadState = .failed }
            return
        }
        do {
            let fetched = try await EminusAPI().delivery(for: activity, token: token)
            delivery = fetched
            let remoteText = EminusText.plain(fetched.text)
            if !hadLocalEdits { text = remoteText }
            savedText = remoteText
            failure = nil
            loadState = .loaded
        } catch is CancellationError {
        } catch {
            status = nil
            failure = error.localizedDescription
            if loadState != .loaded { loadState = .failed }
        }
    }

    private func notOpenedYet(_ activity: Activity, now: Date = .now) -> Bool {
        activity.startsAt.map { $0 > now } ?? false
    }

    private var closedLabel: String {
        guard let activity = store.activitiesByID[activityID] else { return "Entrega cerrada" }
        return notOpenedYet(activity) ? "Entrega aún no abierta" : "Entrega cerrada"
    }

    private func save(_ activity: Activity, draft: Bool) async {
        guard canSave, let token = session.token else { return }
        // El plazo pudo terminar con el diálogo abierto: se vuelve a comprobar al guardar.
        let current = store.activitiesByID[activityID] ?? activity
        let now = Date.now
        guard (!current.hasDeadline || current.deadline > now) && !notOpenedYet(current, now: now) else {
            retry = nil
            status = nil
            failure = notOpenedYet(current, now: now) ? "La entrega aún no abre." : "El plazo terminó. Ya no se puede guardar en Eminus."
            failed += 1
            return
        }
        busy = true
        activeAction = draft ? .draft : .send
        failure = nil
        status = nil
        progressStep = draft ? "Guardando borrador…" : (!selectedFiles.isEmpty ? "Guardando borrador…" : "Confirmando entrega…")
        defer {
            busy = false
            activeAction = nil
            progressStep = nil
        }

        let api = EminusAPI()
        do {
            let html = EminusAPI.html(text)
            // Con archivos se guarda primero un borrador. Solo se entrega tras adjuntarlos todos.
            let filesToUpload = selectedFiles
            let hadFiles = !filesToUpload.isEmpty
            pendingCheck = (text, delivery.files.count + filesToUpload.count, filesToUpload.map(\.lastPathComponent))
            delivery.id = try await api.saveDelivery(delivery, activity: activity, text: html,
                                                     draft: draft || hadFiles, token: token)
            for (index, file) in filesToUpload.enumerated() {
                progressStep = filesToUpload.count == 1
                    ? "Subiendo archivo…"
                    : "Subiendo archivo \(index + 1) de \(filesToUpload.count)…"
                try await api.upload(file, delivery: delivery, activity: activity, token: token)
                selectedFiles.removeAll { $0 == file }
            }
            if !draft && hadFiles {
                progressStep = "Confirmando entrega…"
                delivery.id = try await api.saveDelivery(delivery, activity: activity, text: html, draft: false, token: token)
            }
            status = "Eminus aceptó los cambios."
            progressStep = "Verificando entrega…"
            await verifyAfterSave(activity, draft: draft)
        } catch {
            retry = .save(draft: draft)
            failed += 1
            failure = delivery.id != "0" && !selectedFiles.isEmpty
                ? "Se guardó el texto como borrador, pero faltan archivos por adjuntar. \(error.localizedDescription)"
                : error.localizedDescription
        }
    }

    private func verifyAfterSave(_ activity: Activity, draft: Bool) async {
        let expected = pendingCheck
        func unverified(_ message: String) {
            retry = .check(draft: draft)
            status = "Eminus aceptó los cambios."
            failure = message
            failed += 1
        }
        guard let token = session.token else { unverified("No pudimos verificarla."); return }
        let updatedBefore = store.lastUpdated
        await refreshCampus(store, session, force: true)
        // Solo cuenta una actualización terminada ahora (`lastUpdated` avanza) que trajo las actividades
        // de este curso. Un fallo en otro curso no importa; un fallo general no avanza la fecha.
        let refreshed = !store.needsLogin && store.lastUpdated != updatedBefore
            && store.refreshedCourseIDs.contains(activity.courseID)
        do {
            let verified = try await EminusAPI().delivery(for: activity, token: token)
            let remoteText = EminusText.plain(verified.text)
            // Cada archivo subido debe aparecer por nombre, tantas veces como se subió.
            var remoteNames: [String: Int] = [:]
            for file in verified.files { remoteNames[Self.uploadName(file.name), default: 0] += 1 }
            let matches = expected.map { check in
                var needed: [String: Int] = [:]
                for name in check.names { needed[Self.uploadName(name), default: 0] += 1 }
                return Self.normalized(remoteText) == Self.normalized(EminusText.plain(EminusAPI.html(check.text)))
                    && verified.files.count >= check.files
                    && needed.allSatisfy { remoteNames[$0.key, default: 0] >= $0.value }
            } ?? true
            guard matches else {
                // Se conserva en el editor lo que se mandó: Eminus aún devuelve otra versión.
                unverified("Eminus todavía no muestra tus cambios. Vuelve a consultar en unos minutos.")
                return
            }
            // Lo que la persona escribió después del intento no se pisa.
            let editedSince = expected.map { text != $0.text } ?? false
            delivery = verified
            savedText = remoteText
            if !editedSince { text = remoteText }
            if draft {
                status = "Borrador verificado."
            } else if !refreshed {
                unverified("No pudimos verificarla.")
                return
            } else if store.activitiesByID[activityID]?.submitted != true {
                unverified("Todavía no aparece como entregada. Vuelve a consultar en unos minutos.")
                return
            } else {
                status = "Entrega verificada."
            }
            failure = nil
            pendingCheck = nil
            sent += 1
        } catch is CancellationError {
        } catch {
            unverified("No pudimos verificarla.")
        }
    }

    /// El nombre tal como lo manda `upload` (comillas y saltos pasan a «_»), sin distinguir mayúsculas.
    private static func uploadName(_ name: String) -> String {
        name.replacingOccurrences(of: "\"", with: "_").replacingOccurrences(of: "\r", with: "_")
            .replacingOccurrences(of: "\n", with: "_").lowercased()
    }

    private static func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

private struct DroppedAttachment: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .item) { received in
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("eminus-drops", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent(received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: destination)
            return Self(url: destination)
        }
    }
}
