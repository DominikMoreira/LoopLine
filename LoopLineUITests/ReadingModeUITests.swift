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
    func testLandscapePDFReadingStartsWithCollapsedTrackingControls() throws {
        let app = launchApp()
        rotateToLandscape()

        openReadingMode(for: "uiTestPDFProject", in: app)

        let summary = app.descendants(matching: .any)["landscapeTrackingSummary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["landscapeTrackingActions"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["mediaReadingHint"].exists)

        summary.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["landscapeTrackingActions"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(app.buttons["Increase Row"].exists)
    }

    @MainActor
    func testLandscapeImageReadingHidesHintAndShowsCollapsedTrackingControls() throws {
        let app = launchApp()
        rotateToLandscape()

        let project = app.buttons["uiTestImageProject"]
        XCTAssertTrue(project.waitForExistence(timeout: 5))
        project.tap()

        let imagePreview = app.buttons["openImagePreview"]
        XCTAssertTrue(imagePreview.waitForExistence(timeout: 5))
        imagePreview.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["landscapeTrackingSummary"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.descendants(matching: .any)["mediaReadingHint"].exists)
    }

    @MainActor
    func testLandscapeTextReadingShowsCollapsedTrackingControls() throws {
        let app = launchApp()
        rotateToLandscape()

        openReadingMode(for: "uiTestTextProject", in: app)

        XCTAssertTrue(
            app.descendants(matching: .any)["landscapeTrackingSummary"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.descendants(matching: .any)["landscapeTrackingActions"].exists)
    }

    @MainActor
    func testLandscapeReadingControlsRemainUsableAtAccessibilitySize() throws {
        let app = launchApp(
            preferredContentSizeCategory: "UICTContentSizeCategoryAccessibilityXXXL"
        )
        rotateToLandscape()

        openReadingMode(for: "uiTestPDFProject", in: app)

        let summary = app.descendants(matching: .any)["landscapeTrackingSummary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        summary.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["landscapeTrackingActions"]
                .waitForExistence(timeout: 5)
        )
        XCTAssertTrue(app.buttons["Increase Row"].exists)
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
