import Foundation

extension CampusStore {
    /// Pendientes de la cuenta activa con sólo lo que necesitan widgets y avisos.
    var systemAgenda: GlassAgenda {
        guard signedIn, !account.isEmpty else { return .empty }
        let titles = coursesByID.mapValues(\.displayTitle)
        let items = agenda(.pending).map { activity in
            GlassAgendaItem(id: activity.id, title: activity.title,
                            course: titles[activity.courseID] ?? "",
                            deadline: activity.hasDeadline ? activity.deadline : nil)
        }
        return GlassAgenda(account: GlassAgenda.accountKey(account), updated: lastUpdated, items: items)
    }
}
