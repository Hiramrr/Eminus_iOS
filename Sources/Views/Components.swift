import SwiftUI

// MARK: dispositivo y compartir

enum AppDevice {
    static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    static var name: String { isPad ? "iPad" : "iPhone" }
}

enum ActivityShare {
    static func summary(_ activity: Activity, course: Course?, instructions: String? = nil) -> String {
        var lines = [activity.title]
        if let course { lines.append(course.displayTitle) }
        if activity.hasDeadline {
            lines.append("Fecha límite: " + DueFormat.full(activity.deadline))
        }
        if let instructions, !instructions.isEmpty {
            lines.append(instructions)
        }
        return lines.joined(separator: "\n")
    }
}

struct FocusedActivityActions {
    let activity: Activity
    let isReady: Bool
    let isArchived: Bool
    let toggleReady: () -> Void
    let toggleArchived: () -> Void
    let openDelivery: () -> Void
}

extension FocusedValues {
    @Entry var focusedActivity: FocusedActivityActions?
}

// MARK: color de cada curso

extension Color {
    /// Luminancia relativa (WCAG) del color en modo claro.
    static func luminance(_ color: Color) -> Double {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let channels = [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return Double(channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722)
    }

    /// Negro o blanco, el de mayor contraste sobre un color plano.
    static func contrastingForeground(for color: Color) -> Color {
        luminance(color) > 0.179 ? .black : .white
    }

    /// Par de tonos armonizados a partir de un color base.
    static func twoTone(from base: UIColor) -> [Color] {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        base.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let deep = UIColor(
            hue: (hue + 0.06).truncatingRemainder(dividingBy: 1),
            saturation: min(1, saturation * 1.1 + 0.05),
            brightness: max(0.35, brightness * 0.78),
            alpha: 1
        )
        return [Color(base), Color(deep)]
    }
}

extension Course {
    /// Paleta estable por curso: el mismo curso conserva su color entre aperturas.
    var palette: [Color] {
        if let hex = appearance?.color, let base = UIColor(hex: hex) {
            return Color.twoTone(from: base)
        }
        if let color, let base = UIColor(hex: color) {
            return Color.twoTone(from: base)
        }
        let palettes: [[Color]] = [
            [Color(red: 0.25, green: 0.47, blue: 0.98), Color(red: 0.42, green: 0.30, blue: 0.95)],
            [Color(red: 0.07, green: 0.67, blue: 0.62), Color(red: 0.13, green: 0.47, blue: 0.85)],
            [Color(red: 0.98, green: 0.45, blue: 0.27), Color(red: 0.93, green: 0.23, blue: 0.45)],
            [Color(red: 0.56, green: 0.33, blue: 0.96), Color(red: 0.86, green: 0.31, blue: 0.78)],
            [Color(red: 0.16, green: 0.68, blue: 0.34), Color(red: 0.05, green: 0.55, blue: 0.56)],
            [Color(red: 0.97, green: 0.66, blue: 0.13), Color(red: 0.95, green: 0.38, blue: 0.20)],
            [Color(red: 0.12, green: 0.62, blue: 0.93), Color(red: 0.10, green: 0.36, blue: 0.70)],
            [Color(red: 0.91, green: 0.29, blue: 0.36), Color(red: 0.62, green: 0.20, blue: 0.70)]
        ]
        // djb2: `hashValue` cambia en cada arranque.
        let hash = id.utf8.reduce(UInt64(5381)) { ($0 &<< 5) &+ $0 &+ UInt64($1) }
        return palettes[Int(hash % UInt64(palettes.count))]
    }

    var tint: Color { palette[0] }

    /// Color plano de las superficies del curso (emblema y encabezado): el tono profundo,
    /// que deja el texto blanco legible en casi todos los colores.
    var solid: Color { palette[1] }

    /// Texto e iconos sobre `solid`.
    var badgeForeground: Color { Color.contrastingForeground(for: solid) }
}

struct CourseBadge: View {
    @Environment(\.appCardStyle) private var cardStyle
    let course: Course?
    var size: CGFloat = 44

    var body: some View {
        let radius = cardStyle.emblemRadius(for: size)
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(course?.solid ?? .gray)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: course?.symbol ?? "book.closed")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(course?.badgeForeground ?? .white)
            }
            .accessibilityHidden(true)
    }
}

// MARK: fechas

enum DueFormat {
    private static let locale = Locale(identifier: "es_MX")
    private static let time: DateFormatter = make("HH:mm")
    private static let weekday: DateFormatter = make("EEEE")
    private static let short: DateFormatter = make("d MMM")
    private static let shortTime: DateFormatter = make("d MMM, HH:mm")
    private static let long: DateFormatter = make("EEEE d 'de' MMMM, HH:mm")
    private static let header: DateFormatter = make("EEEE d 'de' MMMM")
    private static let relative: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .full
        return formatter
    }()
    private static let remaining: DateComponentsFormatter = {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar.current
        calendar.locale = locale
        formatter.calendar = calendar
        formatter.unitsStyle = .short
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.maximumUnitCount = 2
        return formatter
    }()

    private static func make(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = format
        return formatter
    }

    static func chip(_ activity: Activity, now: Date) -> String {
        guard activity.hasDeadline else { return "Sin fecha" }
        let date = activity.deadline
        switch DueGroup.of(date, now: now) {
        case .overdue: return "Venció " + relative.localizedString(for: date, relativeTo: now)
        case .today: return "Hoy, " + time.string(from: date)
        case .tomorrow: return "Mañana, " + time.string(from: date)
        case .week: return weekday.string(from: date).capitalized + ", " + time.string(from: date)
        case .later, .undated: return short.string(from: date)
        }
    }

    static func full(_ date: Date) -> String { long.string(from: date).capitalizedFirst }
    static func compact(_ date: Date) -> String { shortTime.string(from: date).replacingOccurrences(of: ".", with: "") }
    static func today(_ date: Date) -> String { header.string(from: date).capitalizedFirst }
    static func remaining(until date: Date, now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        guard seconds > 60 else { return "Menos de un minuto" }
        let formatted = remaining.string(from: seconds) ?? ""
        let prefix = Int(formatted.prefix(while: \.isNumber)) == 1 ? "Falta " : "Faltan "
        return prefix + formatted
    }
    static func ago(_ date: Date, now: Date = .now) -> String {
        now.timeIntervalSince(date) < 60 ? "hace un momento" : relative.localizedString(for: date, relativeTo: now)
    }
    static func recent(_ date: Date, now: Date = .now) -> String {
        let elapsed = now.timeIntervalSince(date)
        if elapsed >= 0, elapsed < 7 * 86_400 {
            return elapsed < 60 ? "Hace un momento" : relative.localizedString(for: date, relativeTo: now).capitalizedFirst
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension DueGroup {
    var color: Color {
        switch self {
        case .overdue: return .red
        case .today: return .orange
        case .tomorrow:
            return Color(UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 0.98, green: 0.76, blue: 0.18, alpha: 1)
                    : UIColor(red: 0.62, green: 0.42, blue: 0.0, alpha: 1)
            })
        case .week: return .blue
        case .later: return .indigo
        case .undated: return .gray
        }
    }

    var symbol: String {
        switch self {
        case .overdue: return "exclamationmark.circle.fill"
        case .today: return "flame.fill"
        case .tomorrow: return "sunrise.fill"
        case .week: return "calendar"
        case .later: return "calendar.badge.clock"
        case .undated: return "calendar.badge.minus"
        }
    }
}

