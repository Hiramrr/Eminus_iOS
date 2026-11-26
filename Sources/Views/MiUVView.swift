import SwiftUI

/// Panel de MiUV: la credencial y una fila por sección con su resumen. Cada fila abre su pantalla.
struct MiUVView: View {
    @Environment(MiUVStore.self) private var miuv
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var signingIn = false
    @State private var selectedRoute: MiUVRoute = .schedule
    @State private var selectedDay: Int?
    @State private var width: CGFloat = 0

    private var usesSplitLayout: Bool {
        sizeClass == .regular && width >= 800 && !dynamicTypeSize.isAccessibilitySize && miuv.snapshot != nil
    }

    var body: some View {
        // Cada minuto, para que los resúmenes sigan la clase en curso.
        TimelineView(.everyMinute) { context in
            Group {
                if usesSplitLayout, let snapshot = miuv.snapshot {
                    splitContent(snapshot: snapshot, now: context.date)
                } else {
                    compactContent(now: context.date)
                }
            }
            .navigationSubtitle(signingIn ? "" : miuv.updateSubtitle(now: context.date))
        }
        .measureWidth($width)
        .background { AmbientBackground(color: usesSplitLayout ? selectedRoute.color : .teal) }
        .navigationTitle("MiUV")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { MiUVMenu(signingIn: $signingIn) }
        }
        .task { await miuv.refreshIfStale() }
        .sensoryFeedback(.selection, trigger: selectedRoute)
        .sheet(isPresented: $signingIn) { MiUVSignInSheet() }
    }

    private func compactContent(now: Date) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if let snapshot = miuv.snapshot {
                    MiUVStatusBanner { signingIn = true }
                    if let card = snapshot.card { MiUVCardView(card: card) }
                    Card(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(MiUVRoute.allCases) { route in
                                NavigationLink { MiUVDetail(route: route) } label: {
                                    MiUVSectionRow(route: route, summary: route.summary(snapshot, now: now))
                                }
                                .buttonStyle(CardPressStyle())
                                .hoverEffect(.highlight)
                                .accessibilityIdentifier("miuv-row-\(route.rawValue)")
                                if route != MiUVRoute.allCases.last { Divider().padding(.leading, 62) }
                            }
                        }
                    }
                    Text("MiUV indica que estos datos son informativos y no oficiales.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                } else {
                    MiUVEmptyState()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .readableWidth()
        }
        .refreshable { await miuv.refresh() }
    }

    private func splitContent(snapshot: MiUVSnapshot, now: Date) -> some View {
        let sidebarWidth = min(max(width * 0.37, 320), 390)
        return HStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    MiUVStatusBanner { signingIn = true }
                    Card(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(MiUVRoute.allCases) { route in
                                Button {
                                    withAnimation(reduceMotion ? nil : .snappy) { selectedRoute = route }
                                } label: {
                                    MiUVSectionRow(route: route, summary: route.summary(snapshot, now: now),
                                                   selected: selectedRoute == route, showChevron: false)
                                }
                                .buttonStyle(CardPressStyle())
                                .hoverEffect(.highlight)
                                .accessibilityAddTraits(selectedRoute == route ? .isSelected : [])
                                .accessibilityIdentifier("miuv-row-\(route.rawValue)")
                                if route != MiUVRoute.allCases.last { Divider().padding(.leading, 62) }
                            }
                        }
                    }
                    if let card = snapshot.card { MiUVCardView(card: card) }
                    Text("MiUV indica que estos datos son informativos y no oficiales.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .refreshable { await miuv.refresh() }
            .frame(width: sidebarWidth)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    Label(selectedRoute.title, systemImage: selectedRoute.symbol)
                        .displayFont(.title2)
                        .foregroundStyle(selectedRoute.color)
                        .padding(.horizontal, 4)
                        .accessibilityAddTraits(.isHeader)
                    switch selectedRoute {
                    case .schedule: MiUVScheduleView(snapshot: snapshot, now: now, day: $selectedDay)
                    case .grades: MiUVGradesView(periods: snapshot.periods)
                    case .progress:
                        if let progress = snapshot.progress { MiUVProgressView(progress: progress) }
                        else { MiUVEmpty(text: "MiUV no devolvió tu avance de créditos.", symbol: "chart.pie") }
                    case .exams: MiUVExamsView(exams: snapshot.exams, now: now)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .readableWidth(920)
            }
            .refreshable { await miuv.refresh() }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Una sección de MiUV en su propia pantalla.
struct MiUVDetail: View {
    @Environment(MiUVStore.self) private var miuv
    @Environment(\.horizontalSizeClass) private var sizeClass
    let route: MiUVRoute
    /// Día elegido en el horario.
    @State private var day: Int?
    @State private var signingIn = false

    init(route: MiUVRoute, initialDay: Int? = nil) {
        self.route = route
        _day = State(initialValue: initialDay)
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if let snapshot = miuv.snapshot {
                        MiUVStatusBanner { signingIn = true }
                        switch route {
                        case .schedule: MiUVScheduleView(snapshot: snapshot, now: context.date, day: $day)
                        case .grades: MiUVGradesView(periods: snapshot.periods)
                        case .progress:
                            if let progress = snapshot.progress { MiUVProgressView(progress: progress) }
                            else { MiUVEmpty(text: "MiUV no devolvió tu avance de créditos.", symbol: "chart.pie") }
                        case .exams: MiUVExamsView(exams: snapshot.exams, now: context.date)
                        }
                    } else {
                        MiUVEmptyState()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .readableWidth(sizeClass == .regular ? 920 : 720)
            }
            .navigationSubtitle(signingIn ? "" : miuv.updateSubtitle(now: context.date))
        }
        .background { AmbientBackground(color: route.color) }
        .navigationTitle(route.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await miuv.refresh() }
        .task { await miuv.refreshIfStale() }
        .sheet(isPresented: $signingIn) { MiUVSignInSheet() }
    }
}

private extension MiUVStore {
    func updateSubtitle(now: Date) -> String {
        guard let snapshot else { return "" }
        if loading { return "Consultando MiUV…" }
        return "Actualizado \(DueFormat.ago(snapshot.updated, now: now))"
    }
}

