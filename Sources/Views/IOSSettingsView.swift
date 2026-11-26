import SwiftUI
import UIKit
import UserNotifications

/// Avisos, widgets, Actividad en vivo y accesos del sistema.
struct IOSSettingsView: View {
    @Environment(CampusStore.self) private var store
    @Environment(IOSIntegration.self) private var ios
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var ios = ios
        Form {
            if store.isSample {
                Section {
                    Text("En el modo de ejemplo no se piden permisos ni se comparten entregas con widgets o avisos. Inicia sesión para configurarlos.")
                }
            }
            Group {
                if let error = ios.error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }
                notifications($ios.preferences)
                widgets($ios.preferences)
                liveActivity($ios.preferences)
                shortcuts
                background
            }
            .disabled(store.isSample)
        }
        .navigationTitle(AppDevice.isPad ? "Funciones de iPadOS" : "Funciones de iOS")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("ios-settings")
        .task(id: phase) {
            guard !store.isSample, phase == .active else { return }
            await ios.updateStatus()
        }
    }

    private func notifications(_ preferences: Binding<GlassPreferences>) -> some View {
        Section {
            LabeledContent("Permiso", value: permission)
            switch ios.authorization {
            case .notDetermined:
                Button("Permitir notificaciones") {
                    Task { await ios.requestNotifications() }
                }
            case .denied:
                Button("Abrir Ajustes de notificaciones") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            default:
                EmptyView()
            }
            Toggle("Recordar entregas", isOn: preferences.reminders)
                .disabled(!ios.canNotify)
                .accessibilityIdentifier("reminder-enabled")
            Group {
                Toggle("24 horas antes", isOn: preferences.dayBefore)
                Toggle("1 hora antes", isOn: preferences.hourBefore)
                Toggle("10 minutos antes", isOn: preferences.tenMinutesBefore)
            }
            .disabled(!ios.canNotify || !preferences.wrappedValue.reminders)
            Toggle("Número de pendientes en el icono", isOn: preferences.badge)
                .disabled(!ios.canNotify)
            LabeledContent("Avisos programados", value: "\(ios.scheduledCount)")
        } header: {
            Text("Notificaciones")
        } footer: {
            Text("Puedes abrir la entrega o posponer el aviso 15 minutos. Se programan hasta \(IOSIntegration.slotLimit), los más próximos primero.")
        }
    }

    private func widgets(_ preferences: Binding<GlassPreferences>) -> some View {
        Section {
            Toggle("Mostrar entregas en widgets", isOn: preferences.widgets)
                .accessibilityIdentifier("widget-enabled")
            Picker("Estilo de los widgets", selection: preferences.widgetStyle) {
                ForEach(GlassWidgetStyle.allCases) { style in
                    Text(style.title).tag(style)
                }
            }
        } header: {
            Text("Widgets")
        } footer: {
            if AppDevice.isPad {
                Text("Añádelo desde Inicio con Editar > Añadir widget. Incluye un tamaño extragrande en dos columnas.")
            } else {
                Text("Disponible en Inicio, pantalla bloqueada y En reposo. Al apagarlo, los widgets dejan de mostrar tus entregas.")
            }
        }
    }

    private func liveActivity(_ preferences: Binding<GlassPreferences>) -> some View {
        Section {
            Toggle("Próxima entrega en vivo", isOn: preferences.liveActivity)
                .disabled(AppDevice.isPad)
                .accessibilityIdentifier("live-activity-enabled")
            LabeledContent("Estado") {
                Text(AppDevice.isPad ? "No disponible en iPad" : ios.liveStatus).multilineTextAlignment(.trailing)
            }
            if !AppDevice.isPad, !ios.liveActivitiesEnabled {
                Button("Permitir Actividades en vivo en Ajustes") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        } header: {
            Text("Isla Dinámica y pantalla bloqueada")
        } footer: {
            if AppDevice.isPad {
                Text("iPadOS no muestra Actividades en vivo ni la Isla Dinámica.")
            } else {
                Text("Muestra la entrega que vence en las próximas 8 horas. iOS solo permite iniciarla con la app abierta y se cierra al entregarla o marcarla lista.")
            }
        }
    }

    private var shortcuts: some View {
        Section {
            Label("Di «Oye Siri, abre mi agenda en Eminus» o «abre mi próxima entrega en Eminus».", systemImage: "mic")
            Label("En Atajos, busca Eminus para usar Mi agenda, Próxima entrega o Mis cursos.", systemImage: "square.2.layers.3d")
            Label("En el Centro de control, toca Añadir un control y busca Eminus.", systemImage: "switch.2")
        } header: {
            Text("Siri, Atajos y Centro de control")
        }
    }

    private var background: some View {
        Section {
            LabeledContent("Estado") {
                Text(ios.backgroundStatus).multilineTextAlignment(.trailing)
            }
        } header: {
            Text("Actualización en segundo plano")
        } footer: {
            Text("iOS decide cuándo actualizar según el uso y la batería. Cerrar la app a la fuerza impide estas consultas.")
        }
    }

    private var permission: String {
        switch ios.authorization {
        case .authorized: "Permitidas"
        case .provisional: "Entrega discreta"
        case .ephemeral: "Temporales"
        case .denied: "Denegadas"
        case .notDetermined: "Sin pedir"
        @unknown default: "Desconocido"
        }
    }
}