// MARK: sistema visual

/// Respuesta táctil sutil para tarjetas pulsables. Respeta Reducir movimiento.
struct CardPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

/// Tema calculado para el contenido sobre un `HeroCard`.
struct HeroCardTheme {
    let foreground: Color
    let pillBackground: Color
    let subtlePillBackground: Color
    let usesDarkText: Bool

    /// Con portada el texto va blanco sobre un velo oscuro. Sin portada el fondo es el color
    /// plano del curso y gana el texto de mayor contraste con él.
    static func resolve(for course: Course?, hasCover: Bool) -> HeroCardTheme {
        let usesDarkText = !hasCover && Color.contrastingForeground(for: course?.solid ?? .accentColor) == .black
        return HeroCardTheme(
            foreground: usesDarkText ? .black : .white,
            pillBackground: usesDarkText ? .black.opacity(0.09) : .white.opacity(0.16),
            subtlePillBackground: usesDarkText ? .black.opacity(0.07) : .white.opacity(0.14),
            usesDarkText: usesDarkText
        )
    }
}

/// Encabezado destacado común para Hoy, Curso y Actividad: el color plano del curso con su icono
/// grande de fondo, o su portada.
struct HeroCard<Content: View>: View {
    @Environment(\.appCardStyle) private var cardStyle
    let course: Course?
    var fallbackSymbol = "book.closed"
    var coverImage: UIImage? = nil
    var watermarkAlignment: Alignment = .topTrailing
    var watermarkOffset = CGSize(width: 24, height: -12)
    var padding: CGFloat = 20
    var fillsHeight = false
    @ViewBuilder var content: (HeroCardTheme) -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cardStyle.heroRadius, style: .continuous)
        let resolvedCover = cardStyle == .soft ? coverImage : nil
        let theme = HeroCardTheme.resolve(for: course, hasCover: resolvedCover != nil)

        content(theme)
            .foregroundStyle(theme.foreground)
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
            .background {
                ZStack(alignment: watermarkAlignment) {
                    course?.solid ?? .accentColor
                    if resolvedCover == nil, cardStyle == .soft {
                        Image(systemName: course?.symbol ?? fallbackSymbol)
                            .font(.system(size: 136, weight: .bold))
                            .foregroundStyle(theme.foreground.opacity(0.12))
                            .offset(watermarkOffset)
                            .accessibilityHidden(true)
                    }
                    if let resolvedCover {
                        Image(uiImage: resolvedCover)
                            .resizable()
                            .scaledToFill()
                            .transition(.opacity)
                        LinearGradient(colors: [.black.opacity(0.25), .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                    }
                }
                .animation(.easeInOut(duration: 0.3), value: resolvedCover != nil)
                .clipShape(shape)
            }
            .contentShape(shape)
    }
}

struct Card<Content: View>: View {
    @Environment(\.appCardStyle) private var cardStyle
    var padding: CGFloat = 16
    var tint: Color? = nil
    /// Ocupa toda la altura disponible: dos tarjetas lado a lado quedan iguales.
    var fillsHeight = false
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: .topLeading)
            .background {
                shape.fill(Color(.secondarySystemGroupedBackground))
                if let tint {
                    shape.fill(tint.opacity(0.06))
                }
            }
            .overlay {
                shape.strokeBorder(
                    tint?.opacity(0.24) ?? Color.primary.opacity(cardStyle == .soft ? 0.06 : 0.1),
                    lineWidth: 1
                )
            }
    }
}

/// Título de sección con su conteo en gris, sin iconos ni cápsulas.
struct SectionHeader: View {
    let title: String
    var count: Int? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .displayFont(.title3)
                .fixedSize(horizontal: false, vertical: true)
            if let count {
                Text("\(count)")
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.top, 20)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Encabezado plegable accesible de 44 pt con chevron animado.
struct CollapsibleSectionHeader: View {
    let title: String
    var count: Int? = nil
    @Binding var isExpanded: Bool
    var expandedValue = "Visibles"
    var collapsedValue = "Ocultas"
    var expandedHint = "Oculta esta sección"
    var collapsedHint = "Muestra esta sección"
    var identifier: String? = nil

