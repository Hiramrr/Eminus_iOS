import SwiftUI

/// Acceso nativo. La contraseña vive solo en este formulario hasta que
/// `EminusSession.signIn` termina; después se borra.
struct LoginView: View {
    @Environment(EminusSession.self) private var session
    @State private var user = ""
    @State private var password = ""
    @State private var signingIn = false
    @State private var cancelling = false
    @State private var failure: String?
    @State private var loginTask: Task<Void, Never>?
    @State private var keepSession = true
    @State private var showPassword = false
    @FocusState private var field: Field?
    private enum Field { case user, password }

    private var canSignIn: Bool {
        !user.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !signingIn
    }

    var body: some View {
        ZStack {
            LoginBackground()
            ScrollView {
                VStack(spacing: 28) {
                    Spacer(minLength: 24)
                    brand
                    form
                    Text("La app solo se conecta a eminus.uv.mx y no tiene servidor propio.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
                .containerRelativeFrame(.vertical, alignment: .center)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .environment(\.colorScheme, .dark)
        .onChange(of: user) { _, _ in
            if failure != nil || session.notice != nil {
                failure = nil
                session.notice = nil
            }
        }
        .onChange(of: password) { _, _ in
            if failure != nil || session.notice != nil {
                failure = nil
                session.notice = nil
            }
        }
        .onDisappear { loginTask?.cancel(); password = "" }
    }

    private var brand: some View {
        VStack(spacing: 14) {
            Image(systemName: "graduationcap.fill")
                .font(.system(size: 38, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 84, height: 84)
                .glassEffect(.regular.tint(.white.opacity(0.08)), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            VStack(spacing: 4) {
                Text("Eminus")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Para estudiantes de la Universidad Veracruzana")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.75))
            }
            Label("App no oficial. No la publica la UV.", systemImage: "info.circle")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .glassEffect(.regular.tint(.white.opacity(0.05)), in: Capsule())
        }
        .accessibilityElement(children: .combine)
    }

    private var form: some View {
        VStack(spacing: 14) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Usuario o matrícula")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.leading, 34)
                    HStack(spacing: 12) {
                        Image(systemName: "person.fill").foregroundStyle(.secondary).frame(width: 22)
                        TextField("zs12345678", text: $user)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .submitLabel(.next)
                            .focused($field, equals: .user)
                            .onSubmit { field = .password }
                            .accessibilityLabel("Usuario o matrícula")
                            .accessibilityIdentifier("eminus-username")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Divider().padding(.leading, 50)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Contraseña")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.leading, 34)
                    HStack(spacing: 12) {
                        Image(systemName: "lock.fill").foregroundStyle(.secondary).frame(width: 22)
                        Group {
                            if showPassword { TextField("Tu contraseña", text: $password) }
                            else { SecureField("Tu contraseña", text: $password) }
                        }
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($field, equals: .password)
                        .onSubmit { signIn() }
                        .privacySensitive()
                        .accessibilityLabel("Contraseña")
                        .accessibilityIdentifier("eminus-password")
                        Button {
                            showPassword.toggle()
                            field = .password
                        } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                                .contentTransition(.symbolEffect(.replace))
                                .frame(width: 44, height: 44)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)
                        .accessibilityLabel(showPassword ? "Ocultar contraseña" : "Mostrar contraseña")
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 6)
                .padding(.vertical, 8)
            }
            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .disabled(signingIn)

            Toggle(isOn: $keepSession) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mantener sesión iniciada").font(.subheadline.weight(.medium))
                    Text("Guarda tu contraseña en el llavero de este \(AppDevice.name) para renovar la sesión sola.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tint(Color(red: 0.16, green: 0.45, blue: 0.95))
            .padding(.horizontal, 4)
            .disabled(signingIn)
            .accessibilityIdentifier("keep-session")

            if let failure = failure ?? session.notice {
                Label(failure, systemImage: "exclamationmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.55))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .accessibilityIdentifier("native-login-error")
            }

            Button(action: signIn) {
                HStack(spacing: 10) {
                    if signingIn { ProgressView().tint(.white) }
                    Text(cancelling ? "Cancelando…" : signingIn ? "Entrando…" : "Iniciar sesión")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: 30)
            }
            .buttonStyle(.glassProminent)
            .tint(Color(red: 0.16, green: 0.45, blue: 0.95))
            .controlSize(.large)
            .hoverEffect(.lift)
            .disabled(!canSignIn)
            .accessibilityIdentifier("native-login-submit")

            if signingIn {
                Button("Cancelar", role: .cancel) { cancelling = true; loginTask?.cancel() }
                    .foregroundStyle(.white.opacity(0.8))
                    .disabled(cancelling)
            }
        }
        .padding(18)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .animation(.snappy, value: failure)
        .animation(.snappy, value: signingIn)
        .sensoryFeedback(.error, trigger: failure) { _, new in new != nil }
    }

    private func signIn() {
        guard canSignIn else { return }
        field = nil; failure = nil; session.notice = nil; signingIn = true
        loginTask = Task {
            defer { signingIn = false; cancelling = false }
            do {
                try await session.signIn(user: user, password: password, keepSession: keepSession)
                password = ""
            } catch is CancellationError {
            } catch { failure = error.localizedDescription }
        }
    }
}

/// Azul y verde de la Universidad Veracruzana sobre un fondo oscuro.
private struct LoginBackground: View {
    var body: some View {
        MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5, 0], [1, 0],
            [0, 0.5], [0.6, 0.45], [1, 0.5],
            [0, 1], [0.5, 1], [1, 1]
        ], colors: [
            Color(red: 0.05, green: 0.14, blue: 0.38), Color(red: 0.09, green: 0.32, blue: 0.62), Color(red: 0.05, green: 0.20, blue: 0.45),
            Color(red: 0.04, green: 0.10, blue: 0.26), Color(red: 0.10, green: 0.42, blue: 0.55), Color(red: 0.08, green: 0.48, blue: 0.36),
            Color(red: 0.02, green: 0.05, blue: 0.14), Color(red: 0.03, green: 0.12, blue: 0.22), Color(red: 0.06, green: 0.30, blue: 0.24)
        ])
        .ignoresSafeArea()
    }
}
