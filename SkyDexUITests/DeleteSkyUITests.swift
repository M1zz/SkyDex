import XCTest

/// 미국 영어로 켜서 사진첩의 하늘 하나를 담고, 지우고, 곧바로 앱을 꺼도 되살아나지 않는지 본다.
/// 새로 깐 시뮬레이터(사진첩에 기본 사진이 있는)에서 돈다.
final class DeleteSkyUITests: XCTestCase {
    func testDeletedSkyStaysDeletedAfterKill() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("사용자 사진첩을 건드리지 않도록 시뮬레이터에서만 돈다")
        #else
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en-US)", "-AppleLocale", "en_US", "-hasSeenOnboarding", "YES"]
        app.launch()
        dismissSystemAlert()

        // 미국 영어에서 한글이 보이지 않는다.
        XCTAssertTrue(app.buttons["camera.fill"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(koreanLabels(app), [], "미국 영어인데 한글이 보인다")

        app.buttons["camera.fill"].firstMatch.tap()
        dismissSystemAlert()
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 10), "셔터에 이름이 없다")
        app.buttons["Choose from Photos"].firstMatch.tap()
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20), "사진 고르기가 열리지 않았다")
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        // 담긴 채로 한 번 껐다 켜서 기록에 있는 것을 먼저 본다(없는 것을 지웠다고 하지 않게).
        XCTAssertTrue(app.buttons["trash"].firstMatch.waitForExistence(timeout: 15), "담은 하늘의 카드가 열리지 않았다")
        openLogAfterRelaunch(app)
        let row = app.cells.buttons.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "담은 하늘이 기록에 없다")
        XCTAssertFalse(app.staticTexts["No skies collected yet"].exists)
        row.tap()

        let trash = app.buttons["trash"].firstMatch
        XCTAssertTrue(trash.waitForExistence(timeout: 15), "담은 하늘의 카드가 열리지 않았다")
        trash.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete' AND identifier != 'trash'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(trash.waitForNonExistence(timeout: 5))
        openLogAfterRelaunch(app)
        XCTAssertTrue(app.staticTexts["No skies collected yet"].waitForExistence(timeout: 5), "지운 하늘이 되살아났다")

        app.buttons["gearshape"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertEqual(koreanLabels(app), [], "미국 영어 설정 화면에 한글이 보인다")
        #endif
    }

    private func openLogAfterRelaunch(_ app: XCUIApplication) {
        app.terminate()
        app.launch()
        let log = app.buttons["list.bullet"].firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        log.tap()
    }

    private func koreanLabels(_ app: XCUIApplication) -> [String] {
        (app.buttons.allElementsBoundByIndex + app.staticTexts.allElementsBoundByIndex)
            .map(\.label).filter { $0.range(of: "[가-힣]", options: .regularExpression) != nil }
    }

    private func dismissSystemAlert() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 4) { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
    }
}