    var body: some View {
        Button {
            withAnimation(.snappy) { isExpanded.toggle() }
        } label: {
            HStack(alignment: .center, spacing: 8) {
                SectionHeader(title: title, count: count)
                    .padding(.top, 0)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .rotationEffect(.degrees(isExpanded ? 0 : -90))
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 4)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityValue(isExpanded ? expandedValue : collapsedValue)
        .accessibilityHint(isExpanded ? expandedHint : collapsedHint)
        .accessibilityIdentifier(identifier ?? "")
    }
}

/// Cápsula desplegable para filtros de curso o periodo.
struct FilterMenuChip<MenuContent: View>: View {
    let title: String
    let symbol: String
    var tint: Color = .accentColor
    var highlighted = false
    var showChevron = true
    var accessibilityLabelText: String
    var accessibilityValueText: String? = nil
    var identifier: String? = nil
    @ViewBuilder var menuContent: () -> MenuContent

    var body: some View {
        Menu {
            menuContent()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .lineLimit(1)
                if showChevron {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(minHeight: 44)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            .overlay {
                Capsule().strokeBorder(
                    highlighted ? tint.opacity(0.4) : Color.primary.opacity(0.08),
                    lineWidth: 1
                )
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityValue(accessibilityValueText ?? title)
        .accessibilityIdentifier(identifier ?? "")
    }
}

/// Cuadrícula compartida de muestras de color para Personalización y editor de curso.
struct AccentColorGrid: View {
    let selectedAccent: AppAccent?
    var identifierPrefix: String
    let onSelect: (AppAccent) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: 8) {
            ForEach(AppAccent.allCases) { option in
                let selected = selectedAccent == option
                Button {
                    onSelect(option)
                } label: {
                    Circle()
                        .fill(option.color)
                        .frame(width: 34, height: 34)
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(Color.contrastingForeground(for: option.color))
                            }
                        }
                        .overlay {
                            if selected {
                                Circle()
                                    .strokeBorder(option.color.opacity(0.4), lineWidth: 2)
                                    .frame(width: 42, height: 42)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(option.title)
                .accessibilityValue(selected ? "Seleccionado" : "Sin seleccionar")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("\(identifierPrefix)-\(option.rawValue)")
            }
        }
    }
}

/// Emblema de icono o número en contenedor suave o relleno.
struct IconBadge: View {
    @Environment(\.appCardStyle) private var cardStyle
    let symbol: String
    var number: Int? = nil
    let color: Color
    var size: CGFloat = 34
    var prominent = false

    var body: some View {
        let radius = cardStyle.emblemRadius(for: size)
        Group {
            if let number {
                Text(number.formatted())
                    .font(.system(size: size * 0.44, weight: .bold).monospacedDigit())
            } else {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
            }
        }
        .foregroundStyle(prominent ? Color.contrastingForeground(for: color) : color)
        .frame(width: size, height: size)
        .background(
            prominent ? AnyShapeStyle(color.gradient) : AnyShapeStyle(color.opacity(0.14)),
            in: RoundedRectangle(cornerRadius: radius, style: .continuous)
        )
        .accessibilityHidden(true)
    }
}

/// Cápsula compacta para metadatos, conteos y etiquetas secundarias.
struct InfoPill: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let text: String
    var symbol: String? = nil
    var color: Color = .secondary
    var prominent = false

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
            }
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .foregroundStyle(prominent ? .white : color)
        .background(prominent ? AnyShapeStyle(color) : AnyShapeStyle(color.opacity(0.14)), in: Capsule())
    }
}

/// Estado visual unificado de una entrega.
enum ActivityDeliveryStatus: Hashable {
    case notSubmitted
    case draft
    case submitted
    case graded(Double, Double?)
    case overdue

    init(activity: Activity, delivery: CampusDelivery? = nil, now: Date) {
        let effectiveGrade = activity.grade ?? delivery?.grade
        if let grade = effectiveGrade {
            self = .graded(grade, activity.maximumGrade)
        } else if activity.submitted {
            self = .submitted
        } else if let delivery,
                  delivery.id != "0"
                  || !delivery.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                  || !delivery.files.isEmpty {
            self = .draft
        } else if activity.hasDeadline, activity.deadline < now {
            self = .overdue
        } else {
            self = .notSubmitted
        }
    }

    var title: String {
        switch self {
        case .notSubmitted: return "Sin entregar"
        case .draft: return "Borrador"
        case .submitted: return "Entregada"
        case .graded: return "Calificada"
        case .overdue: return "Vencida"
        }
    }

    var symbol: String {
        switch self {
        case .notSubmitted: return "tray"
        case .draft: return "doc.badge.ellipsis"
        case .submitted: return "checkmark.circle.fill"
        case .graded: return "star.circle.fill"
        case .overdue: return "exclamationmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .notSubmitted: return .blue
        case .draft: return .indigo
        case .submitted: return .green
        case .graded(let value, let max):
            let scale = (max ?? 0) > 0 ? max! : 10
            return Grade.color((value / scale) * 10)
        case .overdue: return .red
        }
    }
}

/// Chip semántico de estado (sin entregar, borrador, entregada, calificada, vencida o personalizado).
struct StatusChip: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    let symbol: String
    let color: Color
    var prominent = false

    init(title: String, symbol: String, color: Color, prominent: Bool = false) {
        self.title = title
        self.symbol = symbol
        self.color = color
        self.prominent = prominent
    }

    init(status: ActivityDeliveryStatus, prominent: Bool = false) {
        self.title = status.title
        self.symbol = status.symbol
        self.color = status.color
        self.prominent = prominent
    }

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(prominent ? .white : color)
            .background(prominent ? AnyShapeStyle(color) : AnyShapeStyle(color.opacity(0.15)), in: Capsule())
    }
}

