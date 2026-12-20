import XCTest

/// 무료로도 백업하고 되찾는다: 하늘을 담고 → 지금 백업 → 지우고 → 되돌리기 → 다시 켜면 하늘이 있다.
/// 새로 깐 시뮬레이터(사진첩에 기본 사진이 있는)에서 돈다.
final class BackupUITests: XCTestCase {
    func testBackupBringsADeletedSkyBack() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("사용자 사진첩과 자료를 건드리지 않도록 시뮬레이터에서만 돈다")
        #else
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-hasSeenOnboarding", "YES"]
        app.launch()
        dismissSystemAlert()
        app.buttons["camera.fill"].firstMatch.tap()
        dismissSystemAlert()
        app.buttons["사진에서 고르기"].firstMatch.tap()
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["trash"].firstMatch.waitForExistence(timeout: 15), "하늘이 담기지 않았다")

        openVault(app)
        app.buttons["지금 백업"].tap()
        XCTAssertTrue(app.alerts.buttons["OK"].waitForExistence(timeout: 15))
        app.alerts.buttons["OK"].tap()

        deleteOnlySky(app)

        openVault(app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS '직접 백업'")).firstMatch.tap()
        app.alerts.buttons["되돌리기"].tap()
        XCTAssertTrue(app.alerts.buttons["OK"].waitForExistence(timeout: 15))
        openLog(app)
        XCTAssertTrue(app.cells.buttons.firstMatch.waitForExistence(timeout: 5), "백업으로 되돌린 하늘이 없다")
        XCTAssertFalse(app.staticTexts["아직 모은 하늘이 없어요"].exists)
        deleteOnlySky(app)   // 다음 시험은 빈 기록에서 시작한다
        #endif
    }

    private func deleteOnlySky(_ app: XCUIApplication) {
        openLog(app)
        app.cells.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["trash"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["trash"].firstMatch.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == '지우기' AND identifier != 'trash'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        openLog(app)
        XCTAssertTrue(app.staticTexts["아직 모은 하늘이 없어요"].waitForExistence(timeout: 5), "하늘이 지워지지 않았다")
    }

    private func openLog(_ app: XCUIApplication) {
        app.terminate()
        app.launch()
        let log = app.buttons["list.bullet"].firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        log.tap()
    }

    private func openVault(_ app: XCUIApplication) {
        openLog(app)
        app.buttons["gearshape"].firstMatch.tap()
        let row = app.buttons["백업 및 복원"].firstMatch
        for _ in 0..<6 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.buttons["지금 백업"].waitForExistence(timeout: 10))
    }

    private func dismissSystemAlert() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if alert.waitForExistence(timeout: 4) { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
    }
}
