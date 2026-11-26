import ActivityKit
import BackgroundTasks
import Foundation
import Observation
import UIKit
import UserNotifications
import WidgetKit

/// Widgets, recordatorios, Actividad en vivo y actualización en segundo plano.
/// Recibe la agenda pendiente ya filtrada; nunca pide permisos por su cuenta.
@MainActor
@Observable
final class IOSIntegration {
    static let shared = IOSIntegration()
    static let refreshIdentifier = "mx.hiram.EminusGlass.Experiment.refresh"
    /// iOS conserva hasta 64 avisos pendientes por app; se dejan algunos libres.
    static let slotLimit = 60
    static let snoozeDelay: TimeInterval = 15 * 60
    private static let category = GlassNotificationID.category
    private static let prefix = GlassNotificationID.prefix
    private static let snoozePrefix = GlassNotificationID.snoozePrefix
    private static let liveStates: [ActivityState] = [.active, .stale, .pending]

    var preferences: GlassPreferences {
        didSet {
            guard preferences != oldValue else { return }
            do {
                defaults.set(try JSONEncoder().encode(preferences), forKey: Self.preferencesKey)
            } catch {
                self.error = "No se pudieron guardar las preferencias: \(error.localizedDescription)"
            }
            if preferences.widgetStyle != oldValue.widgetStyle { refreshWidgetTheme() }
        }
    }
    /// Enlace `eminusglass://` que la interfaz debe abrir.
    var pendingURL: URL?
    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    private(set) var scheduledCount = 0
    private(set) var liveStatus = "Sin consultar todavía."
    private(set) var liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
    private(set) var backgroundStatus = "Sin consultar todavía."
    private(set) var error: String?
    private(set) var isUpdating = false

    /// Última agenda real sincronizada, para validar las acciones de las notificaciones.
    @ObservationIgnored private(set) var lastAgenda: GlassAgenda?
    @ObservationIgnored private var snapshot: GlassAgenda?
    @ObservationIgnored private var syncedTheme: GlassWidgetTheme?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var refreshError: String?
    /// Actividades que terminó la app; las demás las quitó la persona o el sistema.
    @ObservationIgnored private var endedByApp: Set<String> = []
    @ObservationIgnored private var watched: Set<String> = []
    /// Entregas cuya Actividad en vivo se quitó, con su fecha límite, para no volver a mostrarlas.
    @ObservationIgnored private var dismissed: [String: Double]
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let center = UNUserNotificationCenter.current()

    private static let preferencesKey = "glassIOSPreferences"
    private static let dismissedKey = "glassDismissedLiveActivities"

