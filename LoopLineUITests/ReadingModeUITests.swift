import XCTest

final class ReadingModeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testUserCanOpenReadingModeFromPDFProject() throws {
        let app = launchApp()

        let project = app.buttons["uiTestPDFProject"]
        XCTAssertTrue(project.waitForExistence(timeout: 5))
        project.tap()

        let openReadingModeButton = app.buttons["openReadingModeButton"]
        XCTAssertTrue(openReadingModeButton.waitForExistence(timeout: 5))
        openReadingModeButton.tap()

        let pdfReadingMode = app.descendants(matching: .any)["pdfReadingMode"]
        XCTAssertTrue(pdfReadingMode.waitForExistence(timeout: 5))
    }

    @MainActor
    func testUserCanOpenReadingModeFromPDFPreview() throws {
        let app = launchApp()

        let project = app.buttons["uiTestPDFProject"]
        XCTAssertTrue(project.waitForExistence(timeout: 5))
        project.tap()

        let pdfPreview = app.buttons["openPDFPreview"]
        XCTAssertTrue(pdfPreview.waitForExistence(timeout: 5))
        pdfPreview.tap()

        let pdfReadingMode = app.descendants(matching: .any)["pdfReadingMode"]
        XCTAssertTrue(pdfReadingMode.waitForExistence(timeout: 5))
    }

    @MainActor
    func testUserCanOpenReadingModeFromImagePreview() throws {
        let app = launchApp()

        let project = app.buttons["uiTestImageProject"]
        XCTAssertTrue(project.waitForExistence(timeout: 5))
        project.tap()

        let imagePreview = app.buttons["openImagePreview"]
        XCTAssertTrue(imagePreview.waitForExistence(timeout: 5))
        imagePreview.tap()

        let imageReadingMode = app.descendants(matching: .any)["imageReadingMode"]
        XCTAssertTrue(imageReadingMode.waitForExistence(timeout: 5))
    }

    @MainActor
    func testLandscapePDFReadingShowsTrackingControls() throws {
        let app = launchApp()
        rotateToLandscape()

        openReadingMode(for: "uiTestPDFProject", in: app)

        let controls = app.descendants(matching: .any)["landscapeTrackingActions"]
        XCTAssertTrue(controls.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["mediaReadingHint"].exists)
        XCTAssertTrue(app.buttons["increaseTrackingMetric"].exists)
    }

    @MainActor
    func testLandscapeReadingShowsLastCounterChange() throws {
        let app = launchApp()
        rotateToLandscape()

        openReadingMode(for: "uiTestPDFProject", in: app)

        let status = app.staticTexts["lastCounterChange"]
        XCTAssertFalse(status.exists)

        app.buttons["increaseTrackingMetric"].tap()

        XCTAssertTrue(status.waitForExistence(timeout: 5))
    }

    @MainActor
    func testPDFMarkupRemainsActiveAfterZooming() throws {
        let app = launchApp()
        openReadingMode(for: "uiTestPDFProject", in: app)

        let readingMode = app.otherElements["pdfReadingMode"]
        XCTAssertTrue(readingMode.waitForExistence(timeout: 5))

        app.buttons["pdfMarkupOff"].tap()
        XCTAssertTrue(app.buttons["pdfMarkupOn"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["Drawing-Palette"].waitForExistence(timeout: 5))

        let markupStatus = app.staticTexts["pdfMarkupTestStatus"]
        XCTAssertTrue(markupStatus.waitForExistence(timeout: 5))
        let initialStatus = try XCTUnwrap(markupStatus.value as? String)
        let start = readingMode.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.35))
        let end = readingMode.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.65))
        start.press(forDuration: 0.1, thenDragTo: end)
        let drawingRecorded = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", initialStatus),
            object: markupStatus
        )
        XCTAssertEqual(XCTWaiter().wait(for: [drawingRecorded], timeout: 5), .completed)
        let drawnStatus = try XCTUnwrap(markupStatus.value as? String)
        let drawnStatusParts = drawnStatus.split(separator: ":")
        let drawnPage = try XCTUnwrap(drawnStatusParts.first)
        let drawnStrokeCount = try XCTUnwrap(drawnStatusParts.last.flatMap { Int($0) })

        readingMode.pinch(withScale: 2, velocity: 1)
        readingMode.pinch(withScale: 0.7, velocity: -1)

        XCTAssertTrue(app.buttons["pdfMarkupOn"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["Drawing-Palette"].waitForExistence(timeout: 5))
        let statusAfterZoom = try XCTUnwrap(markupStatus.value as? String)
        XCTAssertTrue(statusAfterZoom.hasPrefix("\(drawnPage):"))
        XCTAssertGreaterThanOrEqual(
            try XCTUnwrap(statusAfterZoom.split(separator: ":").last.flatMap { Int($0) }),
            drawnStrokeCount
        )

        if drawnPage == "0" {
            readingMode.swipeUp()
        } else {
            readingMode.swipeDown()
        }
        let pageChanged = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@", drawnStatus),
            object: markupStatus
        )
        XCTAssertEqual(XCTWaiter().wait(for: [pageChanged], timeout: 5), .completed)

        if drawnPage == "0" {
            readingMode.swipeDown()
        } else {
            readingMode.swipeUp()
        }
        let originalPageRestored = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value BEGINSWITH %@", "\(drawnPage):"),
            object: markupStatus
        )
        XCTAssertEqual(XCTWaiter().wait(for: [originalPageRestored], timeout: 5), .completed)
        XCTAssertGreaterThanOrEqual(
            try XCTUnwrap((markupStatus.value as? String)?.split(separator: ":").last.flatMap { Int($0) }),
            drawnStrokeCount
        )
    }

    @MainActor
    func testLandscapeImageReadingHidesHintAndShowsTrackingControls() throws {
        let app = launchApp()
        rotateToLandscape()

        let project = app.buttons["uiTestImageProject"]
        XCTAssertTrue(project.waitForExistence(timeout: 5))
        project.tap()

        let imagePreview = app.buttons["openImagePreview"]
        XCTAssertTrue(imagePreview.waitForExistence(timeout: 5))
        imagePreview.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["landscapeTrackingActions"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.descendants(matching: .any)["mediaReadingHint"].exists)
    }

    @MainActor
    func testLandscapeTextReadingShowsTrackingControls() throws {
        let app = launchApp()
        rotateToLandscape()

        openReadingMode(for: "uiTestTextProject", in: app)

        XCTAssertTrue(
            app.descendants(matching: .any)["landscapeTrackingActions"]
                .waitForExistence(timeout: 5)
        )
    }

    @MainActor
    func testLandscapeReadingControlsRemainUsableAtAccessibilitySize() throws {
        let app = launchApp(
            preferredContentSizeCategory: "UICTContentSizeCategoryAccessibilityXXXL"
        )
        rotateToLandscape()

        openReadingMode(for: "uiTestPDFProject", in: app)

        XCTAssertTrue(
            app.descendants(matching: .any)["landscapeTrackingActions"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(app.buttons["increaseTrackingMetric"].exists)
    }

    @MainActor
    func testTappingReminderOpensAddNote() throws {
        let app = launchApp()
        openReadingMode(for: "uiTestTextProject", in: app)

        let reminder = app.buttons["addNoteFromReminder"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))

        reminder.tap()

        XCTAssertTrue(app.descendants(matching: .any)["noteEditor"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTappingNotesSectionOpensAddNote() throws {
        let app = launchApp()

        let project = app.buttons["uiTestPDFProject"]
        XCTAssertTrue(project.waitForExistence(timeout: 5))
        project.tap()

        let notesSection = app.descendants(matching: .any)["addNoteFromNotesSection"]
        XCTAssertTrue(notesSection.waitForExistence(timeout: 5))

        notesSection.tap()

        XCTAssertTrue(app.descendants(matching: .any)["noteEditor"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLongPressResetsCounterInPDFReading() {
        verifyReadingCounterReset(project: "uiTestPDFProject")
    }

    @MainActor
    func testLongPressResetsCounterInImageReading() {
        verifyReadingCounterReset(project: "uiTestImageProject")
    }

    @MainActor
    func testLongPressResetsCounterInTextReading() {
        verifyReadingCounterReset(project: "uiTestTextProject")
    }

    @MainActor
    private func verifyReadingCounterReset(project: String) {
        let app = launchApp()
        openReadingMode(for: project, in: app)
        let increase = app.buttons["Increase Row"]
        let decrease = app.buttons["Decrease Row"]
        XCTAssertTrue(increase.waitForExistence(timeout: 5))
        increase.tap()
        increase.tap()
        XCTAssertTrue(app.staticTexts["Row 3"].exists)
        decrease.tap()
        XCTAssertTrue(app.staticTexts["Row 2"].exists)
        decrease.press(forDuration: 0.8)
        XCTAssertTrue(app.staticTexts["Row 0"].exists)
        XCTAssertFalse(decrease.isEnabled)
        increase.tap()
        increase.tap()
        XCTAssertTrue(app.staticTexts["Row 2"].exists)
        decrease.tap()
        XCTAssertTrue(app.staticTexts["Row 1"].exists)
    }

    @MainActor
    private func launchApp(
        preferredContentSizeCategory: String? = nil
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments.append("-uiTesting")
        if let preferredContentSizeCategory {
            app.launchEnvironment["UIPreferredContentSizeCategoryName"] = preferredContentSizeCategory
        }
        app.launch()
        return app
    }

    @MainActor
    private func openReadingMode(for projectIdentifier: String, in app: XCUIApplication) {
        let project = app.buttons[projectIdentifier]
        XCTAssertTrue(project.waitForExistence(timeout: 5))
        project.tap()

        let openReadingModeButton = app.buttons["openReadingModeButton"]
        XCTAssertTrue(openReadingModeButton.waitForExistence(timeout: 5))
        openReadingModeButton.tap()
    }

    @MainActor
    private func rotateToLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft
    }
}