/// Estado vacío dentro de una tarjeta consistente, con acción opcional.
struct EmptyStateCard: View {
    let title: String
    let symbol: String
    var description: String? = nil
    var color: Color = .accentColor
    var actionTitle: String? = nil
    var actionSymbol: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        Card(padding: 24) {
            VStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(color == .accentColor ? AnyShapeStyle(.secondary) : AnyShapeStyle(color))
                    .accessibilityHidden(true)
                VStack(spacing: 5) {
                    Text(title)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    if let description, !description.isEmpty {
                        Text(description)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let actionTitle, let action {
                    Button(action: action) {
                        if let actionSymbol {
                            Label(actionTitle, systemImage: actionSymbol)
                        } else {
                            Text(actionTitle)
                        }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: action == nil ? .combine : .contain)
    }
}

struct DueChip: View {
    let activity: Activity
    let now: Date

    var body: some View {
        let group = DueGroup.of(activity, now: now)
        let color = activity.submitted ? Color.green : group.color
        StatusChip(
            title: activity.submitted ? "Entregada" : DueFormat.chip(activity, now: now),
            symbol: activity.submitted ? "checkmark.circle.fill" : group.symbol,
            color: color
        )
    }
}

struct StatTile: View {
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var tapped = 0
    let value: String
    let title: String
    let symbol: String
    let color: Color
    var nested = false
    /// Sin acción, la cifra es solo informativa.
    var action: (() -> Void)? = nil

    var body: some View {
        if let action {
            Button {
                tapped += 1
                action()
            } label: {
                tile
            }
            .buttonStyle(CardPressStyle())
            .hoverEffect(.highlight)
            .sensoryFeedback(.impact(weight: .light), trigger: tapped)
            .accessibilityHint("Muestra estas actividades en la lista")
        } else {
            tile
        }
    }

    private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: nested ? cardStyle.nestedRadius : cardStyle.cardRadius, style: .continuous)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                HStack(spacing: 12) {
                    IconBadge(symbol: symbol, color: color, size: 36)
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Text(value)
                        .displayFont(.title2).monospacedDigit()
                        .contentTransition(.numericText())
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        IconBadge(symbol: symbol, color: color, size: 30)
                        Spacer(minLength: 0)
                        if action != nil {
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(value)
                            .displayFont(.title).monospacedDigit()
                            .contentTransition(.numericText())
                        Text(title)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nested ? .tertiarySystemGroupedBackground : .secondarySystemGroupedBackground), in: shape)
        .overlay {
            shape.strokeBorder(Color.primary.opacity(cardStyle == .soft ? 0.06 : 0.1), lineWidth: 1)
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

// MARK: archivos

enum FileIcon {
    static func symbol(_ name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "pdf": return "doc.richtext"
        case "doc", "docx", "odt", "rtf", "txt": return "doc.text"
        case "xls", "xlsx", "csv", "ods": return "tablecells"
        case "ppt", "pptx", "key", "odp": return "rectangle.on.rectangle"
        case "png", "jpg", "jpeg", "gif", "heic", "webp": return "photo"
        case "zip", "rar", "7z": return "doc.zipper"
        case "mp4", "mov", "mp3", "m4a", "wav": return "play.rectangle"
        default: return "paperclip"
        }
    }

    static func color(_ name: String) -> Color {
        switch (name as NSString).pathExtension.lowercased() {
        case "pdf": return .red
        case "doc", "docx", "odt", "rtf", "txt": return .blue
        case "xls", "xlsx", "csv", "ods": return .green
        case "ppt", "pptx", "key", "odp": return .orange
        case "png", "jpg", "jpeg", "gif", "heic", "webp": return .purple
        case "zip", "rar", "7z": return .brown
        case "mp4", "mov", "mp3", "m4a", "wav": return .pink
        default: return .accentColor
        }
    }

    static func kind(_ name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf": return "Documento PDF"
        case "doc", "docx", "odt", "rtf": return "Documento"
        case "txt": return "Texto"
        case "xls", "xlsx", "csv", "ods": return "Hoja de cálculo"
        case "ppt", "pptx", "key", "odp": return "Presentación"
        case "png", "jpg", "jpeg", "gif", "heic", "webp": return "Imagen"
        case "zip", "rar", "7z": return "Archivo comprimido"
        case "mp4", "mov": return "Video"
        case "mp3", "m4a", "wav": return "Audio"
        default: return ext.isEmpty ? "Archivo" : ext.uppercased()
        }
    }
}

/// Tarjeta compacta de archivo adjunto con icono por tipo y metadato opcional.
struct FileCardRow<Trailing: View>: View {
    @Environment(\.appCardStyle) private var cardStyle
    let name: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    init(name: String, subtitle: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.name = name
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        let color = FileIcon.color(name)
        let shape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
        HStack(spacing: 12) {
            IconBadge(symbol: FileIcon.symbol(name), color: color, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(subtitle ?? FileIcon.kind(name))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(minHeight: 56, alignment: .leading)
        .background(Color(.tertiarySystemGroupedBackground), in: shape)
        .overlay {
            shape.strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
        }
    }
}

// MARK: esqueletos de carga

/// Esqueleto redactado mientras llega la primera consulta.
struct LoadingPlaceholder: View {
    enum Style { case agenda, activities, courses, grades, miuv, instructions, coursePage }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var title = "Consultando Eminus"
    var style: Style = .agenda

    var body: some View {
        let base = VStack(alignment: .leading, spacing: 14) {
            switch style {
            case .agenda:
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { _ in
                        StatTile(value: "12", title: "Pendientes", symbol: "tray.full.fill", color: .secondary)
                    }
                }
                Card(padding: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Siguiente entrega").font(.caption.weight(.bold))
                        Text("Actividad de ejemplo con título largo").displayFont(.title3)
                        Text("Nombre del curso actual").font(.subheadline)
                        Text("Faltan 3 h · Hoy, 23:59").font(.subheadline)
                    }
                }
                ForEach(0..<3, id: \.self) { _ in skeletonActivityCard }

            case .activities:
                Card(padding: 18) {
                    HStack(spacing: 12) {
                        Circle().stroke(.quaternary, lineWidth: 5).frame(width: 46, height: 46)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Cursos actuales").font(.headline)
                            Text("6 de 10 entregadas").font(.subheadline)
                        }
                        Spacer(minLength: 0)
                    }
                }
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.quaternary)
                    .frame(height: 32)
                ForEach(0..<4, id: \.self) { _ in skeletonActivityCard }

            case .courses:
                ForEach(0..<5, id: \.self) { _ in
                    Card(padding: 14) {
                        HStack(spacing: 14) {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(.quaternary)
                                .frame(width: 54, height: 54)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Experiencia educativa de ejemplo").font(.headline)
                                Text("Nombre completo del docente").font(.subheadline)
                                Text("3 pendientes · Hoy, 23:59").font(.caption)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }

            case .grades:
                Card(padding: 18) {
                    HStack(spacing: 18) {
                        Circle().stroke(.quaternary, lineWidth: 9).frame(width: 92, height: 92)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Promedio de actividades en Eminus").font(.headline)
                            Text("8 calificadas en 5 cursos actuales.").font(.subheadline)
                        }
                        Spacer(minLength: 0)
                    }
                }
                ForEach(0..<4, id: \.self) { _ in
                    Card(padding: 14) {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.quaternary).frame(width: 40, height: 40)
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Experiencia educativa").font(.subheadline.weight(.semibold))
                                Capsule().fill(.quaternary).frame(height: 8)
                            }
                            Text("9.5").displayFont(.title3)
                        }
                    }
                }

            case .miuv:
                Card(padding: 20) {
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.quaternary).frame(width: 58, height: 74)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Credencial UV").font(.headline)
                            Text("Nombre completo del estudiante").font(.body)
                            Text("ZS00000000").font(.subheadline)
                        }
                        Spacer(minLength: 0)
                    }
                }
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { index in
                            HStack(spacing: 14) {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.quaternary).frame(width: 36, height: 36)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Sección de MiUV").font(.body.weight(.semibold))
                                    Text("Resumen de información escolar").font(.subheadline)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(14)
                            if index < 3 { Divider().padding(.leading, 64) }
                        }
                    }
                }

            case .instructions:
                VStack(alignment: .leading, spacing: 10) {
                    Text("Instrucciones de la actividad con explicación detallada del docente.")
                        .font(.body)
                    Text("Segunda línea de requisitos, criterios de evaluación y formato de entrega.")
                        .font(.body)
                    Text("Nota final del recurso.").font(.subheadline)
                }

            case .coursePage:
                ForEach(0..<3, id: \.self) { _ in
                    Card {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(.quaternary)
                                .frame(width: 40, height: 40)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Contenido del curso").font(.headline)
                                Text("Resumen de la sección del curso").font(.subheadline)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }

            if style != .instructions {
                Label(title + "…", systemImage: "arrow.triangle.2.circlepath")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
                    .unredacted()
            }
        }
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)

        if reduceMotion {
            base
        } else {
            base.phaseAnimator([0.55, 1.0]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in .easeInOut(duration: 0.95) }
        }
    }

    private var skeletonActivityCard: some View {
        Card(padding: 14) {
            HStack(spacing: 12) {
                Circle().fill(.quaternary).frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Título de actividad pendiente").font(.body.weight(.semibold))
                    Text("Curso de ejemplo").font(.subheadline)
                    Text("Hoy, 23:59").font(.caption)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// Fila de actividad con el círculo para marcarla como lista.
struct ActivityRow: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isInRowGroup) private var grouped
    let activity: Activity
    let now: Date
    var showCourse = true
    var selected = false
    var onSelect: (() -> Void)? = nil

    var body: some View {
        let course = store.coursesByID[activity.courseID]
        let done = store.isReady(activity)
        let shape = RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous)
        HStack(alignment: .center, spacing: 12) {
            if activity.submitted {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                    .frame(width: 44)
                    .accessibilityHidden(true)
            } else {
                Button {
                    let willBeReady = !done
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
                } label: {
                    Image(systemName: done ? "checkmark.circle" : "circle")
                        .font(.title2)
                        .foregroundStyle(done ? AnyShapeStyle(course?.tint ?? .accentColor) : AnyShapeStyle(.tertiary))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: done)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(done ? "Quitar de listas" : "Marcar lista para enviar")
                .accessibilityIdentifier("ready-\(activity.id)")
            }

            if let onSelect {
                Button(action: onSelect) {
                    rowContent(course: course, done: done, showChevron: false)
                }
                .buttonStyle(CardPressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("activity-\(activity.id)")
            } else {
                NavigationLink(value: Route.activity(activity.id)) {
                    rowContent(course: course, done: done, showChevron: true)
                }
                .buttonStyle(CardPressStyle())
                .accessibilityIdentifier("activity-\(activity.id)")
            }
        }
        .padding(.vertical, 13)
        .padding(.leading, grouped ? 4 : 10)
        .padding(.trailing, 14)
        .background {
            if selected {
                Rectangle().fill((course?.tint ?? .accentColor).opacity(0.14))
            } else if !grouped {
                shape.fill(Color(.secondarySystemGroupedBackground))
            }
        }
        .overlay {
            if !grouped {
                shape.strokeBorder(Color.primary.opacity(cardStyle == .soft ? 0.06 : 0.1), lineWidth: 1)
            }
        }
        .clipShape(grouped ? AnyShape(Rectangle()) : AnyShape(shape))
        .contentShape(Rectangle())
        .hoverEffect(.highlight)
        .draggable(ActivityShare.summary(activity, course: course)) {
            Label(activity.title, systemImage: course?.symbol ?? "checklist")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .contextMenu { ActivityActions(activity: activity) }
        .sensoryFeedback(trigger: done) { _, ready in ready ? .success : .selection }
    }

    private func rowContent(course: Course?, done: Bool, showChevron: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(activity.title)
                    .displayFont(.body, weight: .semibold)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                if showCourse, let course {
                    HStack(spacing: 6) {
                        Circle().fill(course.solid).frame(width: 7, height: 7)
                        Text(course.displayTitle).lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                metadata(course: course, done: done)
                    .font(.subheadline)
                    .monospacedDigit()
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
        .contentShape(Rectangle())
    }

    /// Fecha, estado y nota en una línea de texto. Solo lo urgente lleva color.
    private func metadata(course: Course?, done: Bool) -> Text {
        let group = DueGroup.of(activity, now: now)
        let dueColor: Color = activity.submitted ? .green
            : group == .overdue ? .red
            : group == .today ? .orange
            : .secondary
        var line = Text(activity.submitted ? "Entregada" : DueFormat.chip(activity, now: now)).foregroundStyle(dueColor)
        if done, !activity.submitted {
            line = Text("\(line) · \(Text("Lista para enviar").foregroundStyle(course?.tint ?? .accentColor))")
        }
        if let grade = activity.grade {
            line = Text("\(line) · \(Text(Grade.text(grade, of: activity.maximumGrade)).foregroundStyle(.secondary))")
        }
        return line
    }
}

private struct RowGroupKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Las filas dentro de `RowGroup` no dibujan su propia tarjeta.
    var isInRowGroup: Bool {
        get { self[RowGroupKey.self] }
        set { self[RowGroupKey.self] = newValue }
    }
}

/// Filas en una sola tarjeta con separadores, como las listas agrupadas de iOS.
struct RowGroup<Content: View>: View {
    @Environment(\.appCardStyle) private var cardStyle
    /// Sangría del separador: lo alinea con el texto de la fila, después del círculo.
    var separatorInset: CGFloat = 60
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous)
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    row
                    if row.id != rows.last?.id {
                        Divider().padding(.leading, separatorInset)
                    }
                }
            }
        }
        .environment(\.isInRowGroup, true)
        .background(Color(.secondarySystemGroupedBackground), in: shape)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.primary.opacity(cardStyle == .soft ? 0.06 : 0.1), lineWidth: 1) }
    }
}

