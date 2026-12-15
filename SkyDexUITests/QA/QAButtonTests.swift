import XCTest

/// 주요 화면의 단추를 하나씩 눌러 반응 없음 · 죽음 · 막다른 화면을 잡는다.
/// 결제 확정 · 바깥 링크(리뷰 · 개인정보 · 지원 페이지)는 누르지 않는다.
final class QAButtonTests: QABase {

    func openSettings() {
        clearOverlays()
        logButton.tap(); sleep(2); allowSystemAlerts()
        app.buttons.matching(identifier: "gearshape").firstMatch.tap(); sleep(2)
        XCTAssertTrue(app.navigationBars["설정"].waitForExistence(timeout: 5), "설정이 열리지 않았다")
    }

    /// 설정의 한 줄을 눌러 무언가 열리고, 다시 설정으로 돌아올 수 있는지.
    func checkRow(_ label: String) {
        let row = app.buttons[label].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "설정에 '\(label)' 이 없다")
        if !QABase.ok(row) { app.swipeUp(); sleep(1) }
        let before = app.debugDescription.count
        row.tap(); sleep(3)
        allowSystemAlerts()
        shot("settings-\(label)")
        let opened = !app.navigationBars["설정"].exists || !QABase.ok(app.buttons["완료"].firstMatch) || abs(app.debugDescription.count - before) > 200
        XCTAssertTrue(opened, "'\(label)' 을 눌렀는데 아무 반응이 없다")
        // 돌아가기: 나중에 / 닫기 / 완료 / 취소 / 뒤로
        for _ in 0..<3 where !(app.navigationBars["설정"].exists && QABase.ok(app.buttons["완료"].firstMatch)) {
            var tapped = false
            for l in ["나중에", "닫기", "취소", "Cancel", "Close", "Done"] where !tapped && QABase.ok(app.buttons[l].firstMatch) {
                app.buttons[l].firstMatch.tap(); tapped = true
            }
            if !tapped, let back = app.navigationBars.buttons.allElementsBoundByIndex.first(where: { QABase.ok($0) && $0.frame.minX < 60 }) { back.tap(); tapped = true }
            if !tapped { app.swipeDown(velocity: .fast) }
            sleep(2)
        }
        XCTAssertTrue(app.navigationBars["설정"].exists, "'\(label)' 에서 설정으로 돌아올 길이 없다")
    }

    func testSettingsRows() {
        launch(); openSettings()
        for l in ["Plus · Pro 보기", "Siri와 단축어", "백업 및 복원", "피드백 보내기"] { checkRow(l) }
        // 바깥으로 나가는 것은 있는지만
        // 코드 사용은 App Store 의 코드 입력 창(다른 프로세스)이 떠서 자동 단언 대신 스크린샷으로 본다
        for l in ["코드 사용", "리뷰 남기기", "개인정보 처리방침", "지원 페이지", "구매 복원"] {
            XCTAssertTrue(app.descendants(matching: .any)[l].firstMatch.exists, "설정에 '\(l)' 이 없다")
        }
        app.buttons["완료"].firstMatch.tap(); sleep(2)
        XCTAssertTrue(QABase.ok(cameraButton), "설정을 닫았는데 앱 화면으로 못 돌아왔다")
    }

    /// 잠긴 Plus 기능(팔레트 · 되풀이)을 누르면 무엇이 필요한지 보여 준다.
    /// 되풀이는 같은 시각 두 장이 아직 없으면 빈 안내가 먼저 나온다(그때는 잠글 것이 없다) — 빈 안내도 받는다.
    func testPlusFeaturesShowWhatIsNeeded() {
        launch(); clearOverlays()
        logButton.tap(); sleep(2); allowSystemAlerts()
        for l in ["팔레트", "되풀이"] {
            app.buttons[l].firstMatch.tap(); sleep(2)
            shot("locked-\(l)")
            let paywall = app.staticTexts["하늘색 Plus · Pro"].exists || app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Plus'")).count > 0
                || (l == "되풀이" && app.staticTexts["아직 되풀이가 없어요"].exists)
            XCTAssertTrue(paywall, "잠긴 '\(l)' 을 눌렀는데 Plus 가 필요하다는 안내가 없다")
            if QABase.ok(app.buttons["나중에"].firstMatch) { app.buttons["나중에"].firstMatch.tap(); sleep(2) }
        }
        XCTAssertTrue(QABase.ok(cameraButton))
    }

    /// 카메라 화면: 카메라 전환 · 닫기. 카드: 저장 · 공유.
    func testCameraAndCardButtons() {
        launch(); clearOverlays()
        cameraButton.tap(); sleep(2); allowCameraIfAsked(); sleep(1)
        let flip = app.buttons["카메라 전환"].firstMatch
        XCTAssertTrue(flip.waitForExistence(timeout: 5))
        flip.tap(); sleep(2)
        XCTAssertTrue(app.state == .runningForeground && shutter != nil, "카메라 전환 뒤 셔터가 사라졌다")
        flip.tap(); sleep(2)
        app.buttons.matching(identifier: "xmark").firstMatch.tap(); sleep(2)
        XCTAssertTrue(QABase.ok(cameraButton), "카메라 닫기로 판에 돌아오지 않았다")
        captureSky()
        let share = app.buttons.matching(identifier: "square.and.arrow.up").firstMatch
        XCTAssertTrue(share.exists)
        if app.keyboards.count > 0 { app.keyboards.buttons["return"].firstMatch.tap(); sleep(1) }
        share.tap(); sleep(3)
        shot("card-share")
        let sheetShown = app.otherElements["ActivityListView"].exists || app.navigationBars["UIActivityContentView"].exists || app.buttons["Close"].exists || app.buttons["닫기"].exists && !QABase.ok(share)
        XCTAssertTrue(sheetShown, "저장 · 공유를 눌렀는데 아무것도 안 떴다")
        hierarchy("card-share")
    }
}
