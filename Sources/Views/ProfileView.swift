import SwiftUI

/// Hoja de Perfil y ajustes: en iPad usa `NavigationSplitView`; en iPhone, `NavigationStack`.
struct ProfileSheetView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if sizeClass == .regular && !dynamicTypeSize.isAccessibilitySize {
            ProfileSplitView()
                .presentationSizing(.page)
        } else {
            NavigationStack { ProfileView() }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}

private enum ProfileDestination: String, CaseIterable, Identifiable {
    case personalization
    case iosSettings
    var id: Self { self }
}

private struct ProfileSplitView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(MiUVStore.self) private var miuv
    @Environment(\.dismiss) private var dismiss
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var selection: ProfileDestination? = .personalization
    @State private var confirmLogout = false
    @State private var refreshed = 0

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(selection: $selection) {
                Section {
                    ProfileHeaderView()
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                }

                Section {
                    ProfileRowLabel(title: "Personalización", symbol: "paintpalette.fill", color: .purple)
                        .tag(ProfileDestination.personalization)
                        .accessibilityIdentifier("personalization-link")
                    ProfileRowLabel(
                        title: AppDevice.isPad ? "Funciones de iPadOS" : "Funciones de iOS",
                        symbol: AppDevice.isPad ? "apps.ipad" : "apps.iphone",
                        color: .blue
                    )
                    .tag(ProfileDestination.iosSettings)
                    .accessibilityIdentifier("ios-settings-link")
                }

                ProfileRefreshSection(refreshed: $refreshed)

                if !store.isSample {
                    Section {
                        ProfileSessionRows(confirmLogout: $confirmLogout)
                    } footer: {
                        Text("Cierra la sesión de Eminus en esta app y borra los datos de Eminus y MiUV y la contraseña guardados.")
                    }
                }
            }
            .navigationTitle("Perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                        .accessibilityIdentifier("close-settings")
                }
            }
        } detail: {
            switch selection ?? .personalization {
            case .personalization:
                PersonalizationView()
            case .iosSettings:
                IOSSettingsView()
            }
        }
        .navigationSplitViewStyle(.balanced)
        .sensoryFeedback(.impact(weight: .light), trigger: refreshed)
        .sensoryFeedback(.selection, trigger: selection)
        .confirmationDialog("¿Cerrar sesión?", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("Cerrar sesión", role: .destructive) {
                dismiss()
                store.forget()
                miuv.forget()
                Task { await session.logout() }
            }
        } message: {
            Text("Tendrás que escribir tu usuario y contraseña de nuevo.")
        }
    }
}

struct ProfileView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(MiUVStore.self) private var miuv
    @Environment(\.dismiss) private var dismiss
    @State private var confirmLogout = false
    @State private var refreshed = 0

    var body: some View {
        Form {
            Section {
                ProfileHeaderView()
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            }

            Section {
                NavigationLink {
                    PersonalizationView()
                } label: {
                    ProfileRowLabel(title: "Personalización", symbol: "paintpalette.fill", color: .purple)
                }
                .accessibilityIdentifier("personalization-link")
                NavigationLink {
                    IOSSettingsView()
                } label: {
                    ProfileRowLabel(
                        title: AppDevice.isPad ? "Funciones de iPadOS" : "Funciones de iOS",
                        symbol: AppDevice.isPad ? "apps.ipad" : "apps.iphone",
                        color: .blue
                    )
                }
                .accessibilityIdentifier("ios-settings-link")
            }

            ProfileRefreshSection(refreshed: $refreshed)

            if !store.isSample {
                Section {
                    ProfileSessionRows(confirmLogout: $confirmLogout)
                } footer: {
                    Text("Cierra la sesión de Eminus en esta app y borra los datos de Eminus y MiUV y la contraseña guardados.")
                }
            }
        }
        .animation(.smooth, value: store.displayName)
        .sensoryFeedback(.impact(weight: .light), trigger: refreshed)
        .navigationTitle("Perfil")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Listo") { dismiss() }.accessibilityIdentifier("close-settings")
            }
        }
        .confirmationDialog("¿Cerrar sesión?", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("Cerrar sesión", role: .destructive) {
                dismiss()
                store.forget()
                miuv.forget()
                Task { await session.logout() }
            }
        } message: {
            Text("Tendrás que escribir tu usuario y contraseña de nuevo.")
        }
    }
}

