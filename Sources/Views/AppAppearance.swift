import SwiftUI

enum AppCardStyle: String, CaseIterable, Identifiable {
    case soft, simple
    var id: Self { self }
    var title: String { self == .soft ? "Suave" : "Sencillo" }
    var heroRadius: CGFloat { self == .soft ? 26 : 4 }
    var cardRadius: CGFloat { self == .soft ? 22 : 4 }
    var nestedRadius: CGFloat { self == .soft ? 14 : 4 }
    var cornerRadius: CGFloat { cardRadius }
    func emblemRadius(for size: CGFloat) -> CGFloat { self == .soft ? size * 0.28 : 4 }
}

enum AppTypeface: String, CaseIterable, Identifiable {
    case system, rounded, serif, allo
    var id: Self { self }
    var title: String {
        switch self {
        case .system: return "Sistema"
        case .rounded: return "Redondeada"
        case .serif: return "Serif"
        case .allo: return "Allo"
        }
    }
    /// Diseño del texto corrido. Allo solo cambia los títulos; el resto sigue en la fuente del sistema.
    var design: Font.Design {
        switch self {
        case .system, .allo: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        }
    }

    /// Fuente de títulos y cifras destacadas. Con Allo escala con el tamaño de texto como la del sistema.
    func display(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        guard self == .allo else { return Font.system(style).weight(weight) }
        return .custom(Self.alloName(weight), size: Self.baseSize(style), relativeTo: style)
    }

    /// Los títulos de las barras de navegación no pasan por SwiftUI. Afecta a las barras que se crean
    /// después; las que ya están en pantalla cambian al volver a abrir la app.
    func applyToNavigationBars() {
        func attributes(_ style: UIFont.TextStyle, size: CGFloat, weight: Font.Weight) -> [NSAttributedString.Key: Any]? {
            guard self == .allo, let font = UIFont(name: Self.alloName(weight), size: size) else { return nil }
            return [.font: UIFontMetrics(forTextStyle: style).scaledFont(for: font)]
        }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = attributes(.largeTitle, size: 34, weight: .bold)
        bar.titleTextAttributes = attributes(.headline, size: 17, weight: .bold)
    }

    private static func alloName(_ weight: Font.Weight) -> String {
        switch weight {
        case .black, .heavy: return "Allo-Black"
        case .bold: return "Allo-Bold"
        case .semibold: return "Allo-SemiBold"
        case .medium: return "Allo-Medium"
        default: return "Allo-Regular"
        }
    }

    private static func baseSize(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        @unknown default: return 17
        }
    }
}

private struct TypefaceKey: EnvironmentKey {
    static let defaultValue = AppTypeface.system
}

extension EnvironmentValues {
    var appTypeface: AppTypeface {
        get { self[TypefaceKey.self] }
        set { self[TypefaceKey.self] = newValue }
    }
}

private struct DisplayFont: ViewModifier {
    @Environment(\.appTypeface) private var typeface
    let style: Font.TextStyle
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content.font(typeface.display(style, weight: weight))
    }
}

extension View {
    /// Título en la tipografía elegida en Personalización.
    func displayFont(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> some View {
        modifier(DisplayFont(style: style, weight: weight))
    }
}

private struct CardStyleKey: EnvironmentKey {
    static let defaultValue = AppCardStyle.soft
}

extension EnvironmentValues {
    var appCardStyle: AppCardStyle {
        get { self[CardStyleKey.self] }
        set { self[CardStyleKey.self] = newValue }
    }
}

extension Color {
    var rgbHex: String {
        let color = UIColor(self).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return String(format: "%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }
}

/// Aplica el tema a la ventana. `preferredColorScheme` no cambia las hojas que
/// ya están abiertas, como Personalización, ni vuelve bien a «Sistema».
struct WindowAppearance: UIViewRepresentable {
    let appearance: String

    static func style(_ appearance: String) -> UIUserInterfaceStyle {
        switch appearance {
        case "dark": return .dark
        case "light": return .light
        default: return .unspecified
        }
    }

    func makeUIView(context: Context) -> StyleView { StyleView() }
    func updateUIView(_ view: StyleView, context: Context) { view.style = Self.style(appearance) }

    final class StyleView: UIView {
        var style = UIUserInterfaceStyle.unspecified { didSet { apply() } }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }
        private func apply() {
            guard let window, window.overrideUserInterfaceStyle != style else { return }
            window.overrideUserInterfaceStyle = style
        }
    }
}

enum AppBackground: String, CaseIterable, Identifiable {
    case glow, aurora, plain, black
    var id: Self { self }
    var title: String {
        switch self {
        case .glow: return "Brillo"
        case .aurora: return "Aurora"
        case .plain: return "Liso"
        case .black: return "Negro puro"
        }
    }
    var usesColor: Bool { self == .glow || self == .aurora }

