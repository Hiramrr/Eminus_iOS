import SwiftUI

struct CourseForumList: View {
    @Environment(CampusStore.self) private var store
    let courseID: String
    let items: [CampusResource]

    private var tint: Color { store.coursesByID[courseID]?.tint ?? .accentColor }

    var body: some View {
        ForEach(items) { forum in
            let count = forum.commentCount ?? (forum.responses.count + forum.responses.reduce(0) { $0 + $1.responses.count })
            let newCount = forum.newCommentCount ?? 0
            CourseCardLink {
                CourseForumThread(courseID: courseID, forum: forum)
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    CourseCardHeading(forum.title, symbol: "bubble.left.and.bubble.right", tint: tint)
                    Spacer(minLength: 4)
                    if newCount > 0 {
                        Circle()
                            .fill(tint)
                            .frame(width: 8, height: 8)
                            .padding(.top, 6)
                            .accessibilityLabel(newCount == 1 ? "1 comentario nuevo" : "\(newCount) comentarios nuevos")
                    }
                }
                CourseTextPreview(html: forum.text)
                HStack(spacing: 10) {
                    Label(
                        count == 0 ? "Sin comentarios" : (count == 1 ? "1 comentario" : "\(count) comentarios"),
                        systemImage: "text.bubble"
                    )
                    .foregroundStyle(.secondary)
                    if newCount > 0 {
                        Text(newCount == 1 ? "1 nuevo" : "\(newCount) nuevos")
                            .fontWeight(.semibold)
                            .foregroundStyle(tint)
                    }
                }
                .font(.caption)
            }
        }
    }
}

private struct CourseForumThread: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var request = CoursePageRequest<[CampusResource]>()
    @State private var compose = false
    @State private var revision = 0
    @State private var samplePosts: [CampusResource] = []
    let courseID: String
    let forum: CampusResource

    private var course: Course? { store.coursesByID[courseID] }
    private var tint: Color { course?.tint ?? .accentColor }

    var body: some View {
        CoursePageScroll(tint: tint) {
            Card {
                VStack(alignment: .leading, spacing: 16) {
                    CourseCardHeading(forum.title, symbol: "bubble.left.and.bubble.right", tint: tint, detail: true)
                    CourseResourceText(html: forum.text, link: forum.link)
                    CourseFileSection(item: forum)
                }
            }
            if let failure = request.failure {
                EmptyStateCard(
                    title: "No se pudieron cargar los comentarios",
                    symbol: "wifi.exclamationmark",
                    description: failure,
                    color: .orange,
                    actionTitle: "Reintentar",
                    actionSymbol: "arrow.clockwise"
                ) {
                    Task { await request.load(load) }
                }
            } else if request.value == nil {
                LoadingPlaceholder(title: "Cargando comentarios", style: .coursePage)
            }
            if let comments = request.value {
                let posts = comments + samplePosts
                let count = posts.count + posts.reduce(0) { $0 + $1.responses.count }
                SectionHeader(title: "Comentarios", count: count)
                if posts.isEmpty {
                    EmptyStateCard(
                        title: "Sin comentarios",
                        symbol: "bubble.left",
                        description: "Sé la primera persona en participar en este foro.",
                        color: tint
                    )
                } else {
                    ForEach(Array(posts.enumerated()), id: \.offset) { _, post in
                        comment(post).id(post.id)
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                compose = true
            } label: {
                Label("Escribir comentario", systemImage: "square.and.pencil")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 30)
            }
            .buttonStyle(.glassProminent)
            .tint(tint)
            .controlSize(.large)
            .hoverEffect(.lift)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .readableWidth(720)
        }
        .navigationTitle("Foro")
        .navigationSubtitle(course?.displayTitle ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Escribir comentario", systemImage: "square.and.pencil") { compose = true }
            }
        }
        .tint(tint)
        .task(id: revision) { await request.load(load) }
        .refreshable { await request.load(load) }
        .sheet(isPresented: $compose) {
            NativeComposer(
                title: "Comentar en el foro",
                contextLabel: "Foro: \(EminusText.plain(forum.title))",
                placeholder: "Escribe tu comentario…"
            ) { text in
                if store.isSample {
                    samplePosts.append(CoursePageSamples.post(text))
                } else {
                    guard let token = session.token else { throw EminusError.signedOut }
                    try await EminusAPI().comment(course: courseID, forum: forum.id, text: text, token: token)
                    revision += 1
                }
            }
        }
    }

    private func comment(_ item: CampusResource) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            CoursePost(item: item, fallbackAuthor: "Comentario")
            if !item.responses.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Capsule()
                        .fill(tint.opacity(0.32))
                        .frame(width: 2.5)
                        .padding(.vertical, 4)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(item.responses.enumerated()), id: \.offset) { _, reply in
                            CoursePost(item: reply, fallbackAuthor: "Respuesta")
                                .id(reply.id)
                                .accessibilityHint("Respuesta al comentario anterior")
                        }
                    }
                }
                .padding(.leading, textSize.isAccessibilitySize ? 6 : 16)
            }
        }
    }

    private func load() async throws -> [CampusResource] {
        if store.isSample { return forum.responses }
        guard let token = session.token else { throw EminusError.signedOut }
        return try await EminusAPI().comments(course: courseID, forum: forum.id, token: token)
    }
}

struct CourseInbox: View {
    @Environment(CampusStore.self) private var store
    let courseID: String
    let items: [CampusResource]

    private var tint: Color { store.coursesByID[courseID]?.tint ?? .accentColor }

