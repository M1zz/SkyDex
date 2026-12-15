import XCTest

/// QA 공용: 실행 · 끼어드는 창 닫기 · 하늘 찍기.
/// 테스트마다 앱을 지우고 새로 깔아 돌린다(scripts 쪽 run-qa.sh). 앞 테스트의 자료에 기대지 않는다.
class QABase: XCTestCase {
    var app: XCUIApplication!
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    func launch(_ lang: String = "ko", _ locale: String = "ko_KR") {
        app.launchArguments = ["-AppleLanguages", "(\(lang))", "-AppleLocale", locale]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        sleep(2)
    }

    func relaunch() {
        app.terminate()
        sleep(1)
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20))
        sleep(2)
    }

    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    func hierarchy(_ name: String) {
        let a = XCTAttachment(string: app.debugDescription)
        a.name = name + ".txt"; a.lifetime = .keepAlways; add(a)
    }

    /// 판의 48칸. 칸 라벨은 "⁦hh:mm–hh:mm⁩, 때" 꼴.
    var cells: XCUIElementQuery { app.buttons.matching(NSPredicate(format: "label CONTAINS '–' AND label CONTAINS ':'")) }
    /// '지금' 칸: 값 끝에 지금/Now 가 붙는다.
    var nowCell: XCUIElement { cells.matching(NSPredicate(format: "value ENDSWITH '지금' OR value ENDSWITH 'Now'")).firstMatch }
    var cameraButton: XCUIElement { app.buttons.matching(identifier: "camera.fill").firstMatch }
    var logButton: XCUIElement { app.buttons.matching(identifier: "list.bullet").firstMatch }
    var boardButton: XCUIElement { app.buttons.matching(identifier: "circle.grid.3x3.fill").firstMatch }

    func isEmptyValue(_ e: XCUIElement) -> Bool {
        let v = (e.value as? String) ?? ""
        return v.hasPrefix("비어 있음") || v.hasPrefix("Empty")
    }

    /// 온보딩 · 피드백 묻기 · 평가 묻기 · 함께 쓰는 앱 알림을 닫는다. 판이 보이면 멈춘다.
    func clearOverlays(maxRounds: Int = 6) {
        for _ in 0..<maxRounds {
            allowSystemAlerts()
            var did = false
            // 온보딩: "1 / 3" 쪽 표시가 있으면 오른쪽 위 건너뛰기, 3/3 이면 맨 아래 작은 버튼(나중에)
            if app.otherElements["3 / 3"].exists {
                let later = app.buttons.allElementsBoundByIndex.filter { QABase.ok($0) && $0.frame.minY > 840 && $0.frame.height < 40 }.first
                later?.tap(); did = later != nil
            } else if app.otherElements["1 / 3"].exists || app.otherElements["2 / 3"].exists {
                let skip = app.buttons.allElementsBoundByIndex.filter { QABase.ok($0) && $0.frame.minY < 120 && $0.frame.minX > 250 }.first
                skip?.tap(); did = skip != nil
            }
            for l in ["다음에", "Not now", "Maybe later", "Later", "Something could be better"] where !did && QABase.ok(app.buttons[l].firstMatch) {
                app.buttons[l].firstMatch.tap(); did = true
            }
            if !did && app.alerts.count > 0 {
                let a = app.alerts.firstMatch
                let b = a.buttons.allElementsBoundByIndex.last
                b?.tap(); did = b != nil
            }
            if !did { return }
            sleep(2)
        }
    }

    /// 화면 밖(무한 좌표) 요소에 isHittable 을 묻지 않게 거른다.
    static func ok(_ e: XCUIElement) -> Bool {
        guard e.exists else { return false }
        let f = e.frame
        guard f.minX.isFinite, f.minY.isFinite, f.width > 0, f.height > 0 else { return false }
        return e.isHittable
    }

    /// 시스템 권한 창(카메라 · 위치 등)은 허용한다. 이 기기의 이 앱 권한만 바뀐다.
    func allowSystemAlerts() {
        let a = springboard.alerts.firstMatch
        guard a.exists else { return }
        for l in ["Allow While Using App", "Allow", "앱을 사용하는 동안 허용", "허용", "OK", "확인"] where a.buttons[l].firstMatch.exists {
            a.buttons[l].firstMatch.tap(); sleep(2); return
        }
    }

    func allowCameraIfAsked() {
        let a = springboard.alerts.firstMatch
        if a.waitForExistence(timeout: 3) {
            for l in ["Allow", "허용", "확인", "OK"] where a.buttons[l].firstMatch.exists { a.buttons[l].firstMatch.tap(); sleep(2); return }
        }
    }

    /// 카메라 화면의 셔터(라벨 없는 큰 동그라미 버튼).
    var shutter: XCUIElement? {
        let e = app.buttons.matching(NSPredicate(format: "label == '' AND identifier == ''")).firstMatch
        return e.waitForExistence(timeout: 5) ? e : nil
    }

    /// 판에서 하늘 찍기 → 셔터. 카드가 열릴 때까지 기다린다.
    @discardableResult
    func captureSky(file: StaticString = #filePath, line: UInt = #line) -> Bool {
        clearOverlays()
        XCTAssertTrue(cameraButton.waitForExistence(timeout: 5), "하늘 찍기 버튼이 없다", file: file, line: line)
        cameraButton.tap(); sleep(2)
        allowCameraIfAsked()
        sleep(2)
        guard let s = shutter else { hierarchy("no-shutter"); XCTFail("셔터를 못 찾음", file: file, line: line); return false }
        s.tap()
        let card = app.textFields.firstMatch
        let ok = card.waitForExistence(timeout: 10)
        XCTAssertTrue(ok, "찍은 뒤 카드(한 마디 칸)가 열리지 않았다", file: file, line: line)
        return ok
    }

    /// 열린 카드를 닫는다: 글을 적었으면 오른쪽 위가 저장(checkmark.circle.fill), 아니면 닫기. 같은 자리를 누른다.
    func closeCard() {
        let save = app.buttons.matching(identifier: "checkmark.circle.fill").firstMatch
        if save.exists { save.tap(); sleep(2) }
        for _ in 0..<2 where app.textFields.firstMatch.exists {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 380, dy: 81)).tap(); sleep(2)
        }
        clearOverlays()
    }
}
