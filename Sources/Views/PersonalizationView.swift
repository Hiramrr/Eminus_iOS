import SwiftUI

struct PersonalizationView: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("accent") private var accent = "blue"
    @AppStorage("accent.customHex") private var customAccent = ""
    @AppStorage("profile.preferredName") private var preferredName = ""
    @AppStorage("design.cardStyle") private var cardStyle = AppCardStyle.soft
    @AppStorage("design.typeface") private var typeface = AppTypeface.system
    @AppStorage("design.background") private var background = AppBackground.plain
    @AppStorage("design.backgroundIntensity") private var backgroundIntensity = 1.0
    @AppStorage("startTab") private var startTab = AppTab.today
    @AppStorage("today.showSummary") private var showSummary = true
    @AppStorage("today.showClasses") private var showClasses = true
    @AppStorage("today.showNextDue") private var showNextDue = true
    @State private var resetCount = 0
    @State private var confirmReset = false

    private var isDefault: Bool {
        appearance == "system"
            && accent == "blue"
            && customAccent.isEmpty
            && preferredName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && cardStyle == .soft
            && typeface == .system
            && background == .plain
            && backgroundIntensity == 1
            && startTab == .today
            && showSummary == true
            && showClasses == true
            && showNextDue == true
    }

    private var selectedAccent: AppAccent? {
        AppAccent(rawValue: accent)
    }

    private var accentTitle: String {
        if accent == "custom", !customAccent.isEmpty { return "Personalizado" }
        return selectedAccent?.title ?? "Azul"
    }

    private var activePreset: AppThemePreset? {
        AppThemePreset.all.first {
            $0.matches(accent: accent, customHex: customAccent, appearance: appearance,
                       background: background, cardStyle: cardStyle, typeface: typeface)
        }
    }

    var body: some View {
        Form {
            Section {
                ThemePresetGrid(selected: activePreset) { apply($0) }
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            } header: {
                Text("Temas")
            } footer: {
                Text("Un tema cambia el color, el fondo, el estilo y la tipografía. Después puedes ajustar cada uno.")
            }

            Section {
                TextField("Nombre para el saludo", text: $preferredName, prompt: Text(store.firstName))
                    .textContentType(.nickname)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .accessibilityIdentifier("preferred-name")
            } header: {
                Text("Cómo quieres que te llame")
            } footer: {
                Text("Cambia el saludo de esta app. Tu nombre en Eminus y en la credencial se conserva. Déjalo vacío para usar el de Eminus.")
            }

            Section("Apariencia") {
                if dynamicTypeSize.isAccessibilitySize {
                    theme.pickerStyle(.menu)
                } else {
                    theme.pickerStyle(.segmented)
                }

                LabeledContent("Color de acento", value: accentTitle)
                    .accessibilityIdentifier("accent-picker")

                AccentColorGrid(selectedAccent: selectedAccent, identifierPrefix: "accent") { option in
                    accent = option.rawValue
                }

                ColorPicker("Elegir otro color", selection: Binding(
                    get: {
                        if accent == "custom", let color = UIColor(hex: customAccent) { return Color(color) }
                        return AppAccent(rawValue: accent)?.color ?? .blue
                    },
                    set: { color in customAccent = color.rgbHex; accent = "custom" }
                ), supportsOpacity: false)
                .accessibilityIdentifier("custom-accent-picker")

                NavigationLink { AppIconPicker() } label: { AppIconRow() }
                    .accessibilityIdentifier("app-icon-link")
            }

            Section {
                Picker("Estilo visual", selection: $cardStyle) {
                    ForEach(AppCardStyle.allCases) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("card-style-picker")
                Picker("Tipografía", selection: $typeface) {
                    ForEach(AppTypeface.allCases) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("typeface-picker")
                Picker("Fondo", selection: $background) {
                    ForEach(AppBackground.allCases) { Text($0.title).tag($0) }
                }
                .accessibilityIdentifier("background-picker")
                if background.usesColor {
                    LabeledContent {
                        Slider(value: $backgroundIntensity, in: 0.4...1.8, step: 0.2) {
                            Text("Intensidad del fondo")
                        } minimumValueLabel: {
                            Image(systemName: "circle.lefthalf.filled").imageScale(.small)
                        } maximumValueLabel: {
                            Image(systemName: "circle.fill").imageScale(.small)
                        }
                        .frame(maxWidth: 220)
                    } label: {
                        Text("Intensidad")
                    }
                    .disabled(cardStyle == .simple)
                    .accessibilityIdentifier("background-intensity")
                }
            } header: {
                Text("Diseño")
            } footer: {
                Text(designFooter)
            }

            Section("Vista previa") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Hola, \(greetingName)")
                        .displayFont(.title2)
                    Card(tint: .accentColor) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                IconBadge(symbol: "book.closed.fill", color: .accentColor, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Tu próxima actividad").font(.headline)
                                    Text("Elige cómo se ve tu agenda.")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            StatusChip(title: "Hoy, 23:59", symbol: "flame.fill", color: .orange)
                        }
                    }
                }
                .padding(16)
                .background { AmbientBackground(ignoresSafeArea: false) }
                .environment(\.appCardStyle, cardStyle)
                .fontDesign(typeface.design)
                .clipped()
                .accessibilityIdentifier("appearance-preview")
                .listRowInsets(EdgeInsets())
            }

            Section {
                Picker("Pantalla de inicio", selection: $startTab) {
                    ForEach(AppTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                            .accessibilityIdentifier("start-tab-\(tab.rawValue)")
                    }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("start-tab-picker")
            } footer: {
                Text("Se abrirá al iniciar la app. Los enlaces de actividades seguirán abriendo su detalle.")
            }

            Section {
                Toggle("Resumen de pendientes", isOn: $showSummary)
                    .accessibilityIdentifier("show-today-summary")
                Toggle("Clases de MiUV", isOn: $showClasses)
                    .accessibilityIdentifier("show-today-classes")
                Toggle("Siguiente entrega", isOn: $showNextDue)
                    .accessibilityIdentifier("show-today-next-due")
            } header: {
                Text("Mostrar en Hoy")
            } footer: {
                Text("La lista de actividades siempre aparece. El horario completo sigue disponible en MiUV.")
            }

            Section {
                Button("Restablecer personalización", role: .destructive) {
                    confirmReset = true
                }
                .disabled(isDefault)
                .accessibilityIdentifier("reset-personalization")
            } footer: {
                Text("Estas preferencias se guardan en este dispositivo.")
            }
        }
        .confirmationDialog("¿Restablecer personalización?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Restablecer", role: .destructive) {
                appearance = "system"
                accent = "blue"
                customAccent = ""
                preferredName = ""
                cardStyle = .soft
                typeface = .system
                background = .plain
                backgroundIntensity = 1
                startTab = .today
                showSummary = true
                showClasses = true
                showNextDue = true
                resetCount += 1
            }
            .accessibilityIdentifier("confirm-reset-personalization")
        } message: {
            Text("Volverán los colores, el estilo, la tipografía y el saludo originales.")
        }
        .sensoryFeedback(.selection, trigger: appearance)
        .sensoryFeedback(.selection, trigger: accent)
        .sensoryFeedback(.selection, trigger: cardStyle)
        .sensoryFeedback(.selection, trigger: typeface)
        .sensoryFeedback(.selection, trigger: background)
        .animation(.smooth, value: background)
        .sensoryFeedback(.success, trigger: resetCount)
        .navigationTitle("Personalización")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var designFooter: String {
        switch background {
        case .black: return "Negro puro usa fondo negro en modo oscuro para ahorrar batería en pantallas OLED. En modo claro se ve liso."
        case .aurora: return "Aurora mezcla tu color con dos tonos vecinos detrás del encabezado."
        default: return "Sencillo usa tarjetas rectas, colores planos y fondo sin color."
        }
    }

    private func apply(_ preset: AppThemePreset) {
        withAnimation(.smooth) {
            accent = preset.accent
            customAccent = preset.customHex
            appearance = preset.appearance
            background = preset.background
            cardStyle = preset.cardStyle
            typeface = preset.typeface
            backgroundIntensity = 1
        }
    }

    private var greetingName: String {
        let name = preferredName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? (store.firstName.isEmpty ? "estudiante" : store.firstName) : name
    }

    private var theme: some View {
        Picker("Tema", selection: $appearance) {
            Text("Sistema").tag("system")
            Text("Claro").tag("light")
            Text("Oscuro").tag("dark")
        }
        .accessibilityIdentifier("appearance")
    }
}

