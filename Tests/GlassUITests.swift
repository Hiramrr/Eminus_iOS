import XCTest
import CryptoKit

/// Recorridos con los datos de ejemplo (`--demo`). No usan red ni cuenta.
final class GlassUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--demo"]
        app.launch()
        app.open(URL(string: "eminusglass://today")!)
        XCTAssertTrue(app.buttons["next-due"].waitForExistence(timeout: 10))
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func reveal(_ item: XCUIElement) {
        for _ in 0..<14 {
            if item.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(item.isHittable)
    }

    private func goBack(_ times: Int = 1) {
        for _ in 0..<times {
            let back = app.navigationBars.firstMatch.buttons.element(boundBy: 0)
            XCTAssertTrue(back.waitForExistence(timeout: 3))
            back.tap()
        }
    }

    private func resetPersonalization() {
        let reset = app.buttons["reset-personalization"]
        reveal(reset)
        if reset.isEnabled {
            reset.tap()
            app.buttons["confirm-reset-personalization"].tap()
        }
        app.navigationBars["Personalización"].buttons["Perfil"].tap()
        app.buttons["personalization-link"].tap()
    }

    func testTodayAndActivity() {
        capture("01-hoy")
        app.swipeUp()
        capture("02-hoy-lista")
        app.buttons["activity-redes-subnets"].tap()
        let deliver = app.buttons["open-eminus-delivery"]
        XCTAssertTrue(deliver.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Práctica de subneteo VLSM"].exists)
        capture("03-actividad")
        deliver.tap()
        XCTAssertTrue(app.navigationBars["Mi entrega"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.textViews["Texto de entrega"].exists)
        XCTAssertFalse(app.buttons["native-delivery-send"].isEnabled)
        XCTAssertFalse(app.webViews.firstMatch.exists)
        capture("03b-entrega")
    }

    func testCourseActivitiesFiltersAndDetail() {
        app.tabBars.buttons["Cursos"].tap()
        app.buttons["course-iot"].tap()
        app.buttons["page-activities"].tap()
        let filter = app.segmentedControls["activities-filter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Cerrar"].exists)
        XCTAssertTrue(app.tabBars.buttons["Cursos"].isSelected)
        let list = app.scrollViews["activities-list"]
        XCTAssertTrue(list.buttons["activity-iot-sensors"].exists)
        capture("12-actividades")

        filter.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Entregadas")).firstMatch.tap()
        XCTAssertFalse(list.buttons["activity-iot-sensors"].exists)
        let submitted = list.buttons["activity-iot-propuesta"]
        XCTAssertTrue(submitted.exists)
        submitted.tap()
        XCTAssertTrue(app.buttons["open-eminus-delivery"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Calificación"].exists)
        XCTAssertFalse(app.buttons["toggle-ready"].exists)
        capture("13-actividad-calificada")
        app.navigationBars["Actividad"].buttons.element(boundBy: 0).tap()

        filter.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pendientes")).firstMatch.tap()
        XCTAssertFalse(submitted.exists)
        list.buttons["activity-iot-sensors"].tap()
        XCTAssertTrue(app.staticTexts["Archivos de apoyo"].waitForExistence(timeout: 5))
        capture("14-actividad-archivos")
        app.swipeUp()
        app.buttons["toggle-ready"].tap()
        app.swipeDown()
        XCTAssertTrue(app.staticTexts["Lista para enviar"].waitForExistence(timeout: 5))
        app.buttons["open-eminus-delivery"].tap()
        XCTAssertTrue(app.textViews["Texto de entrega"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["native-delivery-send"].isEnabled)
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testActivitiesTabKeepsItsNavigation() {
        let tab = app.tabBars.buttons["Actividades"]
        XCTAssertTrue(tab.exists)
        tab.tap()
        let filter = app.segmentedControls["activities-filter"]
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Actividades"].exists)
        XCTAssertFalse(app.buttons["Cerrar"].exists)
        capture("19-pestana-actividades")
        filter.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pendientes")).firstMatch.tap()
        app.swipeUp()
        app.buttons["activity-iot-sensors"].tap()
        XCTAssertTrue(app.buttons["open-eminus-delivery"].waitForExistence(timeout: 5))
        XCTAssertTrue(tab.isSelected)
        XCTAssertFalse(app.buttons["Cerrar"].exists)
        capture("20-actividad-como-pagina")
        app.tabBars.buttons["Cursos"].tap()
        XCTAssertTrue(app.buttons["course-iot"].waitForExistence(timeout: 5))
        tab.tap()
        XCTAssertTrue(app.navigationBars["Actividad"].waitForExistence(timeout: 5))
        app.navigationBars["Actividad"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        XCTAssertTrue(filter.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pendientes")).firstMatch.isSelected)
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testActivityWithLargeTextAndDarkAppearance() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-appearance", "dark"]
        app.launch()
        app.buttons["next-due"].tap()
        XCTAssertTrue(app.buttons["open-eminus-delivery"].waitForExistence(timeout: 5))
        capture("15-actividad-texto-grande-oscuro")
        app.buttons["open-eminus-delivery"].tap()
        XCTAssertTrue(app.textViews["Texto de entrega"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["native-delivery-send"].isEnabled)
        capture("16-entrega-texto-grande-oscuro")
        app.terminate()
    }

    func testActivitiesHideArchivedAndCollapseSubmitted() {
        app.tabBars.buttons["Actividades"].tap()
        let list = app.scrollViews["activities-list"]
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        let submitted = list.buttons["activity-iot-propuesta"]
        let toggle = list.buttons["toggle-submitted"]
        list.swipeUp()
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        // La preferencia se guarda entre aperturas: parte siempre de plegadas.
        if toggle.value as? String == "Visibles" { toggle.tap() }
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "Visibles")
        list.swipeUp()
        XCTAssertTrue(submitted.waitForExistence(timeout: 3))
        capture("21-entregadas-desplegadas")
        list.swipeDown()
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "Ocultas")
        list.swipeUp()
        XCTAssertFalse(submitted.waitForExistence(timeout: 2))
        list.swipeDown()
        let row = list.buttons["activity-iot-sensors"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1)
        app.buttons["Archivar"].tap()
        XCTAssertFalse(row.waitForExistence(timeout: 2))
    }

    func testReadyAndArchiveFilters() {
        app.swipeUp()
        let row = app.buttons["activity-bd-normal"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.buttons["ready-bd-normal"].tap()
        let filter = app.segmentedControls["agenda-filter"]
        filter.buttons["Listas"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1)
        app.buttons["Archivar"].tap()
        XCTAssertFalse(row.waitForExistence(timeout: 2))
        filter.buttons["Archivadas"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        filter.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pendientes")).firstMatch.tap()
        XCTAssertFalse(row.waitForExistence(timeout: 2))
    }

    func testCoursesGradesAndSearch() {
        app.tabBars.buttons["Cursos"].tap()
        XCTAssertTrue(app.buttons["course-iot"].waitForExistence(timeout: 5))
        capture("04-cursos")
        app.buttons["course-iot"].tap()
        XCTAssertTrue(app.buttons["page-content"].waitForExistence(timeout: 5))
        capture("05-curso")
        app.buttons["page-forums"].tap()
        XCTAssertTrue(app.navigationBars["Foros"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.webViews.firstMatch.exists)
        // Las secciones del curso se abren en la pila: se vuelve con «Atrás».
        goBack()

        app.tabBars.buttons["Calificaciones"].tap()
        XCTAssertTrue(element("overall-average").waitForExistence(timeout: 5))
        app.buttons["grades-iot"].tap()
        XCTAssertTrue(app.staticTexts["Propuesta de proyecto final"].waitForExistence(timeout: 5))
        capture("06-calificaciones")

        app.tabBars.buttons["Hoy"].tap()
        app.buttons["open-search"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        capture("07-buscar")
        search.tap()
        search.typeText("subneteo")
        XCTAssertTrue(app.buttons["activity-redes-subnets"].waitForExistence(timeout: 5))
        capture("08-busqueda")
        app.buttons["activity-redes-subnets"].tap()
        XCTAssertTrue(app.buttons["open-eminus-delivery"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.webViews.firstMatch.exists)
        app.navigationBars["Actividad"].buttons.element(boundBy: 0).tap()
        search.tap()
        search.typeText(" zzzz")
        XCTAssertFalse(app.buttons["activity-redes-subnets"].waitForExistence(timeout: 2))
    }

    func testCourseAppearanceSaveCancelAndReset() {
        app.tabBars.buttons["Cursos"].tap()
        app.buttons["course-iot"].tap()
        app.buttons["customize-course"].tap()
        let preview = element("course-appearance-preview")
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertEqual(preview.value as? String, "Icono automático, Color original")
        capture("curso-editor-original")
        app.buttons["course-color-purple"].tap()
        reveal(app.buttons["course-icon-function"])
        app.buttons["course-icon-function"].tap()
        app.buttons["save-course-appearance"].tap()
        XCTAssertTrue(app.buttons["customize-course"].waitForExistence(timeout: 5))
        capture("curso-personalizado")

        app.buttons["customize-course"].tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertEqual(preview.value as? String, "Matemáticas, Morado")
        app.buttons["course-color-red"].tap()
        app.buttons["Cancelar"].tap()
        app.buttons["customize-course"].tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertEqual(preview.value as? String, "Matemáticas, Morado")
        reveal(app.buttons["reset-course-appearance"])
        app.buttons["reset-course-appearance"].tap()
        app.buttons["save-course-appearance"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["course-iot"].press(forDuration: 1)
        app.buttons["Cambiar icono y color"].tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertEqual(preview.value as? String, "Icono automático, Color original")
        XCTAssertTrue(element("course-custom-color").exists)
        XCTAssertFalse(app.webViews.firstMatch.exists)
        app.buttons["Cancelar"].tap()
    }

    func testCourseAppearanceWithLargeTextAndDarkAppearance() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-appearance", "dark"]
        app.launch()
        app.open(URL(string: "eminusglass://courses")!)
        app.buttons["course-iot"].tap()
        app.buttons["customize-course"].tap()
        XCTAssertTrue(element("course-appearance-preview").waitForExistence(timeout: 5))
        capture("curso-editor-texto-grande-oscuro")
        reveal(app.buttons["course-icon-function"])
        app.buttons["course-icon-function"].tap()
        capture("curso-iconos-texto-grande-oscuro")
        app.buttons["save-course-appearance"].tap()
        XCTAssertTrue(app.buttons["customize-course"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testProfileAndDarkAppearance() {
        app.buttons["settings"].tap()
        XCTAssertTrue(app.buttons["close-settings"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Alejandra Gómez Ramírez"].exists)
        XCTAssertFalse(app.buttons["logout"].exists)
        app.buttons["personalization-link"].tap()
        app.segmentedControls["appearance"].buttons["Oscuro"].tap()
        capture("09-perfil-oscuro")
        // La hoja abierta cambia de tema sin cerrarse.
        app.segmentedControls["appearance"].buttons["Claro"].tap()
        capture("09-perfil-claro")
        app.segmentedControls["appearance"].buttons["Oscuro"].tap()
        app.navigationBars["Personalización"].buttons["Perfil"].tap()
        app.buttons["close-settings"].tap()
        XCTAssertTrue(app.buttons["next-due"].waitForExistence(timeout: 5))
        capture("10-hoy-oscuro")
        app.tabBars.buttons["Cursos"].tap()
        app.buttons["course-redes"].tap()
        XCTAssertTrue(app.buttons["page-content"].waitForExistence(timeout: 5))
        capture("11-curso-oscuro")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 5))
        app.buttons["settings"].tap()
        app.buttons["personalization-link"].tap()
        app.segmentedControls["appearance"].buttons["Sistema"].tap()
        app.navigationBars["Personalización"].buttons["Perfil"].tap()
        app.buttons["close-settings"].tap()
    }

    func testPersonalizationPersistsAndRestoresDefaults() {
        app.buttons["settings"].tap()
        app.buttons["personalization-link"].tap()
        resetPersonalization()
        element("accent-teal").tap()
        reveal(element("start-tab-picker"))
        element("start-tab-picker").tap()
        element("start-tab-courses").tap()
        for id in ["show-today-summary", "show-today-classes", "show-today-next-due"] {
            let toggle = app.switches[id]
            reveal(toggle)
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            XCTAssertEqual(toggle.value as? String, "0")
        }
        capture("personalizacion")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["course-iot"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Cursos"].isSelected)
        let account = SHA256.hash(data: Data("ejemplo".utf8)).map { String(format: "%02x", $0) }.joined()
        app.open(URL(string: "eminusglass://activity?account=\(account)&id=redes-subnets")!)
        XCTAssertTrue(app.buttons["open-eminus-delivery"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Actividades"].isSelected)
        app.open(URL(string: "eminusglass://today")!)
        XCTAssertTrue(app.segmentedControls["agenda-filter"].waitForExistence(timeout: 5))
        XCTAssertFalse(element("today-summary").exists)
        XCTAssertFalse(app.buttons["miuv-today"].exists)
        XCTAssertFalse(app.buttons["next-due"].exists)
        XCTAssertTrue(app.buttons["activity-redes-subnets"].exists)
        app.buttons["settings"].tap()
        app.buttons["personalization-link"].tap()
        let color = element("accent-picker")
        XCTAssertTrue(color.label.contains("Turquesa") || (color.value as? String)?.contains("Turquesa") == true)
        for id in ["show-today-summary", "show-today-classes", "show-today-next-due"] {
            reveal(app.switches[id])
            XCTAssertEqual(app.switches[id].value as? String, "0")
        }
        reveal(app.buttons["reset-personalization"])
        app.buttons["reset-personalization"].tap()
        app.buttons["confirm-reset-personalization"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["next-due"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Hoy"].isSelected)
        XCTAssertTrue(element("today-summary").exists)
        XCTAssertTrue(app.buttons["miuv-today"].exists)
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testThemePresetAppliesAndResets() {
        app.buttons["settings"].tap()
        app.buttons["personalization-link"].tap()
        resetPersonalization()
        XCTAssertTrue(element("theme-classic").isSelected)
        element("theme-oled").tap()
        XCTAssertTrue(element("theme-oled").isSelected)
        XCTAssertTrue(app.segmentedControls["appearance"].buttons["Oscuro"].isSelected)
        let color = element("accent-picker")
        XCTAssertTrue(color.label.contains("Personalizado") || (color.value as? String)?.contains("Personalizado") == true)
        capture("tema-oled")
        resetPersonalization()
        XCTAssertTrue(element("theme-classic").isSelected)
        XCTAssertTrue(app.segmentedControls["appearance"].buttons["Sistema"].isSelected)
    }

    func testDesignAndPreferredNamePersist() {
        app.buttons["settings"].tap()
        app.buttons["personalization-link"].tap()
        resetPersonalization()
        let name = app.textFields["preferred-name"]
        name.tap()
        name.typeText("Hiram\n")
        reveal(element("card-style-picker"))
        element("card-style-picker").tap()
        app.buttons["Sencillo"].tap()
        element("typeface-picker").tap()
        app.buttons["Redondeada"].tap()
        reveal(element("appearance-preview"))
        capture("diseno-personalizado")
        app.navigationBars["Personalización"].buttons["Perfil"].tap()
        XCTAssertTrue(app.staticTexts["Alejandra Gómez Ramírez"].exists)
        app.buttons["close-settings"].tap()
        app.terminate()
        app.launch()
        let greeting = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Hiram")).firstMatch
        XCTAssertTrue(greeting.waitForExistence(timeout: 5))
        capture("saludo-y-diseno")
        app.buttons["settings"].tap()
        app.buttons["personalization-link"].tap()
        XCTAssertEqual(app.textFields["preferred-name"].value as? String, "Hiram")
        reveal(element("card-style-picker"))
        let style = element("card-style-picker")
        XCTAssertTrue((style.label + (style.value as? String ?? "")).contains("Sencillo"))
        let font = element("typeface-picker")
        XCTAssertTrue((font.label + (font.value as? String ?? "")).contains("Redondeada"))
        resetPersonalization()
    }

    func testCredentialReferenceLayoutAndLargeText() {
        element("miuv-today-credential").tap()
        XCTAssertTrue(element("miuv-credential-face").waitForExistence(timeout: 5))
        for label in ["Estudiante", "Nombre", "Programa educativo", "Campus", "Matrícula", "Vigencia"] {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch.exists)
        }
        XCTAssertFalse(app.webViews.firstMatch.exists)
        capture("credencial-vertical")
        app.buttons["Listo"].tap()
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        element("miuv-today-credential").tap()
        XCTAssertTrue(element("miuv-credential-face").waitForExistence(timeout: 5))
        reveal(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Vigencia")).firstMatch)
        capture("credencial-texto-grande")
        app.buttons["Listo"].tap()
    }

    func testPersonalizationWithLargeText() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["settings"].tap()
        app.buttons["personalization-link"].tap()
        reveal(element("appearance"))
        XCTAssertTrue(element("appearance").waitForExistence(timeout: 5))
        XCTAssertFalse(app.segmentedControls["appearance"].exists)
        capture("personalizacion-texto-grande")
        let summary = app.switches["show-today-summary"]
        reveal(summary)
        let reset = app.buttons["reset-personalization"]
        reveal(reset)
        capture("personalizacion-texto-grande-opciones")
    }

    func testNativeContentAndMembers() {
        app.tabBars.buttons["Cursos"].tap()
        app.buttons["course-iot"].tap()
        app.buttons["page-content"].tap()
        XCTAssertTrue(app.navigationBars["Contenido"].waitForExistence(timeout: 5))
        app.buttons["Inicio del curso"].tap()
        let instructions = app.staticTexts["Instrucciones del curso"]
        XCTAssertTrue(instructions.waitForExistence(timeout: 5))
        instructions.tap()
        XCTAssertTrue(app.staticTexts["Aquí aparecen los materiales publicados por el docente."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.webViews.firstMatch.exists)
        goBack(3)
        app.buttons["page-members"].tap()
        XCTAssertTrue(app.navigationBars["Integrantes"].waitForExistence(timeout: 5))
        capture("30-integrantes")
        XCTAssertTrue(app.staticTexts["Facilitador"].exists)
        XCTAssertTrue(element("member-mail-teacher").isHittable)
        XCTAssertTrue(element("member-mail-student").isHittable)
        XCTAssertTrue(element("member-access-teacher").label.contains("Último acceso:"))
        // Sin fecha de acceso, la fila se omite.
        XCTAssertFalse(element("member-access-student").exists)
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testMembersWithLargeTextAndDarkAppearance() {
        app.terminate()
        app.launchArguments = ["--demo", "-startTab", "courses", "-appearance", "dark",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["course-iot"].tap()
        reveal(app.buttons["page-members"])
        app.buttons["page-members"].tap()
        XCTAssertTrue(app.navigationBars["Integrantes"].waitForExistence(timeout: 5))
        let mail = element("member-mail-teacher")
        reveal(mail)
        XCTAssertTrue(mail.isHittable)
        capture("31-integrantes-texto-grande")
        XCTAssertFalse(element("member-access-student").exists)
        reveal(element("member-mail-student"))
        capture("32-integrantes-texto-grande-estudiante")
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testMiUVNativeScreens() {
        XCTAssertTrue(element("miuv-today").waitForExistence(timeout: 5))
        capture("19-hoy-horario")
        let tab = app.tabBars.buttons["MiUV"]
        XCTAssertTrue(tab.exists, "MiUV debe estar visible sin abrir Más")
        XCTAssertFalse(app.tabBars.buttons["More"].exists)
        tab.tap()
        XCTAssertTrue(app.navigationBars["MiUV"].waitForExistence(timeout: 5))
        XCTAssertTrue(element("miuv-card").exists)
        capture("20-miuv-panel")
        app.buttons["miuv-row-schedule"].tap()
        XCTAssertTrue(app.navigationBars["Horario"].waitForExistence(timeout: 5))
        app.buttons["miuv-day-1"].tap()
        capture("21-miuv-horario")
        app.navigationBars["Horario"].buttons.element(boundBy: 0).tap()
        app.buttons["miuv-row-grades"].tap()
        XCTAssertTrue(element("miuv-period").waitForExistence(timeout: 3))
        capture("22-miuv-calificaciones")
        app.navigationBars["Kárdex"].buttons.element(boundBy: 0).tap()
        app.buttons["miuv-row-progress"].tap()
        XCTAssertTrue(app.navigationBars["Avance de la carrera"].waitForExistence(timeout: 3))
        capture("23-miuv-avance")
        app.navigationBars["Avance de la carrera"].buttons.element(boundBy: 0).tap()
        app.buttons["miuv-row-exams"].tap()
        XCTAssertTrue(app.navigationBars["Exámenes"].waitForExistence(timeout: 3))
        capture("24-miuv-examenes")
        app.navigationBars["Exámenes"].buttons.element(boundBy: 0).tap()
        element("miuv-card").tap()
        XCTAssertTrue(app.navigationBars["Credencial UV"].waitForExistence(timeout: 3))
        capture("25-miuv-credencial")
        app.navigationBars["Credencial UV"].buttons["Listo"].tap()
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testMiUVShortcutsAndSignIn() {
        element("miuv-today-credential").tap()
        XCTAssertTrue(app.navigationBars["Credencial UV"].waitForExistence(timeout: 3))
        app.buttons["Listo"].tap()
        element("miuv-today").tap()
        XCTAssertTrue(app.navigationBars["Horario"].waitForExistence(timeout: 3))
        app.tabBars.buttons["Calificaciones"].tap()
        app.buttons["miuv-grades-link"].tap()
        XCTAssertTrue(element("miuv-period").waitForExistence(timeout: 3))
        app.open(URL(string: "eminusglass://miuv")!)
        XCTAssertTrue(app.navigationBars["MiUV"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.tabBars.buttons["MiUV"].isSelected)
        app.buttons["miuv-menu"].tap()
        app.buttons["Usar otra cuenta de MiUV"].tap()
        XCTAssertTrue(app.secureTextFields["miuv-password"].waitForExistence(timeout: 3))
        app.buttons["Cancelar"].tap()
        XCTAssertTrue(element("miuv-signin-banner").waitForExistence(timeout: 3))
        XCTAssertTrue(element("miuv-card").exists)
        capture("26-miuv-volver-a-entrar")
    }

    func testMiUVWelcomeAndConnect() {
        app.terminate()
        app.launchArguments = ["--demo-miuv-signed-out", "-startTab", "today"]
        app.launch()
        app.buttons["miuv-connect"].tap()
        XCTAssertTrue(element("miuv-welcome").waitForExistence(timeout: 3))
        let user = app.textFields["miuv-user"]
        XCTAssertTrue(user.isHittable, "el formulario debe aparecer al entrar")
        XCTAssertFalse(app.buttons["miuv-submit"].isEnabled)
        capture("27-miuv-bienvenida")
        user.tap()
        user.typeText("zs00000000")
        let password = app.secureTextFields["miuv-password"]
        password.tap()
        password.typeText("ejemplo\n")
        XCTAssertTrue(element("miuv-card").waitForExistence(timeout: 5))
        XCTAssertFalse(element("miuv-welcome").exists)
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testMiUVWithLargeText() {
        app.terminate()
        app.launchArguments = ["--demo", "-startTab", "miuv", "-appearance", "dark",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.navigationBars["MiUV"].waitForExistence(timeout: 5))
        capture("28-miuv-texto-grande")
        let schedule = app.buttons["miuv-row-schedule"]
        for _ in 0..<5 where !schedule.isHittable { app.swipeUp() }
        XCTAssertTrue(schedule.isHittable)
        schedule.tap()
        XCTAssertTrue(app.buttons["miuv-day-1"].waitForExistence(timeout: 3))
        capture("29-miuv-horario-texto-grande")
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testIOSSettingsAndSharing() {
        app.buttons["settings"].tap()
        let iosSettings = app.buttons["ios-settings-link"]
        XCTAssertTrue(iosSettings.waitForExistence(timeout: 5))
        iosSettings.tap()
        XCTAssertTrue(app.navigationBars["Funciones de iOS"].waitForExistence(timeout: 5))
        capture("17-funciones-ios")
        XCTAssertFalse(app.webViews.firstMatch.exists)
        app.navigationBars["Funciones de iOS"].buttons.element(boundBy: 0).tap()
        app.buttons["close-settings"].tap()
        app.buttons["next-due"].tap()
        let share = app.buttons["share-activity"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        XCTAssertTrue(app.buttons["Añadir a Calendario"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Compartir fecha e instrucciones"].exists)
        capture("18-compartir-y-calendario")
    }

    func testSystemLinksOpenNativeActivityAndRejectOtherAccount() {
        app.open(URL(string: "eminusglass://courses")!)
        XCTAssertTrue(app.buttons["course-iot"].waitForExistence(timeout: 5))
        let account = SHA256.hash(data: Data("ejemplo".utf8)).map { String(format: "%02x", $0) }.joined()
        app.open(URL(string: "eminusglass://activity?account=\(account)&id=redes-subnets")!)
        XCTAssertTrue(app.buttons["open-eminus-delivery"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Actividades"].isSelected)
        XCTAssertFalse(app.buttons["Cerrar"].exists)
        XCTAssertTrue(app.staticTexts["Práctica de subneteo VLSM"].exists)
        XCTAssertFalse(app.webViews.firstMatch.exists)
        app.open(URL(string: "eminusglass://activity?account=otra-cuenta&id=iot-sensors")!)
        XCTAssertTrue(app.staticTexts["Este enlace pertenece a otra cuenta de Eminus."].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Práctica de subneteo VLSM"].exists)
    }

    func testSystemLinkWaitsUntilDeliveryEditorCloses() {
        app.buttons["next-due"].tap()
        app.buttons["open-eminus-delivery"].tap()
        let editor = app.textViews["Texto de entrega"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let text = editor.value as? String
        // XCUIApplication.open relanza la escena; el sistema conserva el editor abierto.
        XCUIDevice.shared.system.open(URL(string: "eminusglass://courses")!)
        let confirm = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if confirm.waitForExistence(timeout: 2) { confirm.tap() }
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(editor.value as? String, text)
        app.buttons["Cerrar"].tap()
        XCTAssertTrue(app.buttons["course-iot"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }
}
