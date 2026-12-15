import XCTest

/// 스토어 설명이 약속한 일을 첫 화면부터 결과가 보일 때까지 따라간다(한국어 고정).
final class QACoreTests: QABase {

    /// 처음 열면 세 단계 안내 → 끝나면 48칸 판. 다시 켜면 안내가 또 나오지 않는다.
    func testOnboardingThreeStepsThenBoard() throws {
        launch()
        // 앱을 지워도 앞서 찍은 하늘이 남는 기기에서는 '처음 쓰는 사람' 상태를 만들 수 없다(보고서 참고).
        let filled = cells.matching(NSPredicate(format: "NOT (value BEGINSWITH '비어 있음')")).count
        if filled > 0 && !app.otherElements["1 / 3"].waitForExistence(timeout: 5) {
            throw XCTSkip("새로 깔았는데 앞서 찍은 하늘 \(filled)칸이 남아 있어 첫 실행 상태가 아니다")
        }
        XCTAssertTrue(app.otherElements["1 / 3"].waitForExistence(timeout: 8), "첫 실행인데 안내 1/3 이 없다")
        app.buttons["이 하늘의 색 꺼내기"].tap(); sleep(3)
        app.buttons["다음"].tap(); sleep(2)
        XCTAssertTrue(app.otherElements["2 / 3"].waitForExistence(timeout: 5))
        app.buttons["다음"].tap(); sleep(2)
        XCTAssertTrue(app.otherElements["3 / 3"].waitForExistence(timeout: 5))
        app.buttons["나중에"].tap(); sleep(2)
        clearOverlays()
        XCTAssertEqual(cells.count, 48, "판이 48칸이 아니다")
        XCTAssertTrue(nowCell.exists, "지금 칸 표시가 없다")
        relaunch()
        XCTAssertFalse(app.otherElements["1 / 3"].waitForExistence(timeout: 3), "다시 켰는데 안내가 또 나온다")
    }

    /// 하늘을 찍으면 카드가 열리고 색 이름이 붙고, 판의 '지금' 칸이 채워진다.
    func testCaptureFillsNowCellWithNamedColor() {
        launch(); clearOverlays()
        // 앱을 지워도 앞서 찍은 하늘이 돌아오는 일이 있어(보고서 참고) 지금 칸이 이미 차 있을 수 있다 — 찍은 뒤 차 있는지만 본다.
        let nowLabel = nowCell.label
        captureSky()
        // 카드에 색 이름 + 전통색 표시
        XCTAssertTrue(app.staticTexts["전통색"].exists, "카드에 전통색 이름이 없다")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '#'")).firstMatch.exists, "카드에 색 값이 없다")
        closeCard()
        let cell = cells.matching(NSPredicate(format: "label == %@", nowLabel)).firstMatch
        XCTAssertTrue(cell.exists)
        XCTAssertFalse(isEmptyValue(cell), "찍었는데 판의 그 칸이 비어 있다: \(String(describing: cell.value))")
    }

    /// 한 마디를 적고 저장하면, 판에서 그 칸을 눌렀을 때 다시 보인다.
    func testNoteReappearsWhenTappingFilledCell() {
        launch(); clearOverlays()
        let nowLabel = nowCell.label
        captureSky()
        let note = "구름이 낮았다 \(Int.random(in: 100...999))"
        let tf = app.textFields.firstMatch
        tf.tap(); tf.typeText(note); sleep(1)
        closeCard()
        cells.matching(NSPredicate(format: "label == %@", nowLabel)).firstMatch.tap(); sleep(2)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", note, note)).firstMatch.waitForExistence(timeout: 5), "채운 칸을 눌렀는데 적은 한 마디가 안 보인다")
    }

    /// 빈 칸을 누르면 언제의 하늘인지, 어떤 색을 찾으면 되는지 알려 준다.
    func testEmptyCellExplainsWhatToLookFor() {
        launch(); clearOverlays()
        let target = cells.matching(NSPredicate(format: "label CONTAINS '12:00–12:40'")).firstMatch
        XCTAssertTrue(isEmptyValue(target))
        target.tap(); sleep(2)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '아직 비어 있음'")).firstMatch.waitForExistence(timeout: 5), "빈 칸 안내가 열리지 않았다")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '이 시각 하늘은'")).firstMatch.exists, "어떤 색을 찾으면 되는지 문장이 없다")
        app.buttons["닫기"].firstMatch.tap(); sleep(2)
        XCTAssertTrue(cameraButton.isHittable, "안내를 닫았는데 판으로 돌아오지 않았다")
    }

    /// 기록에서 찍은 하늘을 시간순으로 본다(무료). 앞서 찍힌 자료가 있어도 되게, 이번에 적은 한 마디로 가린다.
    func testLogListsCapturedSky() {
        launch(); clearOverlays()
        captureSky()
        let note = "기록에보임 \(Int.random(in: 100...999))"
        let tf = app.textFields.firstMatch
        tf.tap(); tf.typeText(note)
        closeCard()
        logButton.tap(); sleep(2); allowSystemAlerts()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "찍은 하늘이 기록에 없다")
        // 맨 위(가장 최근)에 있어야 한다
        let first = app.buttons.matching(NSPredicate(format: "label CONTAINS '월' AND label CONTAINS '일'")).firstMatch
        XCTAssertEqual(first.label, row.label, "방금 찍은 하늘이 기록 맨 위가 아니다")
        row.tap(); sleep(2)
        XCTAssertTrue(app.buttons.matching(identifier: "trash").firstMatch.waitForExistence(timeout: 5), "기록에서 눌렀는데 카드가 열리지 않았다")
    }

    /// 카메라 대신 사진 앱에서 고를 수 있다 — 고르는 창이 열리는지까지.
    func testPhotoPickerOpens() {
        launch(); clearOverlays()
        cameraButton.tap(); sleep(2); allowCameraIfAsked(); sleep(1)
        let pick = app.buttons["사진에서 고르기"].firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 5))
        pick.tap(); sleep(4)
        shot("photo-picker")
        hierarchy("photo-picker")
        // 사진 고르기 창(다른 프로세스)이 떠서 카메라 셔터가 가려졌는지로 본다
        XCTAssertFalse(QABase.ok(app.buttons["카메라 전환"]) && QABase.ok(app.buttons["사진에서 고르기"]), "사진에서 고르기를 눌렀는데 아무 창도 안 떴다")
    }
}