enum MiUVRoute: String, CaseIterable, Identifiable {
    case schedule, grades, progress, exams
    var id: Self { self }

    var title: String {
        switch self {
        case .schedule: return "Horario"
        case .grades: return "Kárdex"
        case .progress: return "Avance de la carrera"
        case .exams: return "Exámenes"
        }
    }

    var symbol: String {
        switch self {
        case .schedule: return "calendar"
        case .grades: return "checkmark.seal.fill"
        case .progress: return "chart.pie.fill"
        case .exams: return "doc.text.fill"
        }
    }

    var color: Color {
        switch self {
        case .schedule: return .teal
        case .grades: return .indigo
        case .progress: return .green
        case .exams: return .purple
        }
    }

    /// Qué hay en la sección, para la bienvenida.
    var explanation: String {
        switch self {
        case .schedule: return "Tus clases por día, con salón y docente"
        case .grades: return "Calificaciones del kárdex por periodo"
        case .progress: return "Créditos obtenidos y los que faltan"
        case .exams: return "Fechas de ordinario y extraordinario"
        }
    }

    /// Lo más importante de la sección en una línea.
    func summary(_ snapshot: MiUVSnapshot, now: Date) -> String {
        switch self {
        case .schedule:
            guard let day = snapshot.upcomingDay(now: now) else { return "Sin clases registradas en este periodo" }
            let minute = MiUVSnapshot.minute(of: now)
            if day.isToday {
                if let current = day.items.first(where: { $0.1.start <= minute && minute <= $0.1.end }) {
                    return "Ahora: \(current.0.name.localizedCapitalized) hasta las \(miuvClock(current.1.end))"
                }
                let count = day.items.count == 1 ? "1 clase hoy" : "\(day.items.count) clases hoy"
                if let next = day.items.first(where: { $0.1.start > minute }) {
                    return "\(count) · sigue \(next.0.name.localizedCapitalized) a las \(miuvClock(next.1.start))"
                }
                return count
            }
            let count = day.items.count == 1 ? "1 clase" : "\(day.items.count) clases"
            return "\(day.title): \(count) desde las \(miuvClock(day.items.first?.1.start ?? 0))"
        case .grades:
            guard let period = snapshot.periods.first else { return "Sin calificaciones publicadas" }
            let name = period.name.localizedCapitalized
            guard let average = period.average else { return "\(name) · sin calificar aún" }
            return "\(name) · promedio \(Grade.average(average))"
        case .progress:
            guard let progress = snapshot.progress, progress.total > 0 else { return "MiUV no devolvió tus créditos" }
            return "\(progress.earned * 100 / progress.total) % de la carrera · faltan \(progress.remaining) créditos"
        case .exams:
            let entries = MiUVExamsView.entries(snapshot.exams)
            guard !entries.isEmpty else { return "Sin fechas publicadas" }
            let today = Calendar.current.startOfDay(for: now)
            guard let next = entries.first(where: { ($0.date ?? .distantFuture) >= today }) else { return "Sin exámenes próximos" }
            let date = next.date.map { MiUVExamsView.dayMonth.string(from: $0).replacingOccurrences(of: ".", with: "") } ?? next.raw
            return "Próximo: \(next.exam.course.localizedCapitalized), \(date)"
        }
    }
}

private func miuvClock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

/// Fila del panel: icono, título y resumen.
struct MiUVSectionRow: View {
    let route: MiUVRoute
    let summary: String
    var selected = false
    var showChevron = true