    private init() {
        let data = UserDefaults.standard.data(forKey: Self.preferencesKey)
        preferences = data.flatMap { try? JSONDecoder().decode(GlassPreferences.self, from: $0) } ?? GlassPreferences()
        dismissed = UserDefaults.standard.dictionary(forKey: Self.dismissedKey) as? [String: Double] ?? [:]
        _ = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: defaults, queue: nil) { [weak self] _ in
            Task { @MainActor in self?.refreshWidgetTheme() }
        }
    }

    var canNotify: Bool { Self.allows(authorization) }

    static func allows(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    // MARK: sincronización

    /// Aplica la agenda a widgets, avisos y Actividad en vivo. Una llamada nueva
    /// invalida la anterior, que se detiene antes de tocar otra cosa.
    func synchronize(_ agenda: GlassAgenda) async {
        generation += 1
        let mine = generation
        let previous = running
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, mine == self.generation else { return }
            await self.apply(agenda, generation: mine)
        }
        running = task
        // Salir de una vista no debe dejar la agenda de avisos a medio actualizar.
        await task.value
    }

    private func current(_ mine: Int) -> Bool { mine == generation }

    /// Disponible antes de recibir una acción de notificación al arrancar, incluso sin widgets.
    func restoreAgenda(_ agenda: GlassAgenda) { lastAgenda = agenda }

    private func apply(_ agenda: GlassAgenda, generation mine: Int) async {
        isUpdating = true
        defer { if mine == generation { isUpdating = false } }
        let hasData = !agenda.account.isEmpty
        lastAgenda = agenda
        var problems: [String] = []

        // Widgets: sólo se reescriben y recargan si cambió lo que muestran.
        let shown = preferences.widgets && hasData ? agenda : .empty
        if snapshot == nil { snapshot = GlassSharedStore.load() }
        var reloadWidgets = false
        if shown != snapshot {
            do {
                try GlassSharedStore.save(shown)
                snapshot = shown
                reloadWidgets = true
            } catch {
                problems.append("No se pudieron actualizar los widgets: \(error.localizedDescription)")
            }
        }
        let theme = widgetTheme
        syncedTheme = theme
        do {
            if try publishWidgetTheme(theme) { reloadWidgets = true }
        } catch {
            problems.append("No se pudo actualizar el estilo de los widgets: \(error.localizedDescription)")
        }
        if reloadWidgets { WidgetCenter.shared.reloadAllTimelines() }

        await refreshAuthorization()
        guard current(mine) else { return }
        if let problem = await applyNotifications(agenda, hasData: hasData, generation: mine) { problems.append(problem) }
        guard current(mine) else { return }
        if let problem = await applyBadge(agenda, hasData: hasData) { problems.append(problem) }
        guard current(mine) else { return }
        if let problem = await applyLiveActivity(agenda, hasData: hasData, generation: mine) { problems.append(problem) }
        guard current(mine) else { return }

        if !hasData {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshIdentifier)
            refreshError = nil
        }
        await refreshBackgroundStatus()
        guard current(mine) else { return }
        if let refreshError { problems.append(refreshError) }
        error = problems.isEmpty ? nil : problems.joined(separator: "\n")
    }

    private var widgetTheme: GlassWidgetTheme {
        let accent = defaults.string(forKey: "accent") ?? "blue"
        let custom = defaults.string(forKey: "accent.customHex") ?? ""
        let hex = accent == "custom" && GlassWidgetTheme.rgb(custom) != nil
            ? custom.uppercased() : (AppAccent(rawValue: accent) ?? .blue).color.rgbHex
        return GlassWidgetTheme(accentHex: hex, style: preferences.widgetStyle)
    }

    private func publishWidgetTheme(_ theme: GlassWidgetTheme) throws -> Bool {
        let account = lastAgenda?.account ?? ""
        let enabled = preferences.widgets && !account.isEmpty && snapshot?.account == account
        return try GlassSharedStore.saveWidgetTheme(enabled ? theme : nil)
    }

    private func refreshWidgetTheme() {
        guard snapshot != nil, let account = lastAgenda?.account, !account.isEmpty else { return }
        let theme = widgetTheme
        guard theme != syncedTheme else { return }
        syncedTheme = theme
        do {
            if try publishWidgetTheme(theme) { WidgetCenter.shared.reloadAllTimelines() }
        } catch {
            self.error = "No se pudo actualizar el estilo de los widgets: \(error.localizedDescription)"
        }

        guard preferences.liveActivity else { return }
        let previous = running
        let mine = generation
        running = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, self.current(mine), self.lastAgenda?.account == account,
                  self.syncedTheme == theme, self.preferences.liveActivity else { return }
            for activity in ActivityKit.Activity<GlassDeliveryAttributes>.activities where activity.attributes.account == account {
                guard self.current(mine), self.syncedTheme == theme else { return }
                guard Self.liveStates.contains(activity.activityState) else { continue }
                let content = activity.content
                var state = content.state
                guard state.theme != theme else { continue }
                state.theme = theme
                await activity.update(.init(state: state, staleDate: content.staleDate, relevanceScore: content.relevanceScore))
            }
        }
    }

    /// Pide permiso sólo cuando la persona lo solicita desde Ajustes.
    func requestNotifications() async {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorization()
            if granted { preferences.reminders = true }
            error = granted ? nil : "iOS no permitió las notificaciones. Puedes activarlas en Ajustes."
        } catch {
            self.error = "No se pudo pedir permiso para notificar: \(error.localizedDescription)"
            await refreshAuthorization()
        }
        if let lastAgenda { await synchronize(lastAgenda) }
    }

    /// Lee permisos, avisos programados y Actividad en vivo sin cambiar nada.
    func updateStatus() async {
        await refreshAuthorization()
        let pending = await center.pendingNotificationRequests()
        scheduledCount = pending.filter { $0.identifier.hasPrefix(Self.prefix) }.count
        liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        liveStatus = describeLive(agenda: lastAgenda ?? .empty, now: .now)
        await refreshBackgroundStatus()
    }

    func consumeOpenRequest() {
        guard let url = GlassSharedStore.consumeOpenRequest(), GlassLink(url: url) != nil else { return }
        pendingURL = url
    }

    private func refreshAuthorization() async {
        let settings = await center.notificationSettings()
        authorization = settings.authorizationStatus
    }

    // MARK: notificaciones

    private func applyNotifications(_ agenda: GlassAgenda, hasData: Bool, generation mine: Int) async -> String? {
        let now = Date.now
        let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.prefix) }
        let delivered = await center.deliveredNotifications().filter { $0.request.identifier.hasPrefix(Self.prefix) }
        guard current(mine) else { return nil }

        let upcoming = Dictionary(agenda.upcoming(at: now).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let listed = Dictionary(agenda.pending(at: now).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let enabled = hasData && preferences.reminders && canNotify

        // Pospuestos que siguen valiendo: misma cuenta, entrega pendiente y mismo plazo.
        var kept: [UNNotificationRequest] = []
        if enabled {
            for request in pending where request.identifier.hasPrefix(Self.snoozePrefix) {
                guard let info = NotificationInfo(request.content.userInfo), info.account == agenda.account,
                      let item = upcoming[info.id], info.matches(item),
                      let fire = Self.fireDate(request), fire > now, fire <= item.deadline!,
                      !kept.contains(where: { NotificationInfo($0.content.userInfo)?.id == info.id }) else { continue }
                kept.append(request)
            }
        }
        let plan = enabled
            ? GlassReminder.plan(agenda: agenda, offsets: preferences.offsets, now: now, limit: Self.slotLimit - kept.count)
            : []
        let wanted = Dictionary(plan.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var unchanged: Set<String> = Set(kept.map(\.identifier))
        for request in pending where !request.identifier.hasPrefix(Self.snoozePrefix) {
            if let reminder = wanted[request.identifier], Self.same(request, reminder, account: agenda.account) {
                unchanged.insert(request.identifier)
            }
        }
        let stale = pending.map(\.identifier).filter { !unchanged.contains($0) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }

        // Avisos ya mostrados de otra cuenta, entregas que salieron de la agenda o con otro plazo.
        let obsolete = delivered.filter { notification in
            guard hasData, let info = NotificationInfo(notification.request.content.userInfo),
                  info.account == agenda.account, let item = listed[info.id] else { return true }
            return !info.matches(item)
        }.map(\.request.identifier)
        if !obsolete.isEmpty { center.removeDeliveredNotifications(withIdentifiers: obsolete) }

        var failures: [String] = []
        for reminder in plan where !unchanged.contains(reminder.id) {
            guard current(mine) else { return nil }
            let request = Self.request(reminder, account: agenda.account)
            do { try await center.add(request) } catch { failures.append(error.localizedDescription) }
        }
        guard current(mine) else { return nil }
        scheduledCount = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.prefix) }.count
        guard let first = failures.first else { return nil }
        return "No se programaron \(failures.count) recordatorios: \(first)"
    }

    private func applyBadge(_ agenda: GlassAgenda, hasData: Bool) async -> String? {
        let count = hasData && preferences.badge && canNotify ? agenda.pending(at: .now).count : 0
        // Sin permiso no hay globo que limpiar; evita un error en cada sincronización.
        guard count > 0 || authorization != .notDetermined else { return nil }
        do {
            try await center.setBadgeCount(count)
            return nil
        } catch {
            return "No se pudo actualizar el número del icono: \(error.localizedDescription)"
        }
    }

    /// Pospone 15 minutos un aviso de una entrega que sigue pendiente.
    func snooze(account: String, id: String, deadline: Double) async {
        let previous = running
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            await self.applySnooze(account: account, id: id, deadline: deadline)
        }
        running = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private func applySnooze(account: String, id: String, deadline: Double) async {
        await refreshAuthorization()
        guard !Task.isCancelled else { return }
        let now = Date.now
        let agenda = referenceAgenda
        guard preferences.reminders, canNotify, !agenda.account.isEmpty, account == agenda.account,
              let item = agenda.upcoming(at: now).first(where: { $0.id == id }),
              NotificationInfo(account: account, id: id, url: "", deadline: deadline).matches(item) else {
            error = "No se pospuso el aviso: la entrega ya no está pendiente o los recordatorios están apagados."
            return
        }
        let fire = min(item.deadline!, now.addingTimeInterval(Self.snoozeDelay))
        guard fire.timeIntervalSince(now) >= 1 else { return }
        let identifier = Self.snoozeIdentifier(item.id)
        // El mismo identificador reemplaza al aviso pospuesto anterior de esa entrega.
        let others = await center.pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(Self.prefix) && $0.identifier != identifier }
        guard !Task.isCancelled, preferences.reminders else { return }
        if others.count >= Self.slotLimit {
            let regular = others.filter { !$0.identifier.hasPrefix(Self.snoozePrefix) }
                .sorted { (Self.fireDate($0) ?? .distantFuture) > (Self.fireDate($1) ?? .distantFuture) }
            let extra = others.count - Self.slotLimit + 1
            guard regular.count >= extra else {
                error = "No se pospuso el aviso: ya hay \(Self.slotLimit) avisos programados."
                return
            }
            center.removePendingNotificationRequests(withIdentifiers: regular.prefix(extra).map(\.identifier))
        }
        let content = Self.content(item, account: agenda.account, note: "Recordatorio pospuesto")
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: Self.trigger(fire))
        do {
            try await center.add(request)
            guard !Task.isCancelled else { return }
            scheduledCount = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(Self.prefix) }.count
        } catch {
            self.error = "No se pospuso el aviso: \(error.localizedDescription)"
        }
    }

    /// Abre la entrega de una notificación si pertenece a la cuenta y la agenda actuales.
    func open(account: String, id: String, url: String) {
        let agenda = referenceAgenda
        guard !agenda.account.isEmpty else {
            // Al abrir la app desde el aviso todavía no hay agenda; la interfaz valida la cuenta.
            if let link = URL(string: url), GlassLink(url: link) == .activity(account: account, id: id) { pendingURL = link }
            else { pendingURL = GlassLink.today.url }
            return
        }
        guard account == agenda.account else {
            pendingURL = GlassLink.today.url
            error = "Ese aviso pertenece a otra cuenta de Eminus."
            return
        }
        pendingURL = agenda.items.first { $0.id == id }?.link(account: agenda.account) ?? GlassLink.today.url
    }

    private var referenceAgenda: GlassAgenda { lastAgenda ?? GlassSharedStore.load() }

    private static func snoozeIdentifier(_ id: String) -> String { snoozePrefix + GlassAgenda.accountKey(id) }

    private static func request(_ reminder: GlassReminder, account: String) -> UNNotificationRequest {
        let note: String = switch reminder.minutes {
        case 1440: "Vence en 24 horas"
        case 60: "Vence en 1 hora"
        case 10: "Vence en 10 minutos"
        default: "Vence en \(reminder.minutes) min"
        }
        return UNNotificationRequest(identifier: reminder.id, content: content(reminder.item, account: account, note: note),
                                     trigger: trigger(reminder.fireDate))
    }

    private static func content(_ item: GlassAgendaItem, account: String, note: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = body(item, note: note)
        content.sound = .default
        content.categoryIdentifier = category
        content.threadIdentifier = "glass.\(account)"
        content.userInfo = [
            "account": account,
            "id": item.id,
            "url": item.link(account: account).absoluteString,
            "deadline": item.deadline?.timeIntervalSince1970 ?? 0
        ]
        return content
    }

    private static func body(_ item: GlassAgendaItem, note: String) -> String {
        let when = item.deadline?.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened)
            .locale(Locale(identifier: "es_MX"))) ?? "sin fecha"
        let course = item.course.isEmpty ? "" : "\(item.course)\n"
        return "\(course)\(note) · \(when)"
    }

    private static func trigger(_ date: Date) -> UNCalendarNotificationTrigger {
        UNCalendarNotificationTrigger(dateMatching: GlassReminder.dateComponents(date), repeats: false)
    }

    private static func fireDate(_ request: UNNotificationRequest) -> Date? {
        guard let trigger = request.trigger as? UNCalendarNotificationTrigger else { return nil }
        return trigger.dateComponents.date
    }

    /// El aviso programado ya corresponde a la cuenta, entrega, plazo, texto y hora del plan.
    private static func same(_ request: UNNotificationRequest, _ reminder: GlassReminder, account: String) -> Bool {
        let expected = Self.request(reminder, account: account)
        guard let info = NotificationInfo(request.content.userInfo), info.account == account,
              info.matches(reminder.item), let fire = fireDate(request) else { return false }
        return abs(fire.timeIntervalSince(reminder.fireDate)) < 1
            && request.content.title == expected.content.title
            && request.content.body == expected.content.body
            && request.content.categoryIdentifier == category
    }

    // MARK: Actividad en vivo

    private func applyLiveActivity(_ agenda: GlassAgenda, hasData: Bool, generation mine: Int) async -> String? {
        let now = Date.now
        liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        pruneDismissed(now: now)
        let target = hasData && preferences.liveActivity ? agenda.liveItem(at: now) : nil
        let activities = ActivityKit.Activity<GlassDeliveryAttributes>.activities
        for activity in activities { watch(activity) }

        // Una actividad de la entrega actual que la persona ya quitó cuenta como descartada.
        if let target {
            for activity in activities where activity.attributes.account == agenda.account
                && activity.content.state.item.id == target.id
                && (activity.activityState == .dismissed || activity.activityState == .ended)
                && !endedByApp.contains(activity.id) {
                markDismissed(account: agenda.account, item: activity.content.state.item)
            }
        }

        let keep = target.flatMap { target in
            activities.first {
                $0.attributes.account == agenda.account && $0.content.state.item.id == target.id && Self.liveStates.contains($0.activityState)
            }
        }
        for activity in activities where activity.id != keep?.id && activity.activityState != .dismissed {
            endedByApp.insert(activity.id)
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard current(mine) else { return nil }
        defer { liveStatus = describeLive(agenda: agenda, now: now) }
        guard let target, let deadline = target.deadline else { return nil }

        let more = agenda.upcoming(at: now).filter {
            $0.id != target.id && $0.deadline!.timeIntervalSince(now) <= GlassAgenda.liveWindow
        }.count
        let state = GlassDeliveryAttributes.ContentState(item: target, moreCount: more, theme: widgetTheme)
        let content = ActivityKit.ActivityContent(state: state, staleDate: deadline)
        if let keep {
            if keep.content.state != state || keep.content.staleDate != deadline { await keep.update(content) }
            return nil
        }
        guard !isDismissed(account: agenda.account, item: target), liveActivitiesEnabled,
              UIApplication.shared.applicationState == .active else { return nil }
        do {
            let activity = try ActivityKit.Activity<GlassDeliveryAttributes>.request(
                attributes: GlassDeliveryAttributes(account: agenda.account), content: content, pushType: nil)
            watch(activity)
            return nil
        } catch {
            return "No se pudo mostrar la Actividad en vivo: \(error.localizedDescription)"
        }
    }

    private func watch(_ activity: ActivityKit.Activity<GlassDeliveryAttributes>) {
        guard watched.insert(activity.id).inserted else { return }
        Task { @MainActor [weak self] in
            for await state in activity.activityStateUpdates where state == .ended || state == .dismissed {
                guard let self else { return }
                self.watched.remove(activity.id)
                if self.endedByApp.remove(activity.id) == nil {
                    self.markDismissed(account: activity.attributes.account, item: activity.content.state.item)
                    self.liveStatus = self.describeLive(agenda: self.lastAgenda ?? .empty, now: .now)
                }
                return
            }
        }
    }

    private static func dismissKey(account: String, item: GlassAgendaItem) -> String {
        "\(account).\(item.id).\(Int(item.deadline?.timeIntervalSince1970 ?? 0))"
    }

    private func markDismissed(account: String, item: GlassAgendaItem) {
        dismissed[Self.dismissKey(account: account, item: item)] = item.deadline?.timeIntervalSince1970 ?? 0
        defaults.set(dismissed, forKey: Self.dismissedKey)
    }

    private func isDismissed(account: String, item: GlassAgendaItem) -> Bool {
        dismissed[Self.dismissKey(account: account, item: item)] != nil
    }

    private func pruneDismissed(now: Date) {
        let kept = dismissed.filter { $0.value > now.timeIntervalSince1970 }
        guard kept.count != dismissed.count else { return }
        dismissed = kept
        defaults.set(dismissed, forKey: Self.dismissedKey)
    }

    private func describeLive(agenda: GlassAgenda, now: Date) -> String {
        guard preferences.liveActivity else { return "Apagada en esta app." }
        guard !agenda.account.isEmpty else { return "Sin sesión de Eminus: no hay entregas que mostrar." }
        guard let target = agenda.liveItem(at: now) else { return "Sin entregas que venzan en las próximas 8 horas." }
        let time = target.deadline!.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Locale(identifier: "es_MX")))
        let shown = ActivityKit.Activity<GlassDeliveryAttributes>.activities.contains {
            $0.attributes.account == agenda.account && $0.content.state.item.id == target.id
                && ($0.activityState == .active || $0.activityState == .stale || $0.activityState == .pending)
        }
        if shown { return "Mostrando «\(target.title)», vence a las \(time)." }
        if isDismissed(account: agenda.account, item: target) {
            return "Quitaste «\(target.title)» de la pantalla. No se mostrará otra vez."
        }
        if !liveActivitiesEnabled { return "iOS tiene desactivadas las Actividades en vivo de Eminus." }
        return "Abre la app para mostrar «\(target.title)», vence a las \(time)."
    }

    // MARK: segundo plano

    /// Pide a iOS una consulta en unos 30 minutos. iOS decide cuándo la ejecuta.
    func scheduleRefresh() {
        let scheduler = BGTaskScheduler.shared
        scheduler.cancel(taskRequestWithIdentifier: Self.refreshIdentifier)
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshIdentifier)
        request.earliestBeginDate = .now.addingTimeInterval(30 * 60)
        do {
            try scheduler.submit(request)
            refreshError = nil
            backgroundStatus = "Programada para después de las \(Self.time(request.earliestBeginDate!)). iOS decide la hora exacta."
        } catch {
            refreshError = "No se pudo programar la actualización en segundo plano: \(error.localizedDescription)"
            backgroundStatus = refreshError!
            self.error = refreshError
        }
    }

    private func refreshBackgroundStatus() async {
        switch UIApplication.shared.backgroundRefreshStatus {
        case .denied:
            backgroundStatus = "Desactivada en Ajustes > General > Actualización en segundo plano."
            return
        case .restricted:
            backgroundStatus = "Restringida en este iPhone, por ejemplo por Modo de bajo consumo o un perfil."
            return
        default: break
        }
        let requests = await BGTaskScheduler.shared.pendingTaskRequests()
        if let request = requests.first(where: { $0.identifier == Self.refreshIdentifier }) {
            let after = request.earliestBeginDate.map { " después de las \(Self.time($0))" } ?? ""
            backgroundStatus = "Programada\(after). iOS decide la hora exacta."
        } else if let refreshError {
            backgroundStatus = refreshError
        } else {
            backgroundStatus = "Sin programar. Se programa al salir de la app con la sesión iniciada."
        }
    }

    private static func time(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Locale(identifier: "es_MX")))
    }
}

