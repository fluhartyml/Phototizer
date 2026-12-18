//
//  PhototizerShakedownUITests.swift
//  PhototizerUITests
//
//  Apple XCUITest shakedown suite covering Standard, XXXL, and AX3 Dynamic Type,
//  performAccessibilityAudit(), >=44 pt touch targets, readable width, Duo hinge
//  avoidance, and screenshot capture across MW Duo and MW 16e.
//

import XCTest

final class PhototizerShakedownUITests: XCTestCase {

    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    private var deviceSlug: String {
        let raw = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "Simulator"
        return raw.replacingOccurrences(of: " ", with: "-")
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor
    func testShakedownStandard() throws {
        try runShakedown(size: "Standard", contentSizeCategory: "UICTContentSizeCategoryL")
    }

    @MainActor
    func testShakedownXXXL() throws {
        try runShakedown(size: "XXXL", contentSizeCategory: "UICTContentSizeCategoryXXXL")
    }

    @MainActor
    func testShakedownAX3() throws {
        try runShakedown(size: "AX3", contentSizeCategory: "UICTContentSizeCategoryAccessibilityExtraLarge")
    }

    // MARK: - Core Shakedown Flow

    @MainActor
    private func runShakedown(size: String, contentSizeCategory: String) throws {
        let baseArgs = ["-UIPreferredContentSizeCategoryName", contentSizeCategory]
        let app = XCUIApplication()

        // 1. Default welcome screen (01.003, 02.001, 02.002)
        launch(app, arguments: baseArgs)
        XCTAssertTrue(app.staticTexts["Phototizer"].waitForExistence(timeout: 8),
                      "[\(size)] Phototizer title missing")
        let tip = app.staticTexts["Turn the flash off for glossy prints."]
        scrollToElementIfNeeded(tip, in: app)
        XCTAssertTrue(tip.waitForExistence(timeout: 4),
                      "[\(size)] Flash tip missing (02.001)")

        let scanBtn = app.buttons["Scan Photos"].firstMatch
        scrollToElementIfNeeded(scanBtn, in: app)
        XCTAssertTrue(scanBtn.waitForExistence(timeout: 4),
                      "[\(size)] Scan Photos button missing")
        XCTAssertGreaterThanOrEqual(scanBtn.frame.height, 44.0,
                                    "[\(size)] Scan Photos button shorter than 44 pt")
        XCTAssertLessThanOrEqual(scanBtn.frame.width, 560.0,
                                 "[\(size)] Scan Photos button wider than 560 pt readable column (02.002)")
        checkNoEllipsisMenus(app, size: size, screen: "Welcome")
        capture(app, name: "\(deviceSlug)-\(size)-Welcome")
        try auditAccessibility(app, size: size, screen: "Welcome")

        // Landscape welcome check on Standard (01.003)
        if size == "Standard" {
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(1)
            let scanLandscape = app.buttons["Scan Photos"].firstMatch
            scrollToElementIfNeeded(scanLandscape, in: app)
            XCTAssertTrue(scanLandscape.waitForExistence(timeout: 4),
                          "[\(size)] Scan Photos not reachable in landscape (01.003)")
            XCTAssertGreaterThanOrEqual(scanLandscape.frame.height, 44.0,
                                        "[\(size)] Scan Photos shorter than 44 pt in landscape")
            capture(app, name: "\(deviceSlug)-\(size)-Welcome-Landscape")
            try auditAccessibility(app, size: size, screen: "Welcome-Landscape")
            XCUIDevice.shared.orientation = .portrait
            sleep(1)
        }

        // 2. Permission needed state (01.001, 01.002)
        launch(app, arguments: baseArgs + ["-UITEST_STATE", "permissionNeeded"])
        let openSettingsBtn = app.buttons["Open Settings"].firstMatch
        scrollToElementIfNeeded(openSettingsBtn, in: app)
        XCTAssertTrue(openSettingsBtn.waitForExistence(timeout: 5),
                      "[\(size)] Open Settings button missing (01.002)")
        XCTAssertGreaterThanOrEqual(openSettingsBtn.frame.height, 44.0,
                                    "[\(size)] Open Settings button shorter than 44 pt (01.002)")
        if size == "Standard" {
            capture(app, name: "\(deviceSlug)-\(size)-PermissionNeeded")
        }
        try auditAccessibility(app, size: size, screen: "PermissionNeeded")

        // 3. Saved state (02.005 contrast)
        launch(app, arguments: baseArgs + ["-UITEST_STATE", "saved"])
        let savedText = app.staticTexts["3 photographs saved"]
        XCTAssertTrue(savedText.waitForExistence(timeout: 5),
                      "[\(size)] Saved confirmation text missing (02.005)")
        let scanMoreBtn = app.buttons["Scan More"].firstMatch
        scrollToElementIfNeeded(scanMoreBtn, in: app)
        XCTAssertTrue(scanMoreBtn.waitForExistence(timeout: 4),
                      "[\(size)] Scan More button missing in saved state")
        if size == "Standard" {
            capture(app, name: "\(deviceSlug)-\(size)-Saved")
        }
        try auditAccessibility(app, size: size, screen: "Saved")

        // 4. Save failed state with Try Again (01.001)
        launch(app, arguments: baseArgs + ["-UITEST_STATE", "failed"])
        let tryAgainBtn = app.buttons["Try Again"].firstMatch
        scrollToElementIfNeeded(tryAgainBtn, in: app)
        XCTAssertTrue(tryAgainBtn.waitForExistence(timeout: 5),
                      "[\(size)] Try Again button missing on save failure (01.001)")
        XCTAssertGreaterThanOrEqual(tryAgainBtn.frame.height, 44.0,
                                    "[\(size)] Try Again button shorter than 44 pt")
        try auditAccessibility(app, size: size, screen: "Failed")

        // 5. Scanner error alert (02.006)
        launch(app, arguments: baseArgs + ["-UITEST_STATE", "scannerError"])
        let alert = app.alerts["The camera couldn’t scan. Try again."]
        XCTAssertTrue(alert.waitForExistence(timeout: 5),
                      "[\(size)] Scanner error alert missing (02.006)")
        XCTAssertTrue(alert.buttons["OK"].exists, "[\(size)] Alert missing OK button")
        XCTAssertTrue(alert.buttons["Open Settings"].exists, "[\(size)] Alert missing Open Settings button")
        alert.buttons["OK"].tap()

        // 6. Hinge avoidance check on Standard (02.004)
        if size == "Standard" {
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(1)
            launch(app, arguments: baseArgs + ["-UITEST_SIMULATE_VERTICAL_HINGE"])
            let btn = app.buttons["Scan Photos"].firstMatch
            XCTAssertTrue(btn.waitForExistence(timeout: 5), "[\(size)] Scan Photos missing in vertical-hinge posture")
            let midX = app.frame.midX
            let straddlesVerticalHinge = btn.frame.minX < (midX - 4) && btn.frame.maxX > (midX + 4)
            XCTAssertFalse(straddlesVerticalHinge,
                           "[\(size)] Scan Photos straddles vertical hinge (btn=\(btn.frame), midX=\(midX))")
            capture(app, name: "\(deviceSlug)-Standard-Hinge-Vertical")

            XCUIDevice.shared.orientation = .portrait
            sleep(1)
            launch(app, arguments: baseArgs + ["-UITEST_SIMULATE_HORIZONTAL_HINGE"])
            let btnH = app.buttons["Scan Photos"].firstMatch
            XCTAssertTrue(btnH.waitForExistence(timeout: 5), "[\(size)] Scan Photos missing in horizontal-hinge posture")
            let midY = app.frame.midY
            let straddlesHorizontalHinge = btnH.frame.minY < (midY - 4) && btnH.frame.maxY > (midY + 4)
            XCTAssertFalse(straddlesHorizontalHinge,
                           "[\(size)] Scan Photos straddles horizontal hinge (btn=\(btnH.frame), midY=\(midY))")
            capture(app, name: "\(deviceSlug)-Standard-Hinge-Horizontal")
        }

        app.terminate()
    }

    // MARK: - Helpers

    @MainActor
    private func launch(_ app: XCUIApplication, arguments: [String]) {
        app.terminate()
        app.launchArguments = arguments
        app.launch()
        allowSystemPrompts()
        _ = app.wait(for: .runningForeground, timeout: 6)
        allowSystemPrompts()
    }

    @MainActor
    private func allowSystemPrompts() {
        for _ in 0..<3 {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 1) else { return }
            for title in ["Allow", "OK", "Allow Full Access", "Allow While Using App"] where alert.buttons[title].exists {
                alert.buttons[title].tap()
                sleep(1)
                break
            }
        }
    }

    @MainActor
    private func scrollToElementIfNeeded(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
    }

    @MainActor
    private func checkNoEllipsisMenus(_ app: XCUIApplication, size: String, screen: String) {
        let ellipsis = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier IN {'ellipsis', 'ellipsis.circle', 'ellipsis.circle.fill'} OR label IN {'More', '⋯', '...', '…'} OR label BEGINSWITH 'More options'"))
        XCTAssertEqual(ellipsis.count, 0, "[\(size)] \(screen) shows a ⋯ overflow menu")
    }

    @MainActor
    private func auditAccessibility(_ app: XCUIApplication, size: String, screen: String) throws {
        if #available(iOS 17.0, *) {
            try app.performAccessibilityAudit()
        }
    }

    @MainActor
    private func capture(_ app: XCUIApplication, name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        let dir = URL(fileURLWithPath: "/tmp/phototizer-shots", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fileURL = dir.appendingPathComponent("\(name).png")
        try? shot.pngRepresentation.write(to: fileURL)
    }
}
