import ActivityKit
import Foundation

struct GlassDeliveryAttributes: ActivityAttributes {
    let account: String
    struct ContentState: Codable, Hashable {
        let item: GlassAgendaItem
        let moreCount: Int
        var theme: GlassWidgetTheme? = nil
    }
}