    /// Quien apagó «Color suave en el fondo» en versiones anteriores conserva el fondo liso.
    static func migrateLegacyPreference(_ defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: "design.background") == nil,
              defaults.object(forKey: "design.tintedBackground") as? Bool == false else { return }
        defaults.set(AppBackground.plain.rawValue, forKey: "design.background")
    }
}

/// Combinación de preferencias que se aplica de una vez. Solo escribe las claves que ya usa la app,
/// así los widgets y las demás pantallas siguen el tema sin conocerlo.
struct AppThemePreset: Identifiable, Equatable {
    let id: String
    let title: String
    let accent: String
    let customHex: String
    let appearance: String
    let background: AppBackground
    let cardStyle: AppCardStyle
    let typeface: AppTypeface

    var color: Color {
        if accent == "custom", let color = UIColor(hex: customHex) { return Color(color) }
        return AppAccent(rawValue: accent)?.color ?? .blue
    }

    static let all: [AppThemePreset] = [
        .init(id: "classic", title: "Clásico", accent: "blue", customHex: "", appearance: "system",
              background: .plain, cardStyle: .soft, typeface: .system),
        .init(id: "midnight", title: "Medianoche", accent: "custom", customHex: "7D7AFF", appearance: "dark",
              background: .aurora, cardStyle: .soft, typeface: .system),
        .init(id: "forest", title: "Bosque", accent: "custom", customHex: "2E9D5B", appearance: "system",
              background: .glow, cardStyle: .soft, typeface: .serif),
        .init(id: "sunset", title: "Atardecer", accent: "custom", customHex: "F2613F", appearance: "light",
              background: .aurora, cardStyle: .soft, typeface: .rounded),
        .init(id: "ocean", title: "Océano", accent: "custom", customHex: "0A84A8", appearance: "system",
              background: .aurora, cardStyle: .soft, typeface: .system),
        .init(id: "sakura", title: "Sakura", accent: "custom", customHex: "E0628E", appearance: "light",
              background: .glow, cardStyle: .soft, typeface: .rounded),
        .init(id: "graphite", title: "Grafito", accent: "custom", customHex: "5B6270", appearance: "system",
              background: .plain, cardStyle: .simple, typeface: .system),
        .init(id: "oled", title: "OLED", accent: "custom", customHex: "BF5AF2", appearance: "dark",
              background: .black, cardStyle: .soft, typeface: .rounded),
    ]

    func matches(accent: String, customHex: String, appearance: String, background: AppBackground,
                 cardStyle: AppCardStyle, typeface: AppTypeface) -> Bool {
        accent == self.accent
            && (self.accent != "custom" || customHex.uppercased() == self.customHex)
            && appearance == self.appearance
            && background == self.background
            && cardStyle == self.cardStyle
            && typeface == self.typeface
    }
}

extension Color {
    /// El mismo color con el tono girado; da el segundo color de la aurora.
    func hueShifted(by amount: CGFloat) -> Color {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(self).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else { return self }
        let shifted = (hue + amount).truncatingRemainder(dividingBy: 1)
        return Color(hue: shifted < 0 ? shifted + 1 : shifted, saturation: saturation, brightness: brightness, opacity: alpha)
    }
}
