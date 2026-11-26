import SwiftUI
import UIKit

enum AppIconOption: String, CaseIterable, Identifiable {
    case blue
    case black
    case white

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blue: "Azul"
        case .black: "Negro"
        case .white: "Blanco"
        }
    }

    var alternateIconName: String? {
        switch self {
        case .blue: nil
        case .black: "AppIconBlack"
        case .white: "AppIconWhite"
        }
    }

    var previewImageName: String {
        "AppIconPreview-\(rawValue)"
    }

    var accessibilityIdentifier: String {
        "app-icon-\(rawValue)"
    }

    @MainActor
    static var current: AppIconOption {
        let name = UIApplication.shared.alternateIconName
        return allCases.first { $0.alternateIconName == name } ?? .blue
    }
}

private extension Notification.Name {
    static let appIconDidChange = Notification.Name("mx.hiram.EminusGlass.appIconDidChange")
}

struct AppIconRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var thumbnailSize = 28.0
    @State private var currentIcon: AppIconOption = .current

    private var rowLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
    }

    var body: some View {
        rowLayout {
            Text("Ícono de la app")
                .foregroundStyle(.primary)
            if !dynamicTypeSize.isAccessibilitySize {
                Spacer(minLength: 8)
            }
            HStack(spacing: 8) {
                Text(currentIcon.title)
                    .foregroundStyle(.secondary)
                AppIconThumbnail(option: currentIcon, size: thumbnailSize)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ícono de la app")
        .accessibilityValue(currentIcon.title)
        .accessibilityIdentifier("app-icon-row")
        .onAppear {
            currentIcon = .current
        }
        .onReceive(NotificationCenter.default.publisher(for: .appIconDidChange)) { notification in
            if let rawValue = notification.object as? String,
               let updated = AppIconOption(rawValue: rawValue) {
                currentIcon = updated
            } else {
                currentIcon = .current
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            currentIcon = .current
        }
    }
}

struct AppIconPicker: View {
    @Environment(\.appCardStyle) private var cardStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var iconSize = 68.0
    @State private var selectedIcon: AppIconOption = .current
    @State private var pendingIcon: AppIconOption?
    @State private var errorMessage: String?
    @State private var errorCount = 0

    private var supportsAlternateIcons: Bool {
        UIApplication.shared.supportsAlternateIcons
    }

    private var cellMinWidth: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 128 : 96
    }

    var body: some View {
        Form {
            if !supportsAlternateIcons {
                Section {
                    Label("Este dispositivo no permite cambiar el ícono de la app.", systemImage: "info.circle")
                        .foregroundStyle(.secondary)
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("app-icon-error")
                }
            }

            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: cellMinWidth), spacing: 12)], spacing: 14) {
                    ForEach(AppIconOption.allCases) { option in
                        iconCell(for: option)
                    }
                }
                .padding(.vertical, 6)
            } footer: {
                Text("El cambio se aplica en la pantalla de inicio.")
            }
        }
        .navigationTitle("Ícono de la app")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("app-icon-picker")
        .sensoryFeedback(.selection, trigger: selectedIcon)
        .sensoryFeedback(.error, trigger: errorCount)
        .onAppear {
            selectedIcon = .current
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            selectedIcon = .current
        }
    }

    private func iconCell(for option: AppIconOption) -> some View {
        let selected = selectedIcon == option
        let isApplying = pendingIcon == option
        let cellShape = RoundedRectangle(cornerRadius: cardStyle.nestedRadius, style: .continuous)

        return Button {
            select(option)
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    AppIconThumbnail(option: option, size: iconSize)
                        .opacity(isApplying ? 0.55 : 1)
                    if isApplying {
                        ProgressView()
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if selected && !isApplying {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .background(Circle().fill(.background).padding(2))
                            .offset(x: 5, y: -5)
                    }
                }

                Text(option.title)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.accentColor : .primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: cellShape)
            .overlay {
                if selected {
                    cellShape.strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1)
                }
            }
            .contentShape(cellShape)
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .disabled(!supportsAlternateIcons || pendingIcon != nil)
        .opacity(supportsAlternateIcons ? 1 : 0.6)
        .accessibilityLabel(option.title)
        .accessibilityValue(selected ? "Seleccionado" : "Sin seleccionar")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(option.accessibilityIdentifier)
    }

    private func select(_ option: AppIconOption) {
        guard supportsAlternateIcons, option != selectedIcon, pendingIcon == nil else { return }
        errorMessage = nil
        pendingIcon = option

        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(option.alternateIconName)
                selectedIcon = option
                NotificationCenter.default.post(name: .appIconDidChange, object: option.rawValue)
            } catch {
                selectedIcon = .current
                errorMessage = "No se pudo cambiar el ícono. Intenta de nuevo."
                errorCount += 1
            }
            pendingIcon = nil
        }
    }
}

private struct AppIconThumbnail: View {
    let option: AppIconOption
    let size: CGFloat

    private var cornerRadius: CGFloat {
        size * 0.225
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Image(option.previewImageName)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.12), radius: 3, y: 1.5)
    }
}
