import SwiftUI
import WidgetKit

@main
struct GlassWidgets: WidgetBundle {
    var body: some Widget {
        GlassAgendaWidget()
        GlassDeliveryLiveActivity()
        GlassAgendaControl()
    }
}

struct GlassAgendaEntry: TimelineEntry {
    let date: Date
    let agenda: GlassAgenda
    var theme: GlassWidgetTheme = .fallback
}

struct GlassAgendaProvider: TimelineProvider {
    func placeholder(in context: Context) -> GlassAgendaEntry { sample() }
    func getSnapshot(in context: Context, completion: @escaping (GlassAgendaEntry) -> Void) {
        let theme = GlassSharedStore.loadWidgetTheme()
        completion(context.isPreview ? sample(theme: theme) : GlassAgendaEntry(date: .now, agenda: GlassSharedStore.load(), theme: theme))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<GlassAgendaEntry>) -> Void) {
        let agenda = GlassSharedStore.load()
        let theme = GlassSharedStore.loadWidgetTheme()
        let now = Date.now
        completion(Timeline(entries: agenda.timelineDates(now: now).map { GlassAgendaEntry(date: $0, agenda: agenda, theme: theme) },
                            policy: .after(now.addingTimeInterval(30 * 60))))
    }
    private func sample(theme: GlassWidgetTheme = .fallback) -> GlassAgendaEntry {
        GlassAgendaEntry(date: .now, agenda: GlassAgenda(account: "preview", updated: .now, items: [
            GlassAgendaItem(id: "preview", title: "Reporte de sensores y actuadores", course: "Internet de las Cosas",
                            deadline: .now.addingTimeInterval(3 * 3600)),
            GlassAgendaItem(id: "preview-2", title: "Práctica de subneteo", course: "Redes de Computadoras II",
                            deadline: .now.addingTimeInterval(26 * 3600)),
            GlassAgendaItem(id: "preview-3", title: "Normalización hasta 3FN", course: "Bases de Datos",
                            deadline: .now.addingTimeInterval(3 * 86400)),
            GlassAgendaItem(id: "preview-4", title: "Problemario de integrales", course: "Cálculo Multivariable",
                            deadline: .now.addingTimeInterval(5 * 86400)),
            GlassAgendaItem(id: "preview-5", title: "Mapa conceptual de MQTT", course: "Internet de las Cosas", deadline: nil)
        ]), theme: theme)
    }
}