/// Identificadores de los avisos propios, legibles desde el delegado sin pasar por el actor principal.
enum GlassNotificationID {
    static let category = "GLASS_DELIVERY"
    static let openAction = "GLASS_OPEN"
    static let snoozeAction = "GLASS_SNOOZE"
    static let prefix = "glass."
    static let snoozePrefix = "glass.snooze."
}

/// Datos de `userInfo` de los avisos propios, extraídos como valores simples.
struct NotificationInfo: Hashable, Sendable {
    let account: String
    let id: String
    let url: String
    let deadline: Double

    init(account: String, id: String, url: String, deadline: Double) {
        self.account = account
        self.id = id
        self.url = url
        self.deadline = deadline
    }

    init?(_ info: [AnyHashable: Any]) {
        guard let account = info["account"] as? String, let id = info["id"] as? String else { return nil }
        self.init(account: account, id: id, url: info["url"] as? String ?? "",
                  deadline: (info["deadline"] as? NSNumber)?.doubleValue ?? 0)
    }

    func matches(_ item: GlassAgendaItem) -> Bool {
        item.id == id && abs((item.deadline?.timeIntervalSince1970 ?? 0) - deadline) < 1
    }
}

// MARK: delegado de la app

final class GlassAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let open = UNNotificationAction(identifier: GlassNotificationID.openAction, title: "Abrir", options: [.foreground])
        let snooze = UNNotificationAction(identifier: GlassNotificationID.snoozeAction, title: "Posponer 15 min", options: [])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: GlassNotificationID.category, actions: [open, snooze], intentIdentifiers: [], options: [])
        ])
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        let own = response.notification.request.identifier.hasPrefix(GlassNotificationID.prefix)
        let info = NotificationInfo(response.notification.request.content.userInfo)
        let done = Completion(completionHandler)
        Task { @MainActor in
            defer { done.call() }
            let arguments = ProcessInfo.processInfo.arguments
            guard !arguments.contains("--demo"), !arguments.contains("--public-login-check") else { return }
            guard own, let info else { return }
            switch action {
            case GlassNotificationID.snoozeAction:
                await IOSIntegration.shared.snooze(account: info.account, id: info.id, deadline: info.deadline)
            case UNNotificationDefaultActionIdentifier, GlassNotificationID.openAction:
                IOSIntegration.shared.open(account: info.account, id: info.id, url: info.url)
            default: break
            }
        }
    }
}

/// El sistema llama al cierre desde cualquier hilo; se invoca una sola vez al terminar.
private struct Completion: @unchecked Sendable {
    let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    func call() { handler() }
}
