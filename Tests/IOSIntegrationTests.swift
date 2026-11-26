import XCTest
import EventKit
import SwiftUI
@testable import Eminus

@MainActor
final class IOSIntegrationTests: XCTestCase {
    func testCustomAccentRoundTripAndCredentialLogo() {
        for hex in ["123456", "000000", "FFFFFF", "AA55CC"] {
            XCTAssertEqual(UIColor(hex: hex).map { Color($0).rgbHex }, hex)
        }
        XCTAssertNil(UIColor(hex: "invalid"))
        XCTAssertNotNil(UIImage(named: "UVLogo"))
    }

    func testAgendaAndReminderPolicy() throws {
        try checkGlassSystem()
    }

    func testCourseColorAndIconContrast() {
        var course = Course(id: "redes", title: "Redes", teacher: "", color: "123456")
        course.appearance = .init(symbol: "leaf", color: "FFFFFF")
        XCTAssertEqual(course.symbol, "leaf")
        XCTAssertEqual(course.tint.rgbHex, "FFFFFF")
        XCTAssertEqual(course.badgeForeground, .black)
        course.appearance?.color = "000000"
        XCTAssertEqual(course.badgeForeground, .white)
        course.appearance = nil
        XCTAssertEqual(course.symbol, "network")
        XCTAssertEqual(course.tint.rgbHex, "123456")
    }

    func testSnapshotTracksMarksAndSignOut() {
        let sample = CampusStore(sample: true)
        let snapshot = sample.systemAgenda
        XCTAssertEqual(snapshot.account, GlassAgenda.accountKey(sample.account))
        XCTAssertEqual(Set(snapshot.items.map(\.id)), Set(sample.agenda(.pending).map(\.id)))
        XCTAssertFalse(snapshot.items.contains { $0.id == "redes-quiz" })
        XCTAssertFalse(snapshot.items.contains { $0.id == "ingles-essay" })
        XCTAssertFalse(snapshot.items.contains { $0.id == "iot-propuesta" })
        XCTAssertNil(snapshot.items.first { $0.id == "iot-mqtt" }?.deadline)
        let item = sample.activitiesByID["iot-sensors"]!
        sample.toggleReady(item)
        XCTAssertFalse(sample.systemAgenda.items.contains { $0.id == item.id })
        sample.toggleReady(item)
        XCTAssertTrue(sample.systemAgenda.items.contains { $0.id == item.id })
        sample.toggleArchived(item)
        XCTAssertFalse(sample.systemAgenda.items.contains { $0.id == item.id })
        XCTAssertEqual(CampusStore().systemAgenda, .empty)
    }

    func testAppDeclaresSystemIntegrations() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "NSSupportsLiveActivities") as? Bool, true)
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String],
                       [IOSIntegration.refreshIdentifier])
        let urls = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        XCTAssertEqual(urls?.first?["CFBundleURLSchemes"] as? [String], ["eminusglass"])
    }

    func testCalendarEventKeepsDeadlineAndAccountLink() {
        let deadline = Date(timeIntervalSince1970: 1_800_000_000)
        let activity = Activity(id: "course-7", courseID: "course", title: "Reporte", deadline: deadline)
        let event = DeliveryCalendarEditor.event(for: activity, course: "Redes", account: "account-key", store: EKEventStore())
        XCTAssertEqual(event.title, "Entrega: Reporte")
        XCTAssertEqual(event.startDate, deadline)
        XCTAssertEqual(event.endDate, deadline.addingTimeInterval(900))
        XCTAssertEqual(event.alarms?.first?.relativeOffset, -3600)
        XCTAssertEqual(event.url.flatMap { GlassLink(url: $0) }, .activity(account: "account-key", id: "course-7"))
    }

    func testNotificationLinkUsesRestoredAgenda() {
        let ios = IOSIntegration.shared
        let previous = ios.lastAgenda
        let pending = ios.pendingURL
        defer {
            ios.restoreAgenda(previous ?? .empty)
            ios.pendingURL = pending
        }
        let item = GlassAgendaItem(id: "course-7", title: "Reporte", course: "Redes", deadline: .now.addingTimeInterval(3600))
        let agenda = GlassAgenda(account: "restored-account", updated: .now, items: [item])
        ios.restoreAgenda(agenda)
        ios.open(account: agenda.account, id: item.id, url: item.link(account: agenda.account).absoluteString)
        XCTAssertEqual(ios.pendingURL, item.link(account: agenda.account))
        ios.open(account: agenda.account, id: "removed", url: "")
        XCTAssertEqual(ios.pendingURL, GlassLink.today.url)
        XCTAssertTrue(NotificationInfo(account: agenda.account, id: item.id, url: "", deadline: item.deadline!.timeIntervalSince1970).matches(item))
        XCTAssertFalse(NotificationInfo(account: agenda.account, id: item.id, url: "", deadline: item.deadline!.timeIntervalSince1970 + 600).matches(item))
    }
}