    var body: some View {
        ForEach(items) { item in
            let identity = CoursePostIdentity(item, fallback: "Remitente sin identificar")
            let unread = item.unread || (store.isSample && CoursePageSamples.unreadMessageID == item.id)
            CourseCardLink {
                CourseMessageThread(courseID: courseID, message: item)
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    if unread {
                        Circle()
                            .fill(tint)
                            .frame(width: 8, height: 8)
                            .padding(.top, 7)
                            .accessibilityLabel("Sin leer")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(EminusText.plain(item.title))
                            .font(unread ? .headline.bold() : .headline)
                            .foregroundStyle(.primary)
                        HStack(spacing: 6) {
                            Text(identity.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if let date = identity.date {
                                Text("·").foregroundStyle(.tertiary)
                                Text(date)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
                CourseTextPreview(html: item.text)
                CourseAttachmentCount(count: item.files.count)
            }
        }
    }
}

private struct CourseMessageThread: View {
    @Environment(CampusStore.self) private var store
    @Environment(EminusSession.self) private var session
    @State private var request = CoursePageRequest<CampusResource>()
    @State private var reply = false
    @State private var revision = 0
    @State private var sampleReplies: [CampusResource] = []
    let courseID: String
    let message: CampusResource

    private var course: Course? { store.coursesByID[courseID] }
    private var tint: Color { course?.tint ?? .accentColor }

    var body: some View {
        let item = request.value ?? message
        let responses = item.responses + sampleReplies
        let sender = CoursePostIdentity(item, fallback: "Destinatario")
        CoursePageScroll(tint: tint) {
            Card {
                VStack(alignment: .leading, spacing: 16) {
                    Text(EminusText.plain(item.title))
                        .displayFont(.title2)
                        .accessibilityAddTraits(.isHeader)
                    CoursePost(item: item, fallbackAuthor: "Remitente sin identificar", inCard: false)
                }
            }
            if let failure = request.failure {
                EmptyStateCard(
                    title: "No se pudo cargar el mensaje",
                    symbol: "wifi.exclamationmark",
                    description: failure,
                    color: .orange,
                    actionTitle: "Reintentar",
                    actionSymbol: "arrow.clockwise"
                ) {
                    Task { await request.load(load) }
                }
            } else if request.value == nil && !store.isSample {
                LoadingPlaceholder(title: "Cargando conversación", style: .coursePage)
            }
            if !responses.isEmpty {
                SectionHeader(title: "Respuestas", count: responses.count)
                HStack(alignment: .top, spacing: 10) {
                    Capsule()
                        .fill(tint.opacity(0.32))
                        .frame(width: 2.5)
                        .padding(.vertical, 4)
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(responses.enumerated()), id: \.offset) { _, response in
                            CoursePost(item: response, fallbackAuthor: "Respuesta").id(response.id)
                        }
                    }
                }
                .padding(.leading, 8)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if item.replyTo != nil {
                Button {
                    reply = true
                } label: {
                    Label("Responder", systemImage: "arrowshape.turn.up.left")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.glassProminent)
                .tint(tint)
                .controlSize(.large)
                .hoverEffect(.lift)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .readableWidth(720)
            }
        }
        .navigationTitle("Mensaje")
        .navigationSubtitle(course?.displayTitle ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if item.replyTo != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Responder", systemImage: "square.and.pencil") { reply = true }
                }
            }
        }
        .tint(tint)
        .task(id: revision) { await request.load(load) }
        .refreshable { await request.load(load) }
        .sheet(isPresented: $reply) {
            NativeComposer(
                title: "Responder mensaje",
                contextLabel: "Para: \(sender.name)",
                placeholder: "Escribe tu respuesta…"
            ) { text in
                if store.isSample {
                    sampleReplies.append(CoursePageSamples.post(text))
                } else {
                    guard let token = session.token else { throw EminusError.signedOut }
                    try await EminusAPI().reply(to: item, text: text, token: token)
                    revision += 1
                }
            }
        }
    }

    private func load() async throws -> CampusResource {
        if store.isSample { return message }
        guard let token = session.token else { throw EminusError.signedOut }
        var item = try await EminusAPI().message(id: message.id, token: token)
        if item.subtitle.isEmpty { item.subtitle = message.subtitle }
        if item.title == "Mensaje" { item.title = message.title }
        return item
    }
}

private struct CoursePost: View {
    let item: CampusResource
    let fallbackAuthor: String
    var inCard = true

    var body: some View {
        if inCard { Card { content } }
        else { content }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            CourseSenderHeader(identity: CoursePostIdentity(item, fallback: fallbackAuthor))
            CourseResourceText(html: item.text, link: item.link)
            CourseFileSection(item: item, showTitle: false)
        }
    }
}

private struct CourseSenderHeader: View {
    let identity: CoursePostIdentity

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Avatar(name: identity.name, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(identity.name).font(.subheadline.weight(.semibold))
                if let date = identity.date {
                    Text(date).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct CoursePostIdentity {
    let name: String
    let date: String?

    init(_ item: CampusResource, fallback: String) {
        let parts = item.subtitle.components(separatedBy: " · ")
        if parts.count == 2, let date = courseDate(parts[1]) {
            name = parts[0].isEmpty ? fallback : parts[0]
            self.date = DueFormat.recent(date)
        } else if let date = courseDate(item.subtitle) {
            name = fallback
            self.date = DueFormat.recent(date)
        } else {
            name = item.subtitle.isEmpty ? fallback : item.subtitle
            date = nil
        }
    }
}
