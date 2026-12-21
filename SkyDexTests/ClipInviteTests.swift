//
//  ClipInviteTests.swift
//  하늘색
//
//  친구에게 보내는 하늘 링크 (→ ClipInvite.swift) — 색 · 시각 · 동네가 그대로 돌아오고, 이상한 값은 거른다.
//

import XCTest
@testable import SkyDex

final class ClipInviteTests: XCTestCase {
    private let base = "https://appclip.apple.com/id?p=com.leeo.SkyDex.Clip"

    func testInviteLinkRoundTrips() throws {
        let invite = ClipInvite(hex: "#7fb3e6", capturedAt: Date(timeIntervalSince1970: 1_766_400_000.7), place: "마포구")
        XCTAssertEqual(invite.hex, "#7FB3E6")
        XCTAssertEqual(invite.url.host, "appclip.apple.com")
        let received = try XCTUnwrap(ClipInvite(url: invite.url))
        XCTAssertEqual(received, invite)
        XCTAssertEqual(received.place, "마포구")
        XCTAssertNil(ClipInvite(url: ClipInvite(hex: "#000000", capturedAt: .now).url)?.place)
    }

    func testInviteRejectsOddLinks() {
        XCTAssertNil(ClipInvite(url: URL(string: "https://example.com/id?c=7FB3E6&t=1766400000")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&t=1766400000")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&c=ZZZZZZ&t=1766400000")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&c=7FB3E&t=1766400000")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&c=7FB3E6&t=12")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&c=7FB3E6&t=99999999999")))
        XCTAssertNil(ClipInvite(url: URL(string: base + "&c=7FB3E6")))
        let long = ClipInvite(url: URL(string: base + "&c=7FB3E6&t=1766400000&w=" + String(repeating: "a", count: 31)))
        XCTAssertNotNil(long)
        XCTAssertNil(long?.place)
    }
}
