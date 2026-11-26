import SwiftUI

struct ActivityDetailView: View {
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let activityID: String
    var embedded = false
    @State private var content: ActivityContent?
    @State private var delivery: CampusDelivery?
    @State private var failure: String?
    @State private var showCalendar = false

    var body: some View {
        if let activity = store.activitiesByID[activityID] {
            TimelineView(.everyMinute) { context in
                detail(activity, course: store.coursesByID[activity.courseID], now: context.date)
            }
        } else if store.isLoadingInitialActivities {
            ScrollView {
                LoadingPlaceholder(title: "Buscando actividad", style: .instructions)
                    .padding(16)
                    .readableWidth(760)
            }
            .background { if !embedded { Color(.systemGroupedBackground).ignoresSafeArea() } }
        } else {
            EmptyStateCard(
                title: "Actividad no disponible",
                symbol: "checklist",
                description: "Ya no aparece en Eminus."
            )
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { if !embedded { Color(.systemGroupedBackground).ignoresSafeArea() } }
        }
    }

    private func detail(_ activity: Activity, course: Course?, now: Date) -> some View {
        let status = ActivityDeliveryStatus(activity: activity, delivery: delivery, now: now)
        let externalLinks = content.map { NativeRichText.links(in: $0.description) } ?? []
        let effectiveGrade = activity.grade ?? delivery?.grade
        let feedbackPlain = EminusText.plain(delivery?.feedback ?? "")
        let savedFiles = delivery?.files ?? []
        let hasDeliveryDetails = effectiveGrade != nil || !feedbackPlain.isEmpty || status == .draft || !savedFiles.isEmpty
        let prioritizeDelivery = effectiveGrade != nil || !feedbackPlain.isEmpty

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(activity, course: course, status: status, now: now)

                if hasDeliveryDetails, prioritizeDelivery {
                    deliveryStatusCard(activity, course: course, status: status, now: now)
                }

                instructionsCard(activity, course: course)

                if !externalLinks.isEmpty {
                    linksSection(externalLinks, course: course)
                }

                attachmentsCard(activity, course: course)

                if hasDeliveryDetails, !prioritizeDelivery {
                    deliveryStatusCard(activity, course: course, status: status, now: now)
                }

                scheduleCard(activity, course: course, now: now)

                actions(activity)
            }
            .padding(.horizontal, 16)
            .padding(.top, embedded ? 14 : 8)
            .padding(.bottom, 28)
            .readableWidth(760)
        }
        .background {
            if !embedded {
                AmbientBackground(color: course?.tint ?? .accentColor)
            }
        }
        .navigationTitle(embedded ? "" : "Actividad")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await reload(activity) }
        .safeAreaInset(edge: .bottom) {
            bottomDeliveryBar(activity, course: course, status: status, now: now)
        }
        .focusedSceneValue(\.focusedActivity, FocusedActivityActions(
            activity: activity,
            isReady: store.isReady(activity),
            isArchived: store.isArchived(activity),
            toggleReady: { toggleReady(activity) },
            toggleArchived: { toggleArchived(activity) },
            openDelivery: { CampusNavigation.delivery(activity, store: store, session: session) }
        ))
        .task(id: activity.id) { await load(activity) }
        .sensoryFeedback(trigger: store.isReady(activity)) { _, ready in ready ? .success : .selection }
        .sensoryFeedback(.selection, trigger: store.isArchived(activity))
        .sheet(isPresented: $showCalendar) {
            DeliveryCalendarEditor(activity: activity, course: course?.displayTitle ?? "Eminus",
                                   account: GlassAgenda.accountKey(store.account))
                .ignoresSafeArea()
        }
        .toolbar {
            if !embedded {
                ToolbarItem(placement: .topBarTrailing) {
                    shareMenu(activity, course: course)
                }
            }
        }
    }

    @ViewBuilder
    private func bottomDeliveryBar(_ activity: Activity, course: Course?, status: ActivityDeliveryStatus, now: Date) -> some View {
        let window = DeliveryWindow(activity, status: status, now: now)
        VStack(spacing: 6) {
            if let note = window.note {
                Text(note)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .glassEffect(.regular, in: Capsule())
            }
            if window.isProminent {
                Button {
                    CampusNavigation.delivery(activity, store: store, session: session)
                } label: {
                    Label(window.title, systemImage: window.symbol)
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.glassProminent)
                .tint(course?.tint ?? .accentColor)
                .controlSize(.large)
                .hoverEffect(.lift)
                .accessibilityIdentifier("open-eminus-delivery")
            } else if window.showsSecondaryButton {
                Button {
                    CampusNavigation.delivery(activity, store: store, session: session)
                } label: {
                    Label(window.title, systemImage: window.symbol)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .hoverEffect(.highlight)
                .accessibilityIdentifier("open-eminus-delivery")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .readableWidth(760)
    }

    private func toggleReady(_ activity: Activity) {
        let willBeReady = !store.isReady(activity)
        let before = store.marks(activity)
        withAnimation(.snappy) { store.toggleReady(activity) }
        let after = store.marks(activity)
        if willBeReady {
            store.showNotice(
                "Movida a Listas. Se pausaron sus recordatorios.",
                kind: .success,
                actionTitle: "Deshacer"
            ) {
                withAnimation(.snappy) { store.restore(before, for: activity, ifStill: after) }
            }
        }
    }

    private func toggleArchived(_ activity: Activity) {
        let willArchive = !store.isArchived(activity)
        let before = store.marks(activity)
        withAnimation(.snappy) { store.toggleArchived(activity) }
        let after = store.marks(activity)
        if willArchive {
            store.showNotice(
                "Actividad archivada.",
                kind: .info,
                actionTitle: "Deshacer"
            ) {
                withAnimation(.snappy) { store.restore(before, for: activity, ifStill: after) }
            }
        } else {
            store.showNotice("Actividad devuelta a tu agenda.", kind: .info)
        }
    }

    private func shareMenu(_ activity: Activity, course: Course?) -> some View {
        Menu("Compartir actividad", systemImage: "square.and.arrow.up") {
            ShareLink(item: shareText(activity, course: course)) {
                Label("Compartir fecha e instrucciones", systemImage: "square.and.arrow.up")
            }
            Button("Copiar resumen", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = shareText(activity, course: course)
                store.showNotice("Actividad copiada al portapapeles.", kind: .success)
            }
            if activity.hasDeadline {
                Button("Añadir a Calendario", systemImage: "calendar.badge.plus") { showCalendar = true }
                    .accessibilityIdentifier("add-to-calendar")
            }
        }
        .hoverEffect(.highlight)
        .accessibilityIdentifier("share-activity")
    }

    private func shareText(_ activity: Activity, course: Course?) -> String {
        let text = content.map { EminusText.plain($0.description) }
        return ActivityShare.summary(activity, course: course, instructions: text)
    }

    // MARK: encabezado

    private func header(_ activity: Activity, course: Course?, status: ActivityDeliveryStatus, now: Date) -> some View {
        let effectiveGrade = activity.grade ?? delivery?.grade
        let accessible = dynamicTypeSize.isAccessibilitySize

        return HeroCard(course: course, fallbackSymbol: "checklist") { theme in
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 10) {
                    if let course {
                        NavigationLink(value: Route.course(course.id)) {
                            HStack(spacing: 8) {
                                if !accessible {
                                    Image(systemName: course.symbol)
                                        .font(.subheadline.weight(.semibold))
                                        .frame(width: 30, height: 30)
                                        .background(theme.subtlePillBackground,
                                                    in: RoundedRectangle(cornerRadius: cardStyle.emblemRadius(for: 30), style: .continuous))
                                        .accessibilityHidden(true)
                                }
                                Text(course.displayTitle)
                                    .font(.subheadline.weight(.semibold))
                                    .multilineTextAlignment(.leading)
                                    .lineLimit(accessible ? 2 : 1)
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.bold))
                                    .opacity(0.8)
                            }
                            .padding(.vertical, 5)
                            .padding(.leading, accessible ? 10 : 6)
                            .padding(.trailing, 10)
                            .background(theme.pillBackground, in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(CardPressStyle())
                        .hoverEffect(.highlight)
                        .accessibilityLabel("Abrir curso \(course.displayTitle)")
                    }
                    Spacer(minLength: 0)
                    if embedded {
                        shareMenu(activity, course: course)
                            .labelStyle(.iconOnly)
                            .foregroundStyle(theme.foreground)
                            .frame(width: 44, height: 44)
                            .background(theme.pillBackground, in: Circle())
                    }
                }

                Text(activity.title)
                    .displayFont(.title)
                    .fixedSize(horizontal: false, vertical: true)

                headerBadges(activity, status: status, theme: theme)

                headerFooterStrip(activity, grade: effectiveGrade, now: now, theme: theme)
            }
        }
        .draggable(shareText(activity, course: course))
    }

    private func headerBadges(_ activity: Activity, status: ActivityDeliveryStatus, theme: HeroCardTheme) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { statusPills(activity, status: status, theme: theme) }
            VStack(alignment: .leading, spacing: 6) { statusPills(activity, status: status, theme: theme) }
        }
    }

    @ViewBuilder private func statusPills(_ activity: Activity, status: ActivityDeliveryStatus, theme: HeroCardTheme) -> some View {
        Label(status.title, systemImage: status.symbol)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(theme.subtlePillBackground, in: Capsule())
        if store.isReady(activity), !activity.submitted {
            Label("Lista para enviar", systemImage: "checkmark.circle")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(theme.subtlePillBackground, in: Capsule())
        }
        if store.isArchived(activity) {
            Label("Archivada", systemImage: "archivebox.fill")
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(theme.pillBackground, in: Capsule())
        }
    }

    private func headerFooterStrip(_ activity: Activity, grade: Double?, now: Date, theme: HeroCardTheme) -> some View {
        let countdownText: String = {
            // La nota ya está en la tarjeta de entrega: aquí basta la fecha de entrega.
            if activity.submitted || grade != nil {
                return activity.submittedAt.map { "Entregada el " + DueFormat.compact($0) } ?? "Entrega registrada"
            }
            if !activity.hasDeadline {
                return "Sin fecha límite"
            }
            if activity.deadline > now {
                return DueFormat.remaining(until: activity.deadline, now: now)
            }
            return "El plazo terminó"
        }()

        let trailingText: String? = {
            if grade != nil {
                return activity.hasDeadline ? DueFormat.compact(activity.deadline) : nil
            }
            guard activity.hasDeadline else { return nil }
            return DueFormat.chip(activity, now: now)
        }()

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                Label(countdownText, systemImage: grade != nil ? "star.fill" : activity.submitted ? "checkmark.seal.fill" : "clock.fill")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                Spacer(minLength: 8)
                if let trailingText {
                    Text(trailingText)
                        .font(.footnote.weight(.medium))
                        .opacity(0.9)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Label(countdownText, systemImage: grade != nil ? "star.fill" : activity.submitted ? "checkmark.seal.fill" : "clock.fill")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                if let trailingText {
                    Text(trailingText)
                        .font(.footnote.weight(.medium))
                        .opacity(0.9)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(theme.pillBackground,
                    in: RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous))
    }

    // MARK: estado de entrega y retroalimentación

    private func deliveryStatusCard(_ activity: Activity, course: Course?, status: ActivityDeliveryStatus, now: Date) -> some View {
        let effectiveGrade = activity.grade ?? delivery?.grade
        let feedbackHTML = delivery?.feedback.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let feedbackPlain = EminusText.plain(feedbackHTML)
        let savedFiles = delivery?.files ?? []
        let accessible = dynamicTypeSize.isAccessibilitySize

        return Card(tint: status.color) {
            VStack(alignment: .leading, spacing: 14) {
                let topLayout = accessible
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 12))

                topLayout {
                    if let grade = effectiveGrade {
                        let maxScore = (activity.maximumGrade ?? 0) > 0 ? activity.maximumGrade! : 10
                        let fraction = min(max(grade / maxScore, 0), 1)
                        let gradeColor = Grade.color(fraction * 10)
                        if !accessible {
                            ZStack {
                                ProgressRing(progress: fraction, color: gradeColor, lineWidth: 6)
                                Text(grade.formatted(.number.precision(.fractionLength(0...1))))
                                    .font(.headline.bold().monospacedDigit())
                                    .foregroundStyle(gradeColor)
                            }
                            .frame(width: 54, height: 54)
                            .accessibilityHidden(true)
                        }
                    } else {
                        IconBadge(symbol: status.symbol, color: status.color, size: 42)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        if effectiveGrade != nil {
                            Text("Calificación")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                        }
                        Text(deliveryHeadline(status: status, grade: effectiveGrade, maximum: activity.maximumGrade))
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(deliverySummary(activity: activity, status: status, savedFilesCount: savedFiles.count, now: now))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !accessible { Spacer(minLength: 0) }
                }

                if !feedbackPlain.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Retroalimentación del docente", systemImage: "text.bubble.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(status.color)
                        NativeRichText(html: feedbackHTML)
                            .font(.body)
                            .lineSpacing(4)
                    }
                }

                if !savedFiles.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Label(savedFiles.count == 1 ? "1 archivo en tu entrega" : "\(savedFiles.count) archivos en tu entrega",
                              systemImage: "paperclip")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        NativeFiles(files: savedFiles, archiveTitle: "Entrega - \(activity.title)")
                    }
                }
            }
        }
    }

    private func deliveryHeadline(status: ActivityDeliveryStatus, grade: Double?, maximum: Double?) -> String {
        if let grade {
            let maxVal = maximum ?? 10
            if maximum == nil || maxVal == 10 {
                return Grade.text(grade, of: maximum) + " de 10"
            }
            return Grade.text(grade, of: maximum) + (maxVal == 1 ? " punto" : " puntos")
        }
        switch status {
        case .notSubmitted: return "Entrega pendiente"
        case .draft: return "Tienes un borrador guardado"
        case .submitted: return "Entrega enviada"
        case .graded: return "Actividad calificada"
        case .overdue: return "Entrega vencida"
        }
    }

    private func deliverySummary(activity: Activity, status: ActivityDeliveryStatus, savedFilesCount: Int, now: Date) -> String {
        switch status {
        case .graded:
            if let reviewed = activity.reviewedAt {
                return "Revisada el " + DueFormat.compact(reviewed) + "."
            }
            if let submittedAt = activity.submittedAt {
                return "Entregada el " + DueFormat.compact(submittedAt) + "."
            }
            return "Tu docente registró esta calificación en Eminus."
        case .submitted:
            if let submittedAt = activity.submittedAt {
                return "Registrada el " + DueFormat.compact(submittedAt) + ". En espera de calificación."
            }
            return "Registrada en Eminus. Aún sin calificación."
        case .draft:
            return savedFilesCount > 0
                ? "Falta enviar tu borrador con \(savedFilesCount) \(savedFilesCount == 1 ? "archivo" : "archivos")."
                : "Solo está guardada como borrador. Envía antes de la fecha límite."
        case .overdue:
            return "El plazo de entrega terminó. Puedes consultar tu borrador."
        case .notSubmitted:
            if let start = activity.startsAt, start > now {
                return "Abre el " + DueFormat.full(start) + "."
            }
            return "Aún no has enviado esta actividad en Eminus."
        }
    }

    // MARK: fechas y puntos

    private func scheduleCard(_ activity: Activity, course: Course?, now: Date) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconBadge(symbol: "calendar.badge.clock", color: course?.tint ?? .accentColor, size: 32)
                    Text("Fechas y valor")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }

                InfoLine(
                    symbol: "calendar",
                    title: "Fecha límite",
                    value: activity.hasDeadline ? DueFormat.full(activity.deadline) : "Sin fecha límite",
                    color: (activity.hasDeadline && !activity.submitted && activity.deadline < now) ? .red : .primary
                )

                if let start = activity.startsAt {
                    InfoLine(symbol: "play.circle", title: "Disponible desde", value: DueFormat.full(start))
                }
                if let submittedAt = activity.submittedAt {
                    InfoLine(symbol: "paperplane.fill", title: "Entregada el", value: DueFormat.full(submittedAt), color: .green)
                }
                if let reviewedAt = activity.reviewedAt {
                    InfoLine(symbol: "checkmark.seal", title: "Revisada el", value: DueFormat.full(reviewedAt))
                }
                if let maximum = activity.maximumGrade, maximum > 0 {
                    let unit = maximum == 1 ? "punto" : "puntos"
                    InfoLine(symbol: "star", title: "Valor", value: Grade.text(maximum, of: nil) + " " + unit)
                }
            }
        }
    }

    // MARK: instrucciones

    private func instructionsCard(_ activity: Activity, course: Course?) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    IconBadge(symbol: "text.alignleft", color: course?.tint ?? .accentColor, size: 32)
                    Text("Instrucciones")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                if let content {
                    let text = EminusText.plain(content.description)
                    if text.isEmpty {
                        Text("La actividad no tiene instrucciones escritas.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        NativeRichText(html: content.description, showsLinkCards: false)
                            .font(.body)
                            .lineSpacing(5)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if let failure {
                    StatusBanner(
                        kind: .warning,
                        title: "No pudimos cargar las instrucciones",
                        detail: failure,
                        actionTitle: "Reintentar",
                        actionSymbol: "arrow.clockwise"
                    ) {
                        Task { await load(activity) }
                    }
                } else {
                    LoadingPlaceholder(title: "Cargando instrucciones", style: .instructions)
                }
            }
        }
    }

    // MARK: enlaces externos

    private func linksSection(_ links: [RichLink], course: Course?) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconBadge(symbol: "link", color: course?.tint ?? .accentColor, size: 32)
                    Text("Enlaces")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    InfoPill(text: "\(links.count)", color: course?.tint ?? .accentColor)
                }
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(links, id: \.url) { link in
                        LinkCard(url: link.url, title: link.title)
                    }
                }
            }
        }
    }

    // MARK: archivos de apoyo

    @ViewBuilder private func attachmentsCard(_ activity: Activity, course: Course?) -> some View {
        if let content, !content.files.isEmpty || !content.attachments.isEmpty {
            let count = content.attachments.isEmpty ? content.files.count : content.attachments.count
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        IconBadge(symbol: "paperclip", color: course?.tint ?? .accentColor, size: 32)
                        Text("Archivos de apoyo")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        InfoPill(text: "\(count)", color: course?.tint ?? .accentColor)
                    }
                    if !content.attachments.isEmpty {
                        NativeFiles(files: content.attachments, archiveTitle: activity.title)
                    } else {
                        VStack(spacing: 8) {
                            ForEach(content.files, id: \.self) { name in
                                FileCardRow(name: name)
                            }
                            if store.isSample {
                                Text("Las descargas no están disponibles en el modo de ejemplo.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: acciones locales

    private func actions(_ activity: Activity) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            if !activity.submitted {
                Button {
                    toggleReady(activity)
                } label: {
                    Label(store.isReady(activity) ? "Quitar de listas" : "Marcar lista para enviar",
                          systemImage: store.isReady(activity) ? "circle" : "checkmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .hoverEffect(.highlight)
                .accessibilityIdentifier("toggle-ready")
            }
            Button {
                toggleArchived(activity)
            } label: {
                Label(store.isArchived(activity) ? "Desarchivar" : "Archivar",
                      systemImage: store.isArchived(activity) ? "tray.and.arrow.up" : "archivebox")
                    .frame(maxWidth: .infinity)
            }
            .hoverEffect(.highlight)
            .accessibilityIdentifier("toggle-archived")
        }
        .buttonStyle(.glass)
        .controlSize(.large)
    }

    // MARK: carga

    private func load(_ activity: Activity) async {
        async let deliveryLoad: CampusDelivery? = fetchDelivery(for: activity)
        if let cached = store.cachedContent(for: activity) {
            content = cached
        } else {
            failure = nil
            do { content = try await store.content(for: activity, token: session.token) }
            catch is CancellationError {}
            catch { failure = error.localizedDescription }
        }
        if let loadedDelivery = await deliveryLoad {
            withAnimation(.snappy) { delivery = loadedDelivery }
        }
    }

    private func fetchDelivery(for activity: Activity) async -> CampusDelivery? {
        guard !store.isSample, let token = session.token else { return nil }
        return try? await EminusAPI().delivery(for: activity, token: token)
    }

    private func reload(_ activity: Activity) async {
        await refreshCampus(store, session)
        await load(activity)
    }
}

/// Lo que promete el botón de entrega antes de abrir el formulario.
private struct DeliveryWindow {
    let title: String
    let symbol: String
    let note: String?
    let isProminent: Bool
    let showsSecondaryButton: Bool

    init(_ activity: Activity, status: ActivityDeliveryStatus, now: Date) {
        let notOpenedYet = activity.startsAt.map { $0 > now } ?? false
        let closed = activity.hasDeadline && activity.deadline < now

        if activity.submitted {
            let noteText: String? = closed ? "El plazo terminó el " + DueFormat.compact(activity.deadline) : nil
            (title, symbol, note, isProminent, showsSecondaryButton) = ("Ver mi entrega", "doc.text.magnifyingglass", noteText, !closed, closed)
        } else if notOpenedYet, let start = activity.startsAt {
            let hasDraft = status == .draft
            (title, symbol, note, isProminent, showsSecondaryButton) = (
                "Ver mi borrador", "doc.text", "Abre el " + DueFormat.full(start), false, hasDraft
            )
        } else if closed {
            let hasDraft = status == .draft
            (title, symbol, note, isProminent, showsSecondaryButton) = (
                "Ver mi borrador", "doc.text", "El plazo terminó el " + DueFormat.compact(activity.deadline), false, hasDraft
            )
        } else if status == .draft {
            (title, symbol, note, isProminent, showsSecondaryButton) = ("Continuar borrador", "square.and.pencil", "Falta enviar la entrega", true, false)
        } else {
            (title, symbol, note, isProminent, showsSecondaryButton) = ("Preparar entrega", "arrow.up.doc.fill", nil, true, false)
        }
    }
}

private struct InfoLine: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let symbol: String
    let title: String
    let value: String
    var color: Color = .primary

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Label(title, systemImage: symbol)
                        .foregroundStyle(color == .primary ? .secondary : color)
                    Text(value)
                        .fontWeight(.medium)
                        .foregroundStyle(color)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: symbol)
                        .foregroundStyle(color == .primary ? .secondary : color)
                        .frame(width: 22)
                    Text(title).foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(value)
                        .fontWeight(.medium)
                        .foregroundStyle(color)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