    var body: some View {
        HStack(spacing: 14) {
            IconBadge(symbol: route.symbol, color: route.color, size: 38, prominent: selected)
            VStack(alignment: .leading, spacing: 2) {
                Text(route.title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                Text(summary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(selected ? route.color.opacity(0.14) : Color.clear)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Con datos guardados: pide entrar otra vez o reintentar cuando la consulta falla.
private struct MiUVStatusBanner: View {
    @Environment(MiUVStore.self) private var miuv
    let signIn: () -> Void

    var body: some View {
        if miuv.needsPassword {
            StatusBanner(
                kind: .warning,
                title: "Vuelve a entrar en MiUV para actualizar",
                detail: miuv.error,
                symbol: "key.fill",
                actionTitle: "Volver a entrar",
                action: signIn
            )
            .accessibilityIdentifier("miuv-signin-banner")
        } else if let error = miuv.error, !miuv.loading {
            StatusBanner(
                kind: .warning,
                title: "No se pudo actualizar MiUV",
                detail: error,
                symbol: "wifi.exclamationmark",
                actionTitle: "Reintentar",
                actionSymbol: "arrow.clockwise"
            ) {
                Task { await miuv.refresh() }
            }
            .accessibilityIdentifier("miuv-error-banner")
        }
    }
}

/// Sin datos guardados: bienvenida, error o carga.
private struct MiUVEmptyState: View {
    @Environment(MiUVStore.self) private var miuv

    var body: some View {
        if miuv.needsPassword {
            MiUVWelcome()
        } else if let error = miuv.error, !miuv.loading {
            StatusBanner(
                kind: .warning,
                title: "No se pudo consultar MiUV",
                detail: error,
                symbol: "wifi.exclamationmark",
                actionTitle: "Reintentar",
                actionSymbol: "arrow.clockwise"
            ) {
                Task { await miuv.refresh() }
            }
            .accessibilityIdentifier("miuv-error-banner")
            MiUVWelcome(showsForm: false)
        } else {
            LoadingPlaceholder(title: "Consultando MiUV", style: .miuv)
        }
    }
}

/// Qué es MiUV y qué muestra la app, antes de pedir la contraseña.
private struct MiUVWelcome: View {
    var showsForm = true

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                IconBadge(symbol: "graduationcap.fill", color: UVColors.blue, size: 50, prominent: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Conecta MiUV").displayFont(.title2)
                    Text("Consulta tu horario, credencial y trayectoria escolar del portal de la UV.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            if showsForm { MiUVSignIn() }
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    feature("person.text.rectangle", "Credencial con QR", "Foto y código que publica MiUV", UVColors.blue)
                    ForEach(MiUVRoute.allCases) { route in
                        feature(route.symbol, route.title, route.explanation, route.color)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("miuv-welcome")
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            IconBadge(symbol: symbol, color: color, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MiUVMenu: View {
    @Environment(MiUVStore.self) private var miuv
    @Binding var signingIn: Bool

    var body: some View {
        Menu {
            Button("Actualizar", systemImage: "arrow.clockwise") {
                if miuv.needsPassword { signingIn = miuv.snapshot != nil }
                else { Task { await miuv.refresh() } }
            }
            .disabled(miuv.loading)
            Button("Usar otra cuenta de MiUV", systemImage: "person.crop.circle.badge.plus") {
                miuv.switchAccount()
                // Sin datos, la bienvenida ya muestra el formulario.
                signingIn = miuv.snapshot != nil
            }
        } label: {
            Label("Opciones de MiUV", systemImage: "ellipsis.circle")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityIdentifier("miuv-menu")
    }
}

/// Azul y verde de la Universidad Veracruzana y color de materias sincronizado con Eminus.
private enum UVColors {
    static let blue = Color(red: 0.04, green: 0.24, blue: 0.55)
    static let green = Color(red: 0.0, green: 0.50, blue: 0.38)

    @MainActor
    static func tint(_ name: String, courses: [Course]) -> Color {
        let key = CampusStore.fold(name.trimmingCharacters(in: .whitespacesAndNewlines))
        let matches = courses.filter { CampusStore.fold($0.displayTitle) == key }
        return (matches.first(where: \.current) ?? matches.first
            ?? Course(id: key, title: name, teacher: "")).tint
    }
}

private struct MiUVEmpty: View {
    let text: String
    let symbol: String

    var body: some View {
        EmptyStateCard(title: "Sin información", symbol: symbol, description: text, color: .teal)
    }
}

// MARK: credencial

private struct MiUVCardView: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.appCardStyle) private var cardStyle
    let card: MiUVCard
    @State private var showFull = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous)
        Button { showFull = true } label: {
            HStack(alignment: .top, spacing: 14) {
                if !dynamicTypeSize.isAccessibilitySize { MiUVPhoto(card: card, width: 58) }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Credencial UV").font(.headline).foregroundStyle(UVColors.blue)
                    Text(card.name).font(.body.weight(.medium)).foregroundStyle(.black)
                    Text(card.enrollment).font(.subheadline.monospaced()).foregroundStyle(UVColors.blue)
                    Text("Mostrar foto y QR").font(.footnote).foregroundStyle(.black.opacity(0.7))
                }
                Spacer(minLength: 0)
                Image(uiImage: UIImage(named: "UVLogo") ?? UIImage()).renderingMode(.original)
                    .resizable().scaledToFit().frame(width: 54, height: 48)
                    .accessibilityHidden(true)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { MiUVCredentialBackground() }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(CardPressStyle())
        .hoverEffect(.lift)
        .fontDesign(.default)
        .sensoryFeedback(.impact(weight: .light), trigger: showFull) { _, open in open }
        .contextMenu {
            Button("Mostrar foto y QR", systemImage: "qrcode") { showFull = true }
            if !card.enrollment.isEmpty {
                Button("Copiar matrícula", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = card.enrollment
                    store.showNotice("Matrícula copiada al portapapeles.", kind: .success)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Muestra la credencial en pantalla completa")
        .accessibilityIdentifier("miuv-card")
        .fullScreenCover(isPresented: $showFull) { MiUVFullCard(card: card) }
    }
}

private struct MiUVPhoto: View {
    let card: MiUVCard
    let width: CGFloat

    var body: some View {
        Group {
            if let data = card.photo, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: width * 0.45))
                    .foregroundStyle(UVColors.blue.opacity(0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: width, height: width * 1.3)
        .background(.white)
        .accessibilityHidden(true)
    }
}

private struct MiUVCredentialBackground: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.75, green: 0.89, blue: 0.93)))
            var band = Path()
            band.move(to: CGPoint(x: 0, y: size.height * 0.39))
            band.addCurve(to: CGPoint(x: size.width, y: size.height * 0.6),
                          control1: CGPoint(x: size.width * 0.24, y: size.height * 0.26),
                          control2: CGPoint(x: size.width * 0.62, y: size.height * 0.52))
            band.addLine(to: CGPoint(x: size.width, y: size.height * 0.67))
            band.addCurve(to: CGPoint(x: size.width * 0.24, y: size.height * 0.57),
                          control1: CGPoint(x: size.width * 0.68, y: size.height * 0.6),
                          control2: CGPoint(x: size.width * 0.45, y: size.height * 0.47))
            band.addLine(to: CGPoint(x: size.width, y: size.height * 0.83))
            band.addLine(to: CGPoint(x: size.width, y: size.height))
            band.addLine(to: CGPoint(x: 0, y: size.height))
            band.closeSubpath()
            context.fill(band, with: .color(Color(red: 0.83, green: 0.92, blue: 0.76)))
            for y in stride(from: CGFloat(-30), to: size.height + 70, by: 70) {
                for x in stride(from: CGFloat(-35), to: size.width + 80, by: 85) {
                    var tile = context
                    tile.translateBy(x: x, y: y)
                    tile.rotate(by: .degrees(-28))
                    tile.draw(Text("UV").font(.system(size: 25, weight: .bold)).foregroundStyle(.white.opacity(0.3)), at: .zero)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct MiUVCredentialFace: View {
    let card: MiUVCard

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top) {
                Text("Estudiante").font(.headline).foregroundStyle(UVColors.blue)
                Spacer()
                Image(uiImage: UIImage(named: "UVLogo") ?? UIImage()).renderingMode(.original)
                    .resizable().scaledToFit().frame(width: 76, height: 66)
                    .accessibilityLabel("Universidad Veracruzana")
            }
            MiUVPhoto(card: card, width: 78)
                .frame(maxWidth: .infinity)
            field("Nombre", card.name)
            field("Programa educativo", card.program)
            field("Campus", card.campus)
            field("Matrícula", card.enrollment)
            field("Vigencia", card.validity)
            Group {
                if let image = card.qrImage {
                    Image(uiImage: image).interpolation(.none).resizable().scaledToFit()
                        .padding(4).background(.white)
                        .frame(width: 164, height: 164)
                        .accessibilityLabel("Código QR de la credencial de MiUV")
                        .accessibilityIdentifier("miuv-credential-qr")
                } else {
                    Label("MiUV no devolvió el código QR", systemImage: "qrcode")
                        .font(.footnote).foregroundStyle(UVColors.blue)
                        .padding(.vertical, 24)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { MiUVCredentialBackground() }
        .fontDesign(.default)
        .accessibilityIdentifier("miuv-credential-face")
    }

    private func field(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.subheadline).foregroundStyle(UVColors.blue)
            Text(value.isEmpty ? "No disponible" : value)
                .font(.body).foregroundStyle(.black)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Para mostrarla en la entrada: QR grande y la pantalla al máximo de brillo.
struct MiUVFullCard: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    let card: MiUVCard
    @State private var copiedEnrollment = false
    @State private var savedBrightness: CGFloat?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 6) {
                    MiUVCredentialFace(card: card)
                        .frame(maxWidth: 400)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let formatted = Self.clock.string(from: context.date).replacingOccurrences(of: ".", with: "")
                        Text(formatted)
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.yellow)
                            .accessibilityLabel("Fecha y hora del dispositivo \(formatted)")
                    }
                    if !card.enrollment.isEmpty {
                        Button {
                            UIPasteboard.general.string = card.enrollment
                            copiedEnrollment = true
                            AccessibilityNotification.Announcement("Matrícula copiada").post()
                        } label: {
                            Label(copiedEnrollment ? "Matrícula copiada" : "Copiar matrícula",
                                  systemImage: copiedEnrollment ? "checkmark" : "doc.on.doc")
                                .font(.footnote)
                                .padding(.horizontal, 8)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Copiar matrícula")
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity)
            }
            .background(Color(white: 0.12).ignoresSafeArea())
            .navigationTitle("Credencial UV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Listo").frame(minWidth: 44, minHeight: 44) }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: brighten)
        .onDisappear(perform: restore)
        // Al salir de la app el brillo vuelve a como estaba; al regresar, se sube otra vez.
        .onChange(of: phase) { _, phase in phase == .active ? brighten() : restore() }
        .noticeToast(bottomInset: 12)
    }

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "d MMM yyyy · HH:mm:ss"
        return formatter
    }()

    private func brighten() {
        guard let screen, savedBrightness == nil else { return }
        savedBrightness = screen.brightness
        screen.brightness = 1
    }

    private func restore() {
        guard let savedBrightness else { return }
        screen?.brightness = savedBrightness
        self.savedBrightness = nil
    }

    private var screen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
    }
}

private extension MiUVCard {
    var qrImage: UIImage? { qr.flatMap(UIImage.init(data:)) }
}

// MARK: horario

private struct MiUVScheduleView: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let snapshot: MiUVSnapshot
    let now: Date
    @Binding var day: Int?
    @State private var showWeek = false
    @State private var width: CGFloat = 0

    private static let short = ["Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom"]

    private var canShowWeek: Bool {
        sizeClass == .regular && width >= 540 && !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        let today = MiUVSnapshot.weekday(of: now)
        let used = Set(snapshot.classes.flatMap { $0.sessions.map(\.weekday) })
        let shown = (1...7).filter { $0 <= 5 || used.contains($0) }
        let selected = day ?? snapshot.upcomingDay(now: now)?.weekday ?? today
        let items = snapshot.classes(on: selected)
        let minute = Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now)
        let isToday = selected == today
        let next = isToday ? items.first { $0.1.start > minute } : nil

        Group {
            if snapshot.classes.isEmpty {
                MiUVEmpty(text: "MiUV no tiene clases registradas en este periodo.", symbol: "calendar")
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    if canShowWeek {
                        Picker("Vista de horario", selection: $showWeek.animation(reduceMotion ? nil : .snappy)) {
                            Text("Día").tag(false)
                            Text("Semana").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.large)
                        .frame(maxWidth: 260, minHeight: 44)
                        .sensoryFeedback(.selection, trigger: showWeek)
                    }

                    if canShowWeek, showWeek {
                        weekGrid(days: shown, today: today, minute: minute)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(shown, id: \.self) { weekday in
                                    let active = weekday == selected
                                    let pillShape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
                                    Button {
                                        withAnimation(reduceMotion ? nil : .snappy) { day = weekday }
                                    } label: {
                                        VStack(spacing: 4) {
                                            Text(Self.short[weekday - 1]).font(.subheadline.weight(active ? .bold : .medium))
                                                .fixedSize()
                                            Circle()
                                                .fill(weekday == today ? (active ? Color.white : Color.teal) : .clear)
                                                .frame(width: 5, height: 5)
                                        }
                                        .padding(.horizontal, 10)
                                        .frame(minWidth: 56, minHeight: 50)
                                        .foregroundStyle(active ? .white : snapshot.classes(on: weekday).isEmpty ? .secondary : .primary)
                                        .background(active ? AnyShapeStyle(Color.teal.gradient) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                                                    in: pillShape)
                                        .overlay {
                                            if !active {
                                                pillShape.strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                                            }
                                        }
                                        .contentShape(pillShape)
                                    }
                                    .buttonStyle(CardPressStyle())
                                    .hoverEffect(.highlight)
                                    .accessibilityLabel(MiUVDay.names[weekday - 1] + (weekday == today ? ", hoy" : ""))
                                    .accessibilityAddTraits(active ? .isSelected : [])
                                    .accessibilityIdentifier("miuv-day-\(weekday)")
                                }
                            }
                        }
                        .sensoryFeedback(.selection, trigger: selected)

                        let headerLayout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                        headerLayout {
                            Text(isToday ? "Hoy" : MiUVDay.names[selected - 1])
                                .displayFont(.title3)
                                .accessibilityAddTraits(.isHeader)
                            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                            if let first = items.first, let last = items.last {
                                Text("\(items.count) \(items.count == 1 ? "clase" : "clases") · \(Self.clock(first.1.start))–\(Self.clock(last.1.end))")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, 4)

                        if items.isEmpty {
                            MiUVEmpty(text: "Sin clases este día.", symbol: "cup.and.saucer")
                        } else {
                            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                                let current = isToday && item.1.start <= minute && minute <= item.1.end
                                let done = isToday && item.1.end < minute
                                MiUVClassRow(
                                    item: item.0,
                                    session: item.1,
                                    badge: current ? "Ahora" : next?.1 == item.1 ? Self.until(item.1.start - minute) : nil,
                                    highlighted: current,
                                    finished: done
                                )
                            }
                        }
                    }
                }
            }
        }
        .measureWidth($width)
    }

    private func weekGrid(days: [Int], today: Int, minute: Int) -> some View {
        let columns = [GridItem(.adaptive(minimum: 220), spacing: 12, alignment: .top)]
        let cardShape = RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous)
        let blockShape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)

        return LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(days, id: \.self) { weekday in
                let classes = snapshot.classes(on: weekday)
                let isToday = weekday == today
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) {
                        day = weekday
                        showWeek = false
                    }
                } label: {
                    Card(padding: 14, tint: isToday ? .teal : nil) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(MiUVDay.names[weekday - 1])
                                    .font(.headline)
                                    .foregroundStyle(isToday ? .teal : .primary)
                                if isToday { InfoPill(text: "Hoy", color: .teal) }
                                Spacer()
                                if !classes.isEmpty {
                                    Text(classes.count == 1 ? "1 clase" : "\(classes.count) clases")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if classes.isEmpty {
                                Text("Sin clases")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.vertical, 8)
                            } else {
                                ForEach(Array(classes.enumerated()), id: \.offset) { _, item in
                                    let tint = UVColors.tint(item.0.name, courses: store.courses)
                                    let current = isToday && item.1.start <= minute && minute <= item.1.end
                                    HStack(alignment: .top, spacing: 8) {
                                        Capsule().fill(tint).frame(width: 3).accessibilityHidden(true)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.1.time.replacingOccurrences(of: "-", with: "–"))
                                                .font(.caption.weight(.semibold).monospacedDigit())
                                                .foregroundStyle(current ? .teal : .secondary)
                                            Text(item.0.name.localizedCapitalized)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                                .multilineTextAlignment(.leading)
                                                .lineLimit(2)
                                            let place = [item.1.building, item.1.room].filter { !$0.isEmpty }.joined(separator: " · ")
                                            if !place.isEmpty {
                                                Text(place).font(.caption).foregroundStyle(.secondary)
                                            }
                                            if current {
                                                Text("Ahora").font(.caption.weight(.semibold)).foregroundStyle(.teal)
                                            } else if isToday && item.1.end < minute {
                                                Text("Terminada").font(.caption).foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(current ? tint.opacity(0.14) : Color(.tertiarySystemGroupedBackground), in: blockShape)
                                }
                            }
                        }
                        .frame(minHeight: 44, alignment: .topLeading)
                    }
                    .contentShape(cardShape)
                }
                .buttonStyle(CardPressStyle())
                .hoverEffect(.highlight)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Abre la lista de clases del día")
            }
        }
    }

    private static func clock(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

    private static func until(_ minutes: Int) -> String {
        minutes < 60 ? "En \(minutes) min" : "En \(minutes / 60) h" + (minutes % 60 == 0 ? "" : " \(minutes % 60) min")
    }
}

