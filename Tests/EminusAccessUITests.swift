import XCTest

final class EminusAccessUITests: XCTestCase {
    func testNativeLoginFieldsAndPasswordLifetime() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--public-login-check"]
        app.launch()
        let user = app.textFields["eminus-username"]
        let password = app.secureTextFields["eminus-password"]
        let submit = app.buttons["native-login-submit"]
        XCTAssertTrue(user.waitForExistence(timeout: 15))
        XCTAssertTrue(password.exists)
        XCTAssertFalse(submit.isEnabled)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
        XCTAssertFalse(app.webViews.firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'App no oficial'")).firstMatch.exists)
        user.tap()
        user.typeText("usuario.de.prueba")
        XCTAssertFalse(submit.isEnabled)
        password.tap()
        password.typeText("clave-ficticia-sin-envio")
        XCTAssertTrue(submit.isEnabled)
        XCTAssertFalse(app.webViews.firstMatch.exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "eminus-acceso-nativo"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.terminate()
        app.launch()
        XCTAssertTrue(user.waitForExistence(timeout: 10))
        XCTAssertFalse(submit.isEnabled)
        user.tap()
        user.typeText("usuario.de.prueba")
        XCTAssertFalse(submit.isEnabled)
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }
}
