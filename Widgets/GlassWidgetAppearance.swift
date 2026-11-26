import SwiftUI
import UIKit
import WidgetKit

extension GlassWidgetTheme {
    var secondary: Color { style == .highContrast ? .primary : .secondary }

    func accent(on background: UIColor, statusColor: UIColor? = nil) -> Color {
        guard style == .appAccent else { return .primary }
        let rgb = Self.rgb(accentHex) ?? 0x007AFF
        let color = statusColor ?? UIColor(red: Double(rgb >> 16) / 255,
                                           green: Double((rgb >> 8) & 255) / 255,
                                           blue: Double(rgb & 255) / 255, alpha: 1)
        return Color(uiColor: UIColor { traits in
            let backgroundLight = Self.luminance(Self.channels(background.resolvedColor(with: traits)))
            let original = Self.channels(color.resolvedColor(with: traits))
            let endpoint = SIMD3<Double>(repeating: backgroundLight > 0.179 ? 0 : 1)
            for step in 0...10 {
                let channels = original + (endpoint - original) * (Double(step) / 10)
                let light = Self.luminance(channels)
                if (max(light, backgroundLight) + 0.05) / (min(light, backgroundLight) + 0.05) >= 4.5 {
                    return UIColor(red: channels.x, green: channels.y, blue: channels.z, alpha: 1)
                }
            }
            return endpoint.x == 0 ? .black : .white
        })
    }

    private static func channels(_ color: UIColor) -> SIMD3<Double> {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        if color.getRed(&red, green: &green, blue: &blue, alpha: nil) {
            return SIMD3(Double(red), Double(green), Double(blue))
        }
        var white: CGFloat = 0
        color.getWhite(&white, alpha: nil)
        return SIMD3(repeating: Double(white))
    }

    private static func luminance(_ rgb: SIMD3<Double>) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb.x) + 0.7152 * linear(rgb.y) + 0.0722 * linear(rgb.z)
    }
}

struct GlassWidgetAccent: ViewModifier {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.isLuminanceReduced) private var luminanceReduced
    let theme: GlassWidgetTheme
    var background: UIColor = .systemBackground
    var statusColor: UIColor? = nil

    func body(content: Content) -> some View {
        content
            .foregroundStyle(renderingMode == .fullColor && !luminanceReduced
                             ? theme.accent(on: background, statusColor: statusColor) : .primary)
            .widgetAccentable(renderingMode == .accented && theme.style == .appAccent && !luminanceReduced)
    }
}