struct ActivityActions: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    let activity: Activity

    var body: some View {
        let course = store.coursesByID[activity.courseID]
        let summary = ActivityShare.summary(activity, course: course)
        if !activity.submitted {
            Button(store.isReady(activity) ? "Quitar de listas" : "Marcar lista para enviar",
                   systemImage: store.isReady(activity) ? "circle" : "checkmark.circle") {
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
        }
        Button(store.isArchived(activity) ? "Desarchivar" : "Archivar",
               systemImage: store.isArchived(activity) ? "tray.and.arrow.up" : "archivebox") {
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
        Divider()
        Button(activity.submitted ? "Ver mi entrega" : "Preparar entrega", systemImage: "arrow.up.doc") {
            CampusNavigation.delivery(activity, store: store, session: session)
        }
        Button("Copiar resumen", systemImage: "doc.on.doc") {
            UIPasteboard.general.string = summary
            store.showNotice("Actividad copiada al portapapeles.", kind: .success)
        }
        ShareLink(item: summary) {
            Label("Compartir", systemImage: "square.and.arrow.up")
        }
    }
}

enum Grade {
    static func text(_ grade: Double, of maximum: Double?) -> String {
        let value = grade.formatted(.number.precision(.fractionLength(0...1)))
        guard let maximum, maximum > 0, maximum != 10 else { return value }
        return value + " / " + maximum.formatted(.number.precision(.fractionLength(0...1)))
    }

    static func average(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

    static func color(_ value: Double) -> Color {
        switch value {
        case 9...: return .green
        case 8..<9: return .teal
        case 7..<8: return .blue
        case 6..<7: return .orange
        default: return .red
        }
    }
}

// MARK: navegación

enum Route: Hashable {
    case search
    case course(String)
    case courseActivities(String)
    case coursePage(String, CoursePage)
    case activity(String)
}

@MainActor
@Observable
final class AppNavigationRouter {
    var selection: AppTab
    var todayPath: [Route] = []
    var activitiesPath: [Route] = []
    var coursesPath: [Route] = []
    var gradesPath: [Route] = []
    var miuvPath: [Route] = []

    init(selection: AppTab = .today) {
        self.selection = selection
    }

    func select(_ tab: AppTab) {
        selection = tab
    }

    func openCoursePage(_ courseID: String, _ page: CoursePage) {
        switch selection {
        case .today: todayPath.append(.coursePage(courseID, page))
        case .activities: activitiesPath.append(.coursePage(courseID, page))
        case .courses: coursesPath.append(.coursePage(courseID, page))
        case .grades: gradesPath.append(.coursePage(courseID, page))
        case .miuv: miuvPath.append(.coursePage(courseID, page))
        }
    }

    func openSearch() {
        switch selection {
        case .today: if todayPath.last != .search { todayPath.append(.search) }
        case .activities: if activitiesPath.last != .search { activitiesPath.append(.search) }
        case .courses: if coursesPath.last != .search { coursesPath.append(.search) }
        case .grades: if gradesPath.last != .search { gradesPath.append(.search) }
        case .miuv: if miuvPath.last != .search { miuvPath.append(.search) }
        }
    }

    func clearAllPaths() {
        todayPath = []
        activitiesPath = []
        coursesPath = []
        gradesPath = []
        miuvPath = []
    }
}

struct SelectAppTabAction: Equatable {
    private let router: AppNavigationRouter?

    nonisolated init(router: AppNavigationRouter? = nil) {
        self.router = router
    }

    @MainActor
    func callAsFunction(_ tab: AppTab) {
        router?.select(tab)
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.router === rhs.router
    }
}

extension EnvironmentValues {
    @Entry var selectAppTab = SelectAppTabAction()
}

/// Presenta las secciones y las entregas nativas.
@MainActor
enum CampusNavigation {
    static func open(_ store: CampusStore, _ session: EminusSession, course: Course? = nil, section: String? = nil) {
        guard let course, let page = CoursePage.allCases.first(where: { $0.eminusSection == section }) else { return }
        session.destination = .page(course.id, page)
    }

    static func delivery(_ activity: Activity, store: CampusStore, session: EminusSession) {
        session.destination = .delivery(activity.id)
    }
}

extension View {
    func campusRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .search: SearchView()
            case .course(let id): CourseDetailView(courseID: id)
            case .courseActivities(let id):
                NativeCoursePage(courseID: id, page: .activities)
            case let .coursePage(id, page):
                NativeCoursePage(courseID: id, page: page)
            case .activity(let id): ActivityDetailView(activityID: id)
            }
        }
    }

    /// Ancho cómodo de lectura en iPad.
    /// En iPad las pantallas con cuadrícula usan un ancho mayor que el de lectura.
    func readableWidth(_ width: CGFloat = 720) -> some View {
        frame(maxWidth: width).frame(maxWidth: .infinity)
    }

    /// Mide el ancho disponible para adaptar diseños en Split View y Stage Manager.
    func measureWidth(_ width: Binding<CGFloat>) -> some View {
        onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if abs(width.wrappedValue - newWidth) > 1 {
                width.wrappedValue = newWidth
            }
        }
    }
}