private struct MiUVClassRow: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let item: MiUVClass
    let session: MiUVSession
    var badge: String? = nil
    var highlighted = false
    var finished = false

    var body: some View {
        let tint = UVColors.tint(item.name, courses: store.courses)
        let parts = session.time.split(separator: "-").map { $0.trimmingCharacters(in: .whitespaces) }
        let accessible = dynamicTypeSize.isAccessibilitySize
        let layout = accessible ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        let timeLayout = accessible ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                                    : AnyLayout(VStackLayout(alignment: .trailing, spacing: 2))
        let place = [session.building, session.room].filter { !$0.isEmpty }.joined(separator: " · ")
        let copyText = [item.name.localizedCapitalized, session.time, place, session.teacher.localizedCapitalized]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        let shape = RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous)

        Card(padding: 14, tint: highlighted ? tint : nil) {
            layout {
                timeLayout {
                    Text(parts.first ?? session.time)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .fixedSize()
                    Text(parts.count > 1 ? parts[1] : "")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                .frame(width: accessible ? nil : 50, alignment: .leading)
                if !accessible {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(finished ? tint.opacity(0.35) : tint)
                        .frame(width: 4)
                }
                VStack(alignment: .leading, spacing: 4) {
                    let titleLayout = accessible ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                                 : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                    titleLayout {
                        Text(item.name.localizedCapitalized)
                            .font(.subheadline.weight(.semibold))
                        if !accessible { Spacer(minLength: 4) }
                        if let badge {
                            InfoPill(text: badge, color: tint, prominent: highlighted)
                        } else if finished {
                            Text("Terminada")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !place.isEmpty {
                        Label(place, systemImage: "mappin.and.ellipse").font(.footnote).foregroundStyle(.secondary)
                    }
                    if !session.teacher.isEmpty {
                        if let mail = URL(string: "mailto:\(session.email)"), !session.email.isEmpty {
                            Link(destination: mail) {
                                Label(session.teacher.localizedCapitalized, systemImage: "envelope")
                                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .font(.footnote)
                            .hoverEffect(.highlight)
                        } else {
                            Label(session.teacher.localizedCapitalized, systemImage: "person").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .contentShape(shape)
        .draggable(copyText)
        .contextMenu {
            Button("Copiar clase y salón", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = copyText
                store.showNotice("Clase copiada al portapapeles.", kind: .success)
            }
            if !session.email.isEmpty {
                Button("Copiar correo del docente", systemImage: "envelope") {
                    UIPasteboard.general.string = session.email
                    store.showNotice("Correo copiado al portapapeles.", kind: .success)
                }
            }
        }
        // Sin combinar: el correo del docente debe seguir siendo un enlace para VoiceOver.
        .accessibilityElement(children: .contain)
    }
}

// MARK: calificaciones

private struct MiUVGradesView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let periods: [MiUVPeriod]
    @State private var period = ""

    var body: some View {
        if periods.isEmpty {
            MiUVEmpty(text: "MiUV no devolvió calificaciones.", symbol: "checkmark.seal")
        } else {
            let selected = periods.first { $0.id == period } ?? periods[0]
            let values = selected.grades.compactMap { $0.grade.flatMap(Double.init) }
            let average = selected.average
            let credits = selected.grades.filter { ($0.grade.flatMap(Double.init) ?? 0) >= 6 }
                .compactMap { Int($0.credits) }.reduce(0, +)
            let statsLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 10))
                : AnyLayout(HStackLayout(spacing: 10))

            FilterMenuChip(
                title: selected.name.localizedCapitalized,
                symbol: "calendar",
                tint: .indigo,
                highlighted: periods.count > 1,
                showChevron: periods.count > 1,
                accessibilityLabelText: "Periodo",
                identifier: "miuv-period"
            ) {
                Picker("Periodo", selection: Binding(get: { selected.id }, set: { period = $0 })) {
                    ForEach(periods) { Text($0.name.localizedCapitalized).tag($0.id) }
                }
            }
            .disabled(periods.count < 2)

            statsLayout {
                StatTile(value: average.map(Grade.average) ?? "—", title: "Promedio", symbol: "chart.bar.fill",
                         color: average.map(Grade.color) ?? .secondary)
                StatTile(value: "\(values.count)/\(selected.grades.count)", title: "Calificadas", symbol: "checkmark.seal.fill", color: .teal)
                StatTile(value: "\(credits)", title: "Créditos", symbol: "graduationcap.fill", color: .indigo)
            }

            if selected.grades.isEmpty {
                MiUVEmpty(text: "Sin experiencias en este periodo.", symbol: "tray")
            } else {
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(selected.grades) { grade in
                            MiUVGradeRow(grade: grade)
                            if grade.id != selected.grades.last?.id {
                                Divider().padding(.leading, dynamicTypeSize.isAccessibilitySize ? 14 : 74)
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct MiUVGradeRow: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let grade: MiUVGrade

    var body: some View {
        let value = grade.grade.flatMap(Double.init)
        let color = value.map(Grade.color) ?? .secondary
        let courseName = grade.course.replacingOccurrences(of: #"^\d+-"#, with: "", options: .regularExpression).localizedCapitalized
        let accessible = dynamicTypeSize.isAccessibilitySize
        let layout = accessible
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 14))
        let badgeShape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)

        layout {
            Text(grade.grade ?? "—")
                .font(.headline.bold().monospacedDigit())
                .foregroundStyle(value == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(color))
                .padding(.horizontal, 10)
                .frame(minWidth: 48, minHeight: 38)
                .background(color.opacity(0.14), in: badgeShape)
                .accessibilityLabel(grade.grade.map { "Calificación \($0)" } ?? "Sin calificación")
            VStack(alignment: .leading, spacing: 3) {
                Text(courseName)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text([grade.exam.localizedCapitalized, grade.credits.isEmpty ? "" : "\(grade.credits) créditos", grade.date]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if grade.grade == nil, !grade.status.isEmpty {
                    Text(grade.status.localizedCapitalized).font(.caption.weight(.medium)).foregroundStyle(.orange)
                }
            }
            if !accessible { Spacer(minLength: 0) }
            if grade.inKardex {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel("En kárdex")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Copiar calificación", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = "\(courseName): \(grade.grade ?? "Sin calificación")"
                store.showNotice("Calificación copiada al portapapeles.", kind: .success)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: avance

private struct MiUVProgressView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass
    let progress: MiUVProgress
    @State private var width: CGFloat = 0

    private var usesWideLayout: Bool {
        sizeClass == .regular && width >= 620 && !dynamicTypeSize.isAccessibilitySize && !progress.areas.isEmpty
    }

    var body: some View {
        Group {
            if usesWideLayout {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 12) {
                        overviewCard
                        creditTiles
                    }
                    .frame(width: min(max(width * 0.44, 280), 340))
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Por área")
                        areasCard
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                overviewCard
                creditTiles
                if !progress.areas.isEmpty {
                    SectionHeader(title: "Por área")
                    areasCard
                }
            }
        }
        .measureWidth($width)
    }

    private var overviewCard: some View {
        let fraction = Double(progress.earned) / Double(max(progress.total, 1))
        let percent = progress.earned * 100 / max(progress.total, 1)
        return Card(padding: 20) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    Text("\(percent) % de la carrera").font(.headline)
                } else {
                    ZStack {
                        ProgressRing(progress: fraction, color: .teal, lineWidth: 14)
                        VStack(spacing: 0) {
                            Text("\(percent)%").displayFont(.largeTitle).monospacedDigit()
                            Text("de la carrera").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 150, height: 150)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(percent) por ciento de la carrera")
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var creditTiles: some View {
        let tilesLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return tilesLayout {
            StatTile(value: "\(progress.earned)", title: "Créditos obtenidos", symbol: "checkmark.circle.fill", color: .teal)
            StatTile(value: "\(progress.remaining)", title: "Por cursar", symbol: "hourglass", color: .orange)
        }
    }

    private var areasCard: some View {
        let accessible = dynamicTypeSize.isAccessibilitySize
        return Card {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(progress.areas) { area in
                    let done = area.earned >= area.required && area.required > 0
                    let rowLayout = accessible
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                        : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                    VStack(alignment: .leading, spacing: 6) {
                        rowLayout {
                            HStack(spacing: 6) {
                                Text(area.name.replacingOccurrences(of: "Área de formación ", with: "").capitalizedFirst)
                                    .font(.subheadline.weight(.medium))
                                if done { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.footnote) }
                            }
                            if !accessible { Spacer() }
                            Text("\(area.earned) de \(area.required)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        ProgressView(value: Double(min(area.percent, 100)), total: 100)
                            .tint(done ? .green : .teal)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// MARK: exámenes

private struct MiUVExamsView: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let exams: [MiUVExam]
    let now: Date
    @State private var showPast = false
    @State private var width: CGFloat = 0

    struct Entry: Identifiable {
        let id: String
        let exam: MiUVExam
        let kind: String
        let date: Date?
        let raw: String
        let detail: String
    }

    private static let parser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter
    }()
    static let dayMonth: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "d MMM"
        return formatter
    }()
    private static let month: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "MMM"
        return formatter
    }()

    private static let fullDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateStyle = .long
        return formatter
    }()

    /// Una entrada por fecha publicada, de la más próxima a la más lejana.
    static func entries(_ exams: [MiUVExam]) -> [Entry] {
        exams.flatMap { exam -> [Entry] in
            let place = [exam.ordinaryTime, exam.building, exam.room].filter { !$0.isEmpty }.joined(separator: " · ")
            return [("Ordinario", exam.ordinary, place), ("Extraordinario", exam.extraordinary, ""), ("Título de suficiencia", exam.title, "")]
                .filter { !$0.1.isEmpty }
                .map { Entry(id: exam.id + $0.0, exam: exam, kind: $0.0, date: Self.parser.date(from: $0.1), raw: $0.1, detail: $0.2) }
        }
        .sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) }
    }

    private var columns: [GridItem] {
        if sizeClass == .regular && width >= 600 && !dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.adaptive(minimum: 280), spacing: 12)]
        }
        return [GridItem(.flexible())]
    }

    var body: some View {
        let entries = Self.entries(exams)
        let today = Calendar.current.startOfDay(for: now)
        let upcoming = entries.filter { ($0.date ?? .distantFuture) >= today }
        let past = entries.filter { ($0.date ?? .distantFuture) < today }.reversed()

        VStack(alignment: .leading, spacing: 12) {
            if entries.isEmpty {
                MiUVEmpty(text: "MiUV aún no publica fechas de examen para este periodo.", symbol: "doc.text")
            } else {
                SectionHeader(title: "Próximos")
                if upcoming.isEmpty {
                    MiUVEmpty(text: "No hay exámenes próximos.", symbol: "calendar")
                } else {
                    examGrid(upcoming, today: today)
                }
                if !past.isEmpty {
                    CollapsibleSectionHeader(title: "Anteriores", count: past.count,
                                             isExpanded: $showPast, expandedValue: "Visibles", collapsedValue: "Ocultos")
                    if showPast { examGrid(Array(past), today: today) }
                }
            }
        }
        .transaction {
            if reduceMotion {
                $0.animation = nil
                $0.disablesAnimations = true
            }
        }
        .measureWidth($width)
    }

    private func examGrid(_ entries: [Entry], today: Date) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            ForEach(entries) { entry in
                examCard(entry, today: today)
            }
        }
    }

    private func examCard(_ entry: Entry, today: Date) -> some View {
        let days = entry.date.flatMap { Calendar.current.dateComponents([.day], from: today, to: $0).day }
        let tint: Color = days.map { (0...7).contains($0) } == true ? .red : .purple
        let course = entry.exam.course.localizedCapitalized
        let detail = [entry.kind, entry.detail].filter { !$0.isEmpty }.joined(separator: " · ")
        let fullDate = entry.date.map(Self.fullDate.string(from:)) ?? entry.raw
        let copyText = [course, entry.kind, entry.raw, entry.detail].filter { !$0.isEmpty }.joined(separator: " · ")
        let accessible = dynamicTypeSize.isAccessibilitySize
        let layout = accessible
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))

        return Card(padding: 12) {
            layout {
                if !accessible, let date = entry.date {
                    VStack(spacing: 2) {
                        Text(Self.month.string(from: date).replacingOccurrences(of: ".", with: ""))
                            .font(.caption.weight(.semibold))
                        Text("\(Calendar.current.component(.day, from: date))")
                            .displayFont(.title2).monospacedDigit()
                    }
                    .padding(8)
                    .frame(minWidth: 52)
                    .foregroundStyle(tint)
                    .background(tint.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous))
                    .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(course)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if accessible || entry.date == nil {
                        Text(fullDate).font(.subheadline).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                    if let days, days >= 0 {
                        StatusChip(title: days == 0 ? "Hoy" : days == 1 ? "Mañana" : "En \(days) días",
                                   symbol: "clock", color: tint)
                    }
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous))
        .draggable(copyText)
        .contextMenu {
            Button("Copiar fecha de examen", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = copyText
                store.showNotice("Examen copiado al portapapeles.", kind: .success)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(fullDate)
    }
}

private struct MiUVSignIn: View {
    @Environment(MiUVStore.self) private var miuv
    @Environment(EminusSession.self) private var session
    @Environment(\.appCardStyle) private var cardStyle
    @State private var user = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var hideError = false
    @FocusState private var field: Field?
    private enum Field { case user, password }

    private var error: String? { hideError || miuv.loading ? nil : miuv.error }
    private var canSubmit: Bool { !user.isEmpty && !password.isEmpty && !miuv.loading }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Entrar con tu cuenta institucional").font(.headline)
                Text("La contraseña que escribas aquí solo se conserva mientras la app está abierta.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        Image(systemName: "person.fill").foregroundStyle(.secondary).frame(width: 22)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Usuario o matrícula").font(.footnote).foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                            TextField("Usuario o matrícula", text: editing($user), prompt: Text("zs12345678"))
                                .textContentType(.username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.asciiCapable)
                                .submitLabel(.next)
                                .focused($field, equals: .user)
                                .onSubmit { field = .password }
                                .privacySensitive()
                                .accessibilityIdentifier("miuv-user")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(minHeight: 54)
                    Divider().padding(.leading, 46)
                    HStack(spacing: 12) {
                        Image(systemName: "lock.fill").foregroundStyle(.secondary).frame(width: 22)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Contraseña").font(.footnote).foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                            Group {
                                if showPassword {
                                    TextField("Contraseña", text: editing($password), prompt: Text(" "))
                                } else {
                                    SecureField("Contraseña", text: editing($password), prompt: Text(" "))
                                }
                            }
                            .textContentType(.password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.go)
                            .focused($field, equals: .password)
                            .onSubmit(submit)
                            .privacySensitive()
                            .accessibilityIdentifier("miuv-password")
                        }
                        Button {
                            showPassword.toggle()
                            field = .password
                        } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityLabel(showPassword ? "Ocultar contraseña" : "Mostrar contraseña")
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 4)
                    .padding(.vertical, 8)
                    .frame(minHeight: 54)
                }
                .background(Color(.tertiarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous))
                .disabled(miuv.loading)

                if let error {
                    StatusBanner(kind: .error, title: "No se pudo entrar a MiUV", detail: error)
                }

                Button(action: submit) {
                    HStack(spacing: 8) {
                        if miuv.loading { ProgressView().tint(.white).accessibilityHidden(true) }
                        Text(miuv.loading ? "Consultando MiUV…" : "Entrar a MiUV")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .disabled(!canSubmit)
                .accessibilityIdentifier("miuv-submit")
            }
        }
        .onAppear {
            if user.isEmpty, !miuv.isSample { user = SessionVault().credentials()?.user ?? session.username }
        }
        .sensoryFeedback(.error, trigger: error) { _, error in error != nil }
    }

    private func editing(_ binding: Binding<String>) -> Binding<String> {
        Binding(get: { binding.wrappedValue }, set: {
            binding.wrappedValue = $0
            hideError = true
        })
    }

    private func submit() {
        guard canSubmit else { return }
        field = nil
        hideError = true
        Task {
            await miuv.refresh(user: user, password: password)
            hideError = false
        }
    }
}

/// El formulario sobre los datos guardados. Se cierra solo al entrar.
private struct MiUVSignInSheet: View {
    @Environment(MiUVStore.self) private var miuv
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                MiUVSignIn().padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Entrar a MiUV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancelar").frame(minHeight: 44) }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onChange(of: miuv.needsPassword) { _, needs in if !needs { dismiss() } }
    }
}

/// Resumen del horario en Hoy y acceso a la credencial.
struct MiUVTodayCard: View {
    @Environment(MiUVStore.self) private var miuv
    @Environment(CampusStore.self) private var store
    @Environment(AppNavigationRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let now: Date
    var fillsHeight = false

    /// Hay clases próximas o falta conectar MiUV; en los demás casos la tarjeta no ocupa lugar.
    static func isVisible(_ miuv: MiUVStore, now: Date) -> Bool {
        if let snapshot = miuv.snapshot { return snapshot.upcomingDay(now: now) != nil }
        return !miuv.loading
    }
    @State private var showCard = false

    var body: some View {
        if let snapshot = miuv.snapshot, let day = snapshot.upcomingDay(now: now) {
            let minute = MiUVSnapshot.minute(of: now)
            let title = day.isToday ? "Clases de hoy" : day.isTomorrow ? "Clases de mañana" : "Clases del \(day.title.lowercased())"
            let remaining = day.items.filter { !day.isToday || $0.1.end >= minute }
            let current = day.isToday ? remaining.first { $0.1.start <= minute } : nil
            let upcoming = remaining.filter { !day.isToday || $0.1.start > minute }
            let visible = (current.map { [$0] } ?? []) + Array(upcoming.prefix(2))
            let extra = remaining.count - visible.count

            Card(fillsHeight: fillsHeight) {
                VStack(alignment: .leading, spacing: 8) {
                    let headerLayout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(spacing: 8))
                    headerLayout {
                        Label {
                            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                        } icon: {
                            IconBadge(symbol: "graduationcap.fill", color: .teal, size: 30)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if snapshot.card != nil { credentialButton }
                    }

                    NavigationLink { MiUVDetail(route: .schedule, initialDay: day.weekday) } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(Array(visible.enumerated()), id: \.offset) { _, item in
                                    classPreview(item, current: day.isToday && item.1.start <= minute)
                                }
                                if extra > 0 {
                                    Text(extra == 1 ? "1 clase más" : "\(extra) clases más")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.teal)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(CardPressStyle())
                    .hoverEffect(.highlight)
                    .accessibilityHint("Abre la lista de clases del día")
                    .accessibilityIdentifier("miuv-today")
                }
                .frame(maxHeight: .infinity, alignment: .topLeading)
            }
            .fullScreenCover(isPresented: $showCard) {
                if let card = snapshot.card { MiUVFullCard(card: card) }
            }
        } else if miuv.snapshot == nil, !miuv.loading {
            Button {
                router.miuvPath = []
                router.select(.miuv)
            } label: {
                Card(tint: .teal, fillsHeight: fillsHeight) {
                    HStack(spacing: 12) {
                        IconBadge(symbol: "graduationcap.fill", color: .teal, size: 38)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Conecta MiUV").font(.subheadline.weight(.semibold))
                            Text("Para ver aquí tu horario y tener a mano tu credencial.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(CardPressStyle())
            .hoverEffect(.highlight)
            .accessibilityIdentifier("miuv-connect")
        }
    }

    private func classPreview(_ item: (MiUVClass, MiUVSession), current: Bool) -> some View {
        let tint = UVColors.tint(item.0.name, courses: store.courses)
        let detail = [item.1.time.replacingOccurrences(of: "-", with: "–"), item.1.building, item.1.room]
            .filter { !$0.isEmpty }.joined(separator: " · ")

        return HStack(alignment: .top, spacing: 10) {
            Capsule().fill(tint).frame(width: 4).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.0.name.localizedCapitalized).font(.subheadline.weight(.semibold))
                Text(detail).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                if current { InfoPill(text: "Ahora", color: tint) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var credentialButton: some View {
        Button { showCard = true } label: {
            Label("Credencial", systemImage: "qrcode")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.teal)
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .background(Color.teal.opacity(0.14), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(CardPressStyle())
        .hoverEffect(.highlight)
        .sensoryFeedback(.impact(weight: .light), trigger: showCard) { _, open in open }
        .accessibilityHint("Muestra la credencial en pantalla completa")
        .accessibilityIdentifier("miuv-today-credential")
    }
}
