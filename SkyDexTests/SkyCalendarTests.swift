import XCTest
@testable import SkyDex

/// 기록 달력: 달을 나누고, 그날의 하늘을 제 칸에 놓는다.
final class SkyCalendarTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        calendar.firstWeekday = 1
        return calendar
    }()

    private func sky(_ month: Int, _ day: Int, _ hour: Int) -> SkyEntry {
        let lab = Lab(l: 60, a: 0, b: -20)
        let date = calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
        return SkyEntry(capturedAt: date, rgb: RGB(lab), lab: lab, photoData: nil, thumbnailData: nil)
    }

    func testMonthsHoldEachDaysSkiesFromMorningToNight() {
        let evening = sky(12, 3, 18), morning = sky(12, 3, 7), summer = sky(8, 31, 23)
        let months = SkyMonth.months(of: [evening, summer, morning], calendar: calendar)

        // 하늘이 없는 9 · 10 · 11월은 건너뛰고, 가까운 달이 먼저다.
        XCTAssertEqual(months.map { calendar.component(.month, from: $0.start) }, [12, 8])
        XCTAssertEqual(months.map(\.days.count), [31, 31])
        let third = calendar.startOfDay(for: morning.capturedAt)
        XCTAssertTrue(months[0].days.contains(third))
        XCTAssertEqual(months[0].skies[third]?.map(\.uuid), [morning.uuid, evening.uuid])
        XCTAssertEqual(months[0].skies.count, 1)
        XCTAssertEqual(months[1].skies[months[1].days[30]]?.map(\.uuid), [summer.uuid])
    }

    /// 2026년 12월 1일은 화요일. 일요일에 시작하는 달력은 두 칸, 월요일에 시작하면 한 칸을 비운다.
    func testLeadingBlanksFollowTheFirstWeekday() {
        XCTAssertEqual(SkyMonth.months(of: [sky(12, 3, 7)], calendar: calendar)[0].leadingBlanks, 2)
        calendar.firstWeekday = 2
        XCTAssertEqual(SkyMonth.months(of: [sky(12, 3, 7)], calendar: calendar)[0].leadingBlanks, 1)
    }

    func testNoSkiesNoMonths() {
        XCTAssertTrue(SkyMonth.months(of: [], calendar: calendar).isEmpty)
    }

    /// 달력은 Pro 에서 열린다. 시간순 목록은 잠그는 목록에 없다.
    func testCalendarOpensWithPro() {
        XCTAssertEqual(SkyFeature.calendar.tier, .pro)
    }
}
