import XCTest

/// 만든 것 · 고친 것 · 지운 것이 앱을 강제로 끄고 다시 켠 뒤에도 남는가.
final class QAPersistenceTests: QABase {

    func testSkyAndNoteSurviveRelaunch() {
        launch(); clearOverlays()
        let nowLabel = nowCell.label
        captureSky()
        let note = "다시켜도남음 \(Int.random(in: 100...999))"
        let tf = app.textFields.firstMatch
        tf.tap(); tf.typeText(note)
        closeCard()
        relaunch(); clearOverlays()
        let cell = cells.matching(NSPredicate(format: "label == %@", nowLabel)).firstMatch
        XCTAssertFalse(isEmptyValue(cell), "다시 켰더니 찍은 칸이 비었다")
        cell.tap(); sleep(2)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", note, note)).firstMatch.waitForExistence(timeout: 5), "다시 켰더니 한 마디가 사라졌다")
    }

    /// 찍자마자(카드를 닫기 전에) 앱이 꺼져도 찍은 하늘은 남는다 — "찍으면 그대로 들어갑니다".
    func testSkySurvivesKillWhileCardOpen() {
        launch(); clearOverlays()
        let nowLabel = nowCell.label
        captureSky()
        sleep(2)
        relaunch(); clearOverlays()
        let cell = cells.matching(NSPredicate(format: "label == %@", nowLabel)).firstMatch
        shot("kill-while-card-open")
        XCTAssertFalse(isEmptyValue(cell), "카드가 열린 채 앱이 꺼지자 찍은 하늘이 사라졌다")
    }

    /// 지운 하늘은 다시 켜도 돌아오지 않는다. (같은 칸에 앞서 찍힌 하늘이 있을 수 있어, 이번에 적은 한 마디로 가린다)
    func testDeletedSkyStaysDeleted() {
        launch(); clearOverlays()
        captureSky()
        let note = "지울하늘 \(Int.random(in: 100...999))"
        let tf = app.textFields.firstMatch
        tf.tap(); tf.typeText(note)
        closeCard()
        logButton.tap(); sleep(2); allowSystemAlerts()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "지우기 전인데 기록에 없다")
        row.tap(); sleep(2)
        app.buttons.matching(identifier: "trash").firstMatch.tap(); sleep(2)
        let confirm = app.buttons["지우기"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "지울지 묻는 창이 없다")
        confirm.tap(); sleep(3)
        clearOverlays()
        if app.textFields.firstMatch.exists { closeCard() }
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch.exists, "지웠는데 기록에 남아 있다")
        relaunch(); clearOverlays()
        if !app.buttons["팔레트"].exists { logButton.tap(); sleep(2) }
        shot("after-delete-relaunch")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch.waitForExistence(timeout: 3), "다시 켰더니 지운 하늘이 돌아왔다")
    }

    /// 지운 뒤 홈으로 나갔다가(앱이 정상적으로 뒤로 간 뒤) 다시 켜도 지운 하늘은 돌아오지 않는다.
    func testDeletedSkyStaysDeletedAfterGoingHome() {
        launch(); clearOverlays()
        captureSky()
        let note = "홈갔다옴 \(Int.random(in: 100...999))"
        let tf = app.textFields.firstMatch
        tf.tap(); tf.typeText(note)
        closeCard()
        logButton.tap(); sleep(2); allowSystemAlerts()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap(); sleep(2)
        app.buttons.matching(identifier: "trash").firstMatch.tap(); sleep(2)
        app.buttons["지우기"].firstMatch.tap(); sleep(3)
        clearOverlays()
        if app.textFields.firstMatch.exists { closeCard() }
        XCUIDevice.shared.press(.home); sleep(5)
        relaunch(); clearOverlays()
        if !app.buttons["팔레트"].exists { logButton.tap(); sleep(2) }
        shot("after-delete-home-relaunch")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch.waitForExistence(timeout: 3), "홈에 다녀와 다시 켰더니 지운 하늘이 돌아왔다")
    }
}