private struct ThemePresetGrid: View {
    let selected: AppThemePreset?
    let onSelect: (AppThemePreset) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
            ForEach(AppThemePreset.all) { preset in
                let isSelected = selected == preset
                Button { onSelect(preset) } label: {
                    VStack(spacing: 6) {
                        ThemeSwatch(preset: preset)
                            .frame(height: 64)
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(isSelected ? preset.color : Color.primary.opacity(0.08),
                                                  lineWidth: isSelected ? 2.5 : 1)
                            }
                            .overlay(alignment: .topTrailing) {
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 17, weight: .semibold))
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, preset.color)
                                        .padding(5)
                                }
                            }
                        Text(preset.title)
                            .font(.caption.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("Tema \(preset.title)")
                .accessibilityValue(isSelected ? "Seleccionado" : "Sin seleccionar")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("theme-\(preset.id)")
            }
        }
    }
}

/// Miniatura del tema: fondo, una tarjeta y una pastilla con su color.
private struct ThemeSwatch: View {
    @Environment(\.colorScheme) private var currentScheme
    let preset: AppThemePreset

    private var scheme: ColorScheme {
        switch preset.appearance {
        case "dark": return .dark
        case "light": return .light
        default: return currentScheme
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let radius: CGFloat = preset.cardStyle == .soft ? 6 : 2
        ZStack(alignment: .topLeading) {
            if preset.background == .black, scheme == .dark { Color.black } else { Color(.systemGroupedBackground) }
            if preset.cardStyle == .soft {
                switch preset.background {
                case .glow:
                    LinearGradient(colors: [preset.color.opacity(0.4), .clear], startPoint: .top, endPoint: .bottom)
                case .aurora:
                    RadialGradient(colors: [preset.color.opacity(0.5), .clear], center: .topLeading, startRadius: 0, endRadius: 70)
                    RadialGradient(colors: [preset.color.hueShifted(by: 0.12).opacity(0.4), .clear], center: .topTrailing, startRadius: 0, endRadius: 60)
                case .plain, .black:
                    EmptyView()
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Aa")
                    .font(.system(size: 13, weight: .bold, design: preset.typeface.design))
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
                    .frame(height: 14)
                    .overlay(alignment: .leading) {
                        Capsule().fill(preset.color).frame(width: 22, height: 5).padding(.leading, 5)
                    }
            }
            .padding(8)
        }
        .clipShape(shape)
        .environment(\.colorScheme, scheme)
        .accessibilityHidden(true)
    }
}
