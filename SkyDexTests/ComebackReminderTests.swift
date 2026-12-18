import XCTest
@testable import SkyDex

/// 노을 알림은 그날 해 지기 30분 전에 울린다. 서울의 동지 무렵이면 오후 4시 반과 5시 사이다.
final class ComebackReminderTests: XCTestCase {
    func testFiresHalfAnHourBeforeSunset() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18))!
        let fire = try XCTUnwrap(ComebackReminder.fireDate(on: day, latitude: 37.5665, longitude: 126.9780, calendar: calendar))
        let sunset = try XCTUnwrap(SunTimes(date: day, latitude: 37.5665, longitude: 126.9780, calendar: calendar).sunset)
        XCTAssertEqual(fire, calendar.startOfDay(for: day).addingTimeInterval((sunset - 30) * 60))
        let minute = calendar.component(.hour, from: fire) * 60 + calendar.component(.minute, from: fire)
        XCTAssertTrue((16 * 60 + 30)...(17 * 60) ~= minute, "\(minute)")
    }

    func testNoReminderWhereTheSunDoesNotSet() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Oslo")!
        // 북극권 한여름 — 해가 지지 않는다.
        let midsummer = calendar.date(from: DateComponents(year: 2026, month: 6, day: 21))!
        XCTAssertNil(ComebackReminder.fireDate(on: midsummer, latitude: 78.2, longitude: 15.6, calendar: calendar))
    }
}
