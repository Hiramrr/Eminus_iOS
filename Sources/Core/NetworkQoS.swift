import Foundation

extension URLRequest {
    /// QoS de red según la prioridad de la tarea: lo que pidió la persona va primero,
    /// la actualización en segundo plano cede el ancho de banda.
    mutating func applyTaskQoS(_ priority: TaskPriority = Task.currentPriority) {
        networkServiceType = Self.serviceType(for: priority)
    }

    static func serviceType(for priority: TaskPriority) -> NetworkServiceType {
        if priority >= .userInitiated { return .responsiveData }
        if priority <= .background { return .background }
        return .default
    }
}
