import SwiftUI

struct CourseAppearanceEditor: View {
    @Environment(CampusStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var iconCellSize = 52.0
    let course: Course
    @State private var appearance: Course.Appearance
    @State private var saved = 0

    private static let icons: [(symbol: String, title: String)] = [
        ("book.closed", "Libro"),
        ("books.vertical", "Libros"),
        ("graduationcap", "Estudios"),
        ("pencil.and.ruler", "Dibujo técnico"),
        ("network", "Redes"),
        ("cylinder.split.1x2", "Datos"),
        ("chevron.left.forwardslash.chevron.right", "Programación"),
        ("desktopcomputer", "Computación"),
        ("function", "Matemáticas"),
        ("chart.bar.xaxis", "Estadística"),
        ("bolt", "Electricidad"),
        ("flask", "Laboratorio"),
        ("atom", "Ciencia"),
        ("character.book.closed", "Idiomas"),
        ("cpu", "Electrónica"),
        ("lock.shield", "Seguridad"),
        ("paintbrush", "Arte"),
        ("cross.case", "Salud"),
        ("chart.line.uptrend.xyaxis", "Economía"),
        ("doc.text.magnifyingglass", "Investigación"),
        ("building.columns", "Humanidades"),
        ("globe.americas", "Geografía"),
        ("leaf", "Medio ambiente"),
        ("music.note", "Música")
    ]

    init(course: Course) {
        self.course = course
        _appearance = State(initialValue: course.appearance ?? .init())
    }

    private var initialAppearance: Course.Appearance {
        course.appearance ?? .init()
    }

    private var hasChanges: Bool {
        appearance != initialAppearance
    }

    private var isDefault: Bool {
        appearance.symbol == nil && appearance.color == nil
    }

    private var preview: Course {
        var result = course
        result.appearance = appearance
        return result
    }

    private var iconTitle: String {
        guard let symbol = appearance.symbol else { return "Icono automático" }
        return Self.icons.first { $0.symbol == symbol }?.title ?? "Icono personalizado"
    }

    private var colorTitle: String {
        guard let color = appearance.color else { return "Color original" }
        return AppAccent.allCases.first { $0.color.rgbHex == color }?.title ?? "Color personalizado"
    }

    private var selectedAccent: AppAccent? {
        guard let hex = appearance.color else { return nil }
        return AppAccent.allCases.first { $0.color.rgbHex == hex }
    }

    private var previewLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    previewLayout {
                        CourseBadge(course: preview, size: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(course.displayTitle).font(.headline)
                            Text("\(iconTitle) · \(colorTitle)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Vista previa de \(course.displayTitle)")
                    .accessibilityValue("\(iconTitle), \(colorTitle)")
                    .accessibilityIdentifier("course-appearance-preview")
                }

                Section("Color") {
                    Button { appearance.color = nil } label: {
                        HStack {
                            Text("Usar color original")
                            Spacer()
                            if appearance.color == nil { Image(systemName: "checkmark") }
                        }
                    }
                    .accessibilityIdentifier("course-color-original")

                    AccentColorGrid(selectedAccent: selectedAccent, identifierPrefix: "course-color") { option in
                        appearance.color = option.color.rgbHex
                    }

                    ColorPicker("Elegir otro color", selection: Binding(
                        get: { preview.tint },
                        set: { appearance.color = $0.rgbHex }
                    ), supportsOpacity: false)
                    .accessibilityIdentifier("course-custom-color")
                }

                Section("Icono") {
                    Button { appearance.symbol = nil } label: {
                        HStack {
                            Label("Automático", systemImage: course.automaticSymbol)
                            Spacer()
                            if appearance.symbol == nil { Image(systemName: "checkmark") }
                        }
                    }
                    .accessibilityIdentifier("course-icon-automatic")

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: iconCellSize))], spacing: 8) {
                        ForEach(Self.icons, id: \.symbol) { icon in
                            let selected = appearance.symbol == icon.symbol
                            let cellShape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)
                            Button { appearance.symbol = icon.symbol } label: {
                                Image(systemName: icon.symbol)
                                    .font(.title2)
                                    .frame(maxWidth: .infinity, minHeight: iconCellSize)
                                    .foregroundStyle(selected ? Color.accentColor : .primary)
                                    .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: cellShape)
                                    .overlay(alignment: .topTrailing) {
                                        if selected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 14, weight: .semibold))
                                                .padding(2)
                                        }
                                    }
                                    .contentShape(cellShape)
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                            .accessibilityLabel(icon.title)
                            .accessibilityValue(selected ? "Seleccionado" : "Sin seleccionar")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .accessibilityIdentifier("course-icon-\(icon.symbol)")
                        }
                    }
                }

                Section {
                    Button("Restablecer icono y color") { appearance = .init() }
                        .disabled(isDefault)
                        .accessibilityIdentifier("reset-course-appearance")
                } footer: {
                    Text("Se guarda en este dispositivo para tu cuenta. No cambia el curso en Eminus.")
                }
            }
            .navigationTitle("Icono y color")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        saved += 1
                        store.setAppearance(appearance, for: course.id)
                        dismiss()
                    }
                    .disabled(!hasChanges)
                    .accessibilityIdentifier("save-course-appearance")
                }
            }
        }
        .interactiveDismissDisabled(hasChanges)
        .sensoryFeedback(.selection, trigger: appearance.color)
        .sensoryFeedback(.selection, trigger: appearance.symbol)
        .sensoryFeedback(.success, trigger: saved)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
