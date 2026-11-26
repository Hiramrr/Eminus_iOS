import EventKitUI
import SwiftUI

/// EventKitUI guarda solo si la persona pulsa Añadir. No pide acceso a sus calendarios.
struct DeliveryCalendarEditor: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let activity: Activity
    let course: String
    let account: String

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: { dismiss() }) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let editor = EKEventEditViewController()
        let eventStore = context.coordinator.eventStore
        editor.eventStore = eventStore
        editor.editViewDelegate = context.coordinator
        editor.event = Self.event(for: activity, course: course, account: account, store: eventStore)
        return editor
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) { }

    static func event(for activity: Activity, course: String, account: String, store: EKEventStore) -> EKEvent {
        let event = EKEvent(eventStore: store)
        event.title = "Entrega: " + activity.title
        event.startDate = activity.deadline
        event.endDate = activity.deadline.addingTimeInterval(15 * 60)
        event.notes = course + "\nFecha límite de entrega en Eminus."
        event.url = GlassLink.activity(account: account, id: activity.id).url
        event.addAlarm(EKAlarm(relativeOffset: -3600))
        return event
    }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let eventStore = EKEventStore()
        let dismiss: () -> Void
        init(dismiss: @escaping () -> Void) { self.dismiss = dismiss }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            dismiss()
        }
    }
}
