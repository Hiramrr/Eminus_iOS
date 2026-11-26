import ActivityKit
import SwiftUI
import UIKit
import WidgetKit

struct GlassDeliveryLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GlassDeliveryAttributes.self) { context in
            GlassDeliveryLockView(context: context)
                .activityBackgroundTint(Color(.secondarySystemBackground))
                .activitySystemActionForegroundColor(.primary)
                .widgetURL(context.state.item.link(account: context.attributes.account))
                .environment(\.locale, Locale(identifier: "es_MX"))
        } dynamicIsland: { context in
            let state = context.state
            let theme = state.theme ?? .fallback
            let expired = context.isStale || (state.item.deadline ?? .distantPast) <= .now
            let statusColor: UIColor? = expired ? .systemOrange : nil
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: expired ? "clock.badge.exclamationmark" : "graduationcap.fill")
                        .modifier(GlassWidgetAccent(theme: theme, background: .black, statusColor: statusColor))
                        .font(.title2)
                        .accessibilityLabel(expired ? "Plazo terminado" : "Próxima entrega")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    GlassCountdown(deadline: state.item.deadline, expired: expired)
                        .font(.title3.bold().monospacedDigit()).frame(maxWidth: 110)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(state.item.title).font(.headline).lineLimit(2)
                        Text(state.item.course).font(.caption).foregroundStyle(theme.secondary).lineLimit(1)
                        if state.moreCount > 0 {
                            Text("\(state.moreCount) más en las próximas 8 h").font(.caption2).foregroundStyle(theme.secondary)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).privacySensitive()
                }
            } compactLeading: {
                Image(systemName: expired ? "exclamationmark" : "graduationcap.fill")
                    .modifier(GlassWidgetAccent(theme: theme, background: .black, statusColor: statusColor))
            } compactTrailing: {
                GlassCountdown(deadline: state.item.deadline, expired: expired)
                    .font(.caption2.monospacedDigit()).frame(width: 54)
            } minimal: {
                Image(systemName: expired ? "exclamationmark" : "graduationcap.fill")
                    .modifier(GlassWidgetAccent(theme: theme, background: .black, statusColor: statusColor))
                    .accessibilityLabel(expired ? "Plazo terminado" : "Entrega próxima")
            }
            .keylineTint(theme.style == .appAccent ? theme.accent(on: .black) : nil)
            .widgetURL(state.item.link(account: context.attributes.account))
        }
        .supplementalActivityFamilies([.small, .medium])
    }
}

private struct GlassDeliveryLockView: View {
    @Environment(\.activityFamily) private var family
    let context: ActivityViewContext<GlassDeliveryAttributes>
    var body: some View {
        let item = context.state.item
        let theme = context.state.theme ?? .fallback
        let expired = context.isStale || (item.deadline ?? .distantPast) <= .now
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(expired ? "Plazo terminado" : "Próxima entrega", systemImage: "graduationcap")
                    .font(.caption.weight(.semibold))
                    .modifier(GlassWidgetAccent(theme: theme, background: .secondarySystemBackground,
                                                statusColor: expired ? .systemOrange : nil))
                Spacer(minLength: 4)
                GlassCountdown(deadline: item.deadline, expired: expired)
                    .font(.headline.monospacedDigit()).frame(maxWidth: 110, alignment: .trailing)
            }
            Text(item.title).font(.headline).lineLimit(family == .small ? 1 : 2)
            if family != .small {
                HStack {
                    Text(item.course).lineLimit(1)
                    Spacer(minLength: 4)
                    if let deadline = item.deadline { Text(deadline, style: .time) }
                }.font(.caption).foregroundStyle(theme.secondary)
                if context.state.moreCount > 0 {
                    Text("\(context.state.moreCount) entregas más en 8 h").font(.caption2).foregroundStyle(theme.secondary)
                }
            }
        }
        .privacySensitive()
        .padding(16)
    }
}

private struct GlassCountdown: View {
    let deadline: Date?
    let expired: Bool
    var body: some View {
        let now = Date.now
        if let deadline, !expired, deadline > now {
            Text(timerInterval: now...deadline, countsDown: true)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityLabel("Tiempo para entregar")
        } else { Text("Venció") }
    }
}