// MARK: estado de sincronización y avisos

/// Aviso unificado para errores de sincronización, sesión, MiUV y entregas.
struct StatusBanner: View {
    enum Kind {
        case info, warning, error, success
        var color: Color {
            switch self {
            case .info: return .accentColor
            case .warning: return .orange
            case .error: return .red
            case .success: return .green
            }
        }
        var defaultSymbol: String {
            switch self {
            case .info: return "info.circle.fill"
            case .warning: return "exclamationmark.triangle.fill"
            case .error: return "exclamationmark.octagon.fill"
            case .success: return "checkmark.circle.fill"
            }
        }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let kind: Kind
    let title: String
    var detail: String? = nil
    var symbol: String? = nil
    var actionTitle: String? = nil
    var actionSymbol: String? = nil
    var prominentAction = false
    var actionDisabled = false
    var action: (() -> Void)? = nil

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        Card(padding: 14, tint: kind.color) {
            layout {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: symbol ?? kind.defaultSymbol)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(kind.color)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(kind == .info ? .primary : kind.color)
                            .fixedSize(horizontal: false, vertical: true)
                        if let detail, !detail.isEmpty {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let actionTitle, let action {
                    actionButton(title: actionTitle, action: action)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func actionButton(title: String, action: @escaping () -> Void) -> some View {
        let label = Group {
            if let actionSymbol {
                Label(title, systemImage: actionSymbol)
            } else {
                Text(title)
            }
        }
        // Tamaño normal: el botón de cristal regular llega al área táctil mínima.
        if prominentAction {
            Button(action: action) { label }
                .buttonStyle(.glassProminent)
                .tint(kind.color)
                .controlSize(.regular)
                .disabled(actionDisabled)
        } else {
            Button(action: action) { label }
                .buttonStyle(.glass)
                .controlSize(.regular)
                .disabled(actionDisabled)
        }
    }
}

struct SyncBanner: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session

    /// Con la contraseña guardada un token rechazado se renueva solo.
    private var signedOut: Bool { store.needsLogin && !session.keepsSession }

    var body: some View {
        if store.needsLogin, session.isRenewing {
            Card(padding: 14, tint: .accentColor) {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Renovando tu sesión de Eminus…").font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("sync-renewing")
        } else if let error = store.syncError {
            StatusBanner(
                kind: signedOut ? .error : .warning,
                title: signedOut
                    ? "Tu sesión de Eminus venció"
                    : store.needsLogin ? "No se pudo renovar la sesión" : "No se pudo actualizar Eminus",
                detail: store.needsLogin && !signedOut ? "Revisa tu conexión." : error,
                symbol: signedOut ? "person.crop.circle.badge.exclamationmark" : "exclamationmark.triangle.fill",
                actionTitle: signedOut ? "Volver a entrar" : "Reintentar",
                actionSymbol: signedOut ? nil : "arrow.clockwise",
                prominentAction: signedOut,
                actionDisabled: !signedOut && store.loading
            ) {
                if signedOut {
                    session.requireLogin()
                } else {
                    Task { await refreshCampus(store, session) }
                }
            }
            .accessibilityIdentifier("sync-error")
        }
    }
}

/// Indicador discreto para la barra mientras llega la consulta nueva.
struct SyncIndicator: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if store.loading {
            HStack(spacing: 6) {
                if reduceMotion {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.mini)
                }
                Text("Actualizando…").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

@MainActor
func refreshCampus(_ store: CampusStore, _ session: EminusSession, force: Bool = false) async {
    guard !store.isSample else { return }
    guard let token = session.token else {
        if session.keepsSession, !(await session.renew()) {
            store.showNotice("No se pudo conectar con Eminus.", kind: .error)
        }
        return
    }
    await store.refresh(token: token, force: force)
    // Un 401: se pide un token nuevo (o se adopta el que renovó la página).
    // El cambio de token vuelve a consultar desde la vista raíz.
    if store.needsLogin { _ = await session.refreshedToken(rejectedToken: token) }
}

/// Aviso flotante con icono semántico, acción opcional y anuncio para VoiceOver.
struct NoticeToast: ViewModifier {
    /// Espacio inferior: en la ventana principal hay que librar la barra de pestañas; en hojas, no.
    var bottomInset: CGFloat? = nil
    /// La ventana principal lo oculta mientras una hoja muestra su propio aviso.
    var suppressed = false
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appCardStyle) private var cardStyle

    private var activeToast: CampusNotice? {
        if let toast = store.toast { return toast }
        if let text = store.notice { return CampusNotice(text, kind: .info) }
        if !session.isPresented, let text = session.notice { return CampusNotice(text, kind: .warningKind) }
        return nil
    }

    /// Clave del aviso: el id de cada toast, para que dos avisos iguales seguidos reinicien su tiempo.
    private func key(_ notice: CampusNotice?) -> String? {
        guard let notice else { return nil }
        return store.toast != nil ? notice.id.uuidString : "texto:" + notice.text
    }

    func body(content: Content) -> some View {
        // Una hoja con sus propios avisos (bottomInset) oculta los de la ventana principal.
        let isSheetHost = bottomInset != nil
        let current = (suppressed || (!isSheetHost && store.toastHosts > 0)) ? nil : activeToast
        content.overlay(alignment: .bottom) {
            if let notice = current {
                HStack(spacing: 10) {
                    Image(systemName: icon(for: notice.kind))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(color(for: notice.kind))
                        .accessibilityHidden(true)
                    Text(notice.text)
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    if let actionTitle = notice.actionTitle, let action = notice.action {
                        Button(actionTitle) {
                            action()
                            withAnimation(.snappy) { clear() }
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.glass)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: cardStyle.cardRadius, style: .continuous))
                .padding(.horizontal, 20)
                .padding(.bottom, bottomInset ?? (sizeClass == .compact ? 64 : 18))
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .onTapGesture {
                    if notice.action == nil {
                        withAnimation(.snappy) { clear() }
                    }
                }
                .hoverEffect(.highlight)
                .accessibilityElement(children: notice.action == nil ? .combine : .contain)
                .accessibilityHint(notice.action == nil ? "Toca para cerrar el aviso" : "")
                .task(id: key(notice)) {
                    UIAccessibility.post(notification: .announcement, argument: notice.text)
                    // Con VoiceOver hace falta más tiempo para llegar a «Deshacer».
                    let duration: Double = notice.action == nil ? 3.5 : (UIAccessibility.isVoiceOverRunning ? 15 : 5)
                    try? await Task.sleep(for: .seconds(duration))
                    guard !Task.isCancelled else { return }
                    withAnimation(.snappy) { clear() }
                }
                .accessibilityIdentifier("notice")
            }
        }
        .onAppear { if isSheetHost { store.toastHosts += 1 } }
        .onDisappear { if isSheetHost { store.toastHosts = max(0, store.toastHosts - 1) } }
        .animation(.snappy, value: key(current))
        .sensoryFeedback(.impact(weight: .light), trigger: key(current)) { _, new in new != nil }
    }

    private func icon(for kind: CampusNotice.Kind) -> String {
        switch kind {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    private func color(for kind: CampusNotice.Kind) -> Color {
        switch kind {
        case .success: return .green
        case .info: return .accentColor
        case .error: return .red
        }
    }

    private func clear() {
        store.clearNotice()
        if !session.isPresented { session.notice = nil }
    }
}

private extension CampusNotice.Kind {
    static let warningKind: CampusNotice.Kind = .error
}

extension View {
    func noticeToast(bottomInset: CGFloat? = nil, suppressed: Bool = false) -> some View {
        modifier(NoticeToast(bottomInset: bottomInset, suppressed: suppressed))
    }
}

/// Fondo con un brillo del color de acento detrás del encabezado.
struct AmbientBackground: View {
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("design.background") private var background = AppBackground.plain
    @AppStorage("design.backgroundIntensity") private var intensity = 1.0
    var color: Color = .accentColor
    var ignoresSafeArea = true

    var body: some View {
        let strength = min(max(intensity, 0.4), 1.8)
        let base = ZStack(alignment: .top) {
            if background == .black, colorScheme == .dark {
                Color.black
            } else {
                Color(.systemGroupedBackground)
            }
            if cardStyle == .soft {
                switch background {
                case .glow:
                    LinearGradient(colors: [color.opacity(0.22 * strength), color.opacity(0.06 * strength), .clear],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 420)
                case .aurora:
                    ZStack {
                        RadialGradient(colors: [color.opacity(0.30 * strength), .clear],
                                       center: .topLeading, startRadius: 0, endRadius: 380)
                        RadialGradient(colors: [color.hueShifted(by: 0.12).opacity(0.24 * strength), .clear],
                                       center: .topTrailing, startRadius: 0, endRadius: 340)
                        RadialGradient(colors: [color.hueShifted(by: -0.08).opacity(0.10 * strength), .clear],
                                       center: .init(x: 0.5, y: 0.6), startRadius: 0, endRadius: 420)
                    }
                    .frame(height: 560)
                case .plain, .black:
                    EmptyView()
                }
            }
        }
        if ignoresSafeArea {
            base.ignoresSafeArea()
        } else {
            base
        }
    }
}

struct ProfileButton: View {
    @Environment(CampusStore.self) private var store
    @Binding var isPresented: Bool

    var body: some View {
        Button { isPresented = true } label: {
            Avatar(name: store.displayName, photo: store.photo, size: 32)
        }
        .hoverEffect(.highlight)
        .accessibilityLabel("Perfil y ajustes")
        .accessibilityIdentifier("settings")
    }
}

struct Avatar: View {
    let name: String
    var photo: Data? = nil
    var size: CGFloat = 32

    var initials: String {
        let parts = name.split(separator: " ")
        let uppercase = parts.filter { $0.first?.isUppercase == true }
        let words = uppercase.isEmpty ? parts : uppercase
        let text = words.prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
        return text.isEmpty ? "?" : text
    }

    private var gradientColors: [Color] {
        let palettes: [[Color]] = [
            [Color(red: 0.25, green: 0.47, blue: 0.98), Color(red: 0.42, green: 0.30, blue: 0.95)],
            [Color(red: 0.07, green: 0.67, blue: 0.62), Color(red: 0.13, green: 0.47, blue: 0.85)],
            [Color(red: 0.98, green: 0.45, blue: 0.27), Color(red: 0.93, green: 0.23, blue: 0.45)],
            [Color(red: 0.56, green: 0.33, blue: 0.96), Color(red: 0.86, green: 0.31, blue: 0.78)],
            [Color(red: 0.16, green: 0.68, blue: 0.34), Color(red: 0.05, green: 0.55, blue: 0.56)],
            [Color(red: 0.97, green: 0.66, blue: 0.13), Color(red: 0.95, green: 0.38, blue: 0.20)],
            [Color(red: 0.12, green: 0.62, blue: 0.93), Color(red: 0.10, green: 0.36, blue: 0.70)],
            [Color(red: 0.91, green: 0.29, blue: 0.36), Color(red: 0.62, green: 0.20, blue: 0.70)]
        ]
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return [.accentColor, .accentColor.opacity(0.65)] }
        let hash = key.utf8.reduce(UInt64(5381)) { ($0 &<< 5) &+ $0 &+ UInt64($1) }
        return palettes[Int(hash % UInt64(palettes.count))]
    }

    var body: some View {
        Group {
            if let photo, let image = UIImage(data: photo) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay {
                        Text(initials)
                            .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

extension UIColor {
    convenience init?(hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