private struct ProfileRefreshSection: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Binding var refreshed: Int

    var body: some View {
        Section {
            Button {
                refreshed += 1
                Task { await refreshCampus(store, session) }
            } label: {
                HStack(spacing: 12) {
                    ProfileRowLabel(
                        title: store.loading ? "Actualizando…" : "Actualizar ahora",
                        symbol: "arrow.clockwise",
                        color: .teal
                    )
                    Spacer()
                    if store.loading {
                        ProgressView()
                    } else if let updated = store.lastUpdated, store.syncError == nil {
                        Text(DueFormat.ago(updated))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .disabled(store.loading || store.isSample)

            if let error = store.syncError, !store.loading {
                HStack(spacing: 10) {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    Spacer(minLength: 8)
                    Button("Reintentar") {
                        refreshed += 1
                        Task { await refreshCampus(store, session) }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                }
            }
        } header: {
            Text("Datos")
        } footer: {
            Text("Las marcas de lista y archivada solo se guardan en este \(AppDevice.name).")
        }
    }
}

private struct ProfileRowLabel: View {
    let title: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 12) {
            IconBadge(symbol: symbol, color: color, size: 30, prominent: true)
            Text(title)
                .foregroundStyle(.primary)
        }
    }
}

private struct ProfileHeaderView: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session

    private var loadingProfile: Bool {
        store.displayName.isEmpty && (store.loading || session.isRenewing || session.token == nil)
    }

    var body: some View {
        let currentCourses = store.currentCourses.count
        let pendingCount = store.agenda(.pending).count

        Card(padding: 20, tint: .accentColor) {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 98, height: 98)
                    Avatar(name: store.displayName, photo: store.photo, size: 84)
                }
                // Sin perfil guardado: un marcador mientras responde Eminus.
                VStack(spacing: 4) {
                    Text(store.displayName.isEmpty ? (loadingProfile ? "Nombre de la cuenta" : "Mi cuenta") : store.displayName)
                        .displayFont(.title2)
                        .multilineTextAlignment(.center)
                        .redacted(reason: loadingProfile ? .placeholder : [])
                    if !store.username.isEmpty {
                        Text(store.username)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { headerPills(courses: currentCourses, pending: pendingCount) }
                    VStack(spacing: 6) { headerPills(courses: currentCourses, pending: pendingCount) }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func headerPills(courses: Int, pending: Int) -> some View {
        if store.isSample {
            InfoPill(text: "Modo de ejemplo", symbol: "sparkles", color: .orange)
        }
        if store.hasLoaded {
            InfoPill(text: "\(courses) \(courses == 1 ? "curso" : "cursos")", symbol: "books.vertical.fill", color: .accentColor)
            InfoPill(
                text: pending == 0 ? "Al día" : "\(pending) \(pending == 1 ? "pendiente" : "pendientes")",
                symbol: pending == 0 ? "checkmark.circle.fill" : "tray.full.fill",
                color: pending == 0 ? .green : .secondary
            )
        }
    }
}

private struct ProfileSessionRows: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Binding var confirmLogout: Bool

    private var sessionStatus: (text: String, symbol: String, color: Color) {
        if session.isRenewing { return ("Renovando la sesión…", "lock.rotation", .accentColor) }
        if session.token == nil { return ("Sin conexión. Se muestran los datos guardados", "wifi.exclamationmark", .orange) }
        return session.keepsSession
            ? ("Se renueva sola antes de que venza", "lock.rotation", .green)
            : ("Vence 2 horas después de entrar", "clock", .secondary)
    }

    var body: some View {
        HStack {
            Label {
                Text(sessionStatus.text)
                    .foregroundStyle(.secondary)
            } icon: {
                Image(systemName: sessionStatus.symbol)
                    .foregroundStyle(sessionStatus.color)
            }
            Spacer()
            if session.isRenewing { ProgressView() }
        }
        if session.token == nil, session.restoringToken != nil, !session.isRenewing {
            Button("Reconectar", systemImage: "arrow.clockwise") {
                Task { await refreshCampus(store, session) }
            }
        }
        Button("Cerrar sesión", role: .destructive) { confirmLogout = true }
            .accessibilityIdentifier("logout")
    }
}