struct GlassAgendaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GlassAgenda", provider: GlassAgendaProvider()) { entry in
            GlassAgendaWidgetView(entry: entry)
                .containerBackground(Color(.systemBackground), for: .widget)
                .environment(\.locale, Locale(identifier: "es_MX"))
        }
        .configurationDisplayName("Agenda de Eminus")
        .description("Pendientes y próxima entrega. Toca una actividad para abrirla.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

private struct GlassAgendaWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: GlassAgendaEntry
    private var pending: [GlassAgendaItem] { entry.agenda.pending(at: entry.date) }
    private var next: GlassAgendaItem? { entry.agenda.upcoming(at: entry.date).first }
    private var destination: URL { next?.link(account: entry.agenda.account) ?? GlassLink.today.url }

    var body: some View {
        Group {
            if entry.agenda.account.isEmpty {
                empty
            } else {
                switch family {
                case .accessoryInline:
                    if let next, let deadline = next.deadline {
                        Text("\(next.title) · \(deadline, style: .time)")
                    } else { Label("\(pending.count) pendientes", systemImage: "checklist") }
                case .accessoryCircular:
                    VStack(spacing: 0) {
                        Image(systemName: "checklist")
                        Text("\(pending.count)").font(.title2.bold().monospacedDigit())
                    }.modifier(GlassWidgetAccent(theme: entry.theme))
                case .accessoryRectangular:
                    VStack(alignment: .leading, spacing: 2) {
                        Text(next == nil ? "Eminus" : "Próxima entrega")
                            .font(.caption.weight(.semibold)).modifier(GlassWidgetAccent(theme: entry.theme))
                        if let next, let deadline = next.deadline {
                            Text(next.title).font(.headline).lineLimit(1)
                            Text(deadline, style: .relative).font(.caption)
                        } else { Text("\(pending.count) pendientes").font(.headline) }
                    }
                case .systemSmall: small
                default: agenda
                }
            }
        }
        .privacySensitive()
        .widgetURL(destination)
    }

    @ViewBuilder private var empty: some View {
        if family == .accessoryCircular {
            Image(systemName: "graduationcap")
                .accessibilityLabel("Abre Eminus").widgetAccentable()
        } else if family == .accessoryInline {
            Label("Abre Eminus", systemImage: "graduationcap")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Label("Eminus", systemImage: "graduationcap")
                    .font(.headline).widgetAccentable()
                Text("Abre la app para mostrar tu agenda.").font(.caption).foregroundStyle(entry.theme.secondary)
            }
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("\(pending.count) pendientes", systemImage: "checklist")
                .font(.caption.weight(.semibold)).modifier(GlassWidgetAccent(theme: entry.theme))
            if let next, let deadline = next.deadline {
                Text(next.title).font(.headline).lineLimit(3)
                Spacer(minLength: 0)
                Text(next.course).font(.caption).foregroundStyle(entry.theme.secondary).lineLimit(1)
                Text(deadline, style: .relative).font(.caption.weight(.semibold).monospacedDigit())
            } else {
                Text(pending.isEmpty ? "Todo al día" : "Revisa tu agenda").font(.headline)
                Spacer(minLength: 0)
                Text(pending.isEmpty ? "Sin entregas pendientes" : "Hay actividades vencidas o sin fecha.")
                    .font(.caption).foregroundStyle(entry.theme.secondary)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var agenda: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Eminus", systemImage: "graduationcap")
                    .font(.subheadline.weight(.semibold)).modifier(GlassWidgetAccent(theme: entry.theme))
                Spacer()
                Text("\(pending.count) pendientes").font(.caption).foregroundStyle(entry.theme.secondary)
            }
            if pending.isEmpty {
                Spacer(minLength: 0)
                Label("Todo al día", systemImage: "checkmark.circle").font(.headline)
                Text("No tienes entregas pendientes.").font(.caption).foregroundStyle(entry.theme.secondary)
                Spacer(minLength: 0)
            } else {
                // La próxima entrega aparece primero, seguida de los pendientes por fecha.
                let ordered = next.map { item in [item] + pending.filter { $0.id != item.id } } ?? pending
                // El tamaño extragrande de iPad reparte diez entregas en dos columnas.
                let wide = family == .systemExtraLarge
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .top), count: wide ? 2 : 1),
                          alignment: .leading, spacing: 8) {
                    ForEach(Array(ordered.prefix(wide ? 10 : family == .systemLarge ? 5 : 2))) { item in
                        Link(destination: item.link(account: entry.agenda.account)) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                                    Text(item.course).font(.caption).foregroundStyle(entry.theme.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                                if let deadline = item.deadline {
                                    VStack(alignment: .trailing, spacing: 2) {
                                        if deadline < entry.date {
                                            Text("Vencida").modifier(GlassWidgetAccent(theme: entry.theme, statusColor: .systemRed))
                                        } else {
                                            Text(deadline.formatted(.dateTime.day().month(.abbreviated)))
                                                .foregroundStyle(entry.theme.secondary)
                                        }
                                        Text(deadline, style: .time).foregroundStyle(entry.theme.secondary)
                                    }.font(.caption2.monospacedDigit())
                                } else { Text("Sin fecha").font(.caption2).foregroundStyle(entry.theme.secondary) }
                            }.padding(.vertical, 2)
                        }.buttonStyle(.plain)
                    }
                }
            }
            Spacer(minLength: 0)
            if family == .systemLarge || family == .systemExtraLarge, let updated = entry.agenda.updated {
                Text("Actualizado \(updated, style: .relative)")
                    .font(.caption2).foregroundStyle(entry.theme.secondary)
            }
        }
    }
}

struct GlassAgendaControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "GlassOpenAgenda") {
            ControlWidgetButton(action: OpenGlassIntent(target: .today)) {
                Label("Mi agenda", systemImage: "checklist")
            }
        }
        .displayName("Agenda de Eminus")
        .description("Abre tu agenda desde el Centro de control, bloqueo o botón de acción.")
    }
}
