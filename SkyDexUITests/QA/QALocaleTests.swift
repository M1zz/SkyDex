import XCTest

/// 언어마다 주요 화면을 돌며 번역 안 된 글 · 키 그대로 · 그 언어에서만 죽는 것을 잡는다.
/// 문구가 아니라 아이콘 식별자 · 자리로 찾는다.
final class QALocaleTests: QABase {
    var seen: [String: String] = [:]   // 글 → 화면 이름

    func collect(_ screen: String) {
        shot("\(screen)")
        for q in [app.staticTexts, app.buttons] {
            for e in q.allElementsBoundByIndex where e.exists {
                let l = e.label.trimmingCharacters(in: .whitespacesAndNewlines)
                if !l.isEmpty && seen[l] == nil { seen[l] = screen }
            }
        }
    }

    func hasHangul(_ s: String) -> Bool { s.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) || (0x3131...0x318E).contains($0.value) } }
    func looksLikeKey(_ s: String) -> Bool { s.range(of: #"^[a-z][a-zA-Z0-9]*([._][a-zA-Z0-9]+)+$"#, options: .regularExpression) != nil }

    /// 주요 화면: 판 → 빈 칸 안내 → 카메라 → 카드 → 기록 → 팔레트 → 되풀이 → 설정 → 페이월
    func walk(_ tag: String) {
        clearOverlays()
        XCTAssertEqual(cells.count, 48, "[\(tag)] 판이 안 뜬다")
        collect("\(tag)-board")
        // 빈 칸 하나(지금이 아닌 것)
        if let empty = cells.allElementsBoundByIndex.first(where: { isEmptyValue($0) && !(($0.value as? String) ?? "").hasSuffix("지금") && !(($0.value as? String) ?? "").hasSuffix("Now") }) {
            empty.tap(); sleep(2); collect("\(tag)-emptycell")
            let close = app.buttons.allElementsBoundByIndex.filter { QABase.ok($0) && $0.frame.width < 50 && $0.frame.minX > 340 }.first
            close?.tap(); sleep(2)
        }
        captureSky()
        collect("\(tag)-card")
        closeCard()
        logButton.tap(); sleep(2); allowSystemAlerts()
        collect("\(tag)-log")
        // 기록 위 갈래 버튼 셋(기록 · 팔레트 · 되풀이)
        let seg = app.navigationBars.buttons.allElementsBoundByIndex.filter { $0.frame.minY < 110 && $0.frame.width > 70 && $0.frame.width < 100 }
        if seg.count == 3 {
            seg[1].tap(); sleep(2); collect("\(tag)-palette"); dismissPaywallIfShown()
            seg[2].tap(); sleep(2); collect("\(tag)-repeat"); dismissPaywallIfShown()
            seg[0].tap(); sleep(1)
        } else { XCTFail("[\(tag)] 기록 위 갈래 버튼 3개를 못 찾음(\(seg.count))") }
        app.buttons.matching(identifier: "gearshape").firstMatch.tap(); sleep(2)
        collect("\(tag)-settings")
        // 설정 첫 단추(Plus · Pro 보기)
        let rows = app.cells.buttons.allElementsBoundByIndex.filter { QABase.ok($0) }
        if let plus = rows.first { plus.tap(); sleep(3); collect("\(tag)-paywall"); dismissPaywallIfShown() }
    }

    func dismissPaywallIfShown() {
        // 페이월은 왼쪽 위 닫기(나중에)
        let left = app.navigationBars.buttons.allElementsBoundByIndex.filter { QABase.ok($0) && $0.frame.minX < 40 && $0.frame.minY > 80 }.first
        if let left, app.buttons.matching(NSPredicate(format: "label CONTAINS '$' OR label CONTAINS '₩'")).count > 0 { left.tap(); sleep(2) }
    }

    func report(_ tag: String, _ bad: [(String, String)]) {
        let txt = bad.map { "[\($0.1)] \($0.0)" }.joined(separator: "\n")
        let a = XCTAttachment(string: txt); a.name = "\(tag)-untranslated.txt"; a.lifetime = .keepAlways; add(a)
        print("=====UNTRANSLATED \(tag) (\(bad.count))=====\n\(txt)\n=====END=====")
    }

    func testLocale_ko() {
        launch("ko", "ko_KR")
        walk("ko")
        let bad = seen.filter { looksLikeKey($0.key) }.map { ($0.key, $0.value) }
        report("ko", bad)
        XCTAssertTrue(bad.isEmpty, "한국어 화면에 키가 그대로 보인다: \(bad.map { $0.0 })")
    }

    func testLocale_enUS() {
        launch("en-US", "en_US")
        walk("en-US")
        let bad = seen.filter { hasHangul($0.key) || looksLikeKey($0.key) }.map { ($0.key, $0.value) }.sorted { $0.1 < $1.1 }
        report("en-US", bad)
        XCTAssertTrue(bad.isEmpty, "영어(미국)로 켰는데 한글 · 키가 보인다 \(bad.count)개, 예: \(bad.prefix(5).map { $0.0 })")
    }
}
