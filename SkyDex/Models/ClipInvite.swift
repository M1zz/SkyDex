//
//  ClipInvite.swift
//  SkyDex · SkyDexClip
//
//  친구에게 오늘의 하늘 보내기 — 링크 하나로 앱 없이 내 하늘색 카드를 본다.
//  링크는 Apple 이 앱 클립마다 주는 기본 주소다. 앱이 깔려 있으면 앱이, 없으면 앱 클립이 열린다.
//  링크에는 색(hex) · 찍은 시각 · 동네 이름만 담는다. 사진과 좌표는 담지 않는다.
//

import Foundation

struct ClipInvite: Equatable, Identifiable {
    /// "#7FB3E6" 꼴.
    var hex: String
    var capturedAt: Date
    /// "마포구" 같은 동네 이름. 모르면 nil.
    var place: String?

    var id: String { url.absoluteString }
    var rgb: RGB { RGB(hex: hex) ?? RGB(r: 0.5, g: 0.5, b: 0.5) }

    private static let base = "https://appclip.apple.com/id?p=com.leeo.SkyDex.Clip"
    private static let group = "group.com.leeo.SkyDex"
    private static let handoffKey = "clipInvite"
    /// 이보다 이른 시각은 받지 않는다 (2020-01-01).
    private static let earliest = Date(timeIntervalSince1970: 1_577_836_800)

    init(hex: String, capturedAt: Date, place: String? = nil) {
        self.hex = RGB(hex: hex)?.hex ?? "#808080"
        self.capturedAt = Date(timeIntervalSince1970: capturedAt.timeIntervalSince1970.rounded(.down))
        self.place = place.map(Self.oneLine).flatMap { $0.isEmpty ? nil : String($0.prefix(30)) }
    }

    init?(url: URL?) {
        guard let url, url.host == "appclip.apple.com",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard let color = value("c"), color.count == 6, color.allSatisfy(\.isHexDigit), let rgb = RGB(hex: color),
              let text = value("t"), text.count <= 11, let seconds = Int(text) else { return nil }
        let date = Date(timeIntervalSince1970: TimeInterval(seconds))
        guard date >= Self.earliest, date <= Date().addingTimeInterval(86_400) else { return nil }
        hex = rgb.hex
        capturedAt = date
        place = value("w").map(Self.oneLine).flatMap { $0.isEmpty || $0.count > 30 ? nil : $0 }
    }

    var url: URL {
        var parts = URLComponents(string: Self.base)!
        var items = parts.queryItems ?? []
        items.append(URLQueryItem(name: "c", value: String(hex.dropFirst())))
        items.append(URLQueryItem(name: "t", value: String(Int(capturedAt.timeIntervalSince1970))))
        if let place { items.append(URLQueryItem(name: "w", value: place)) }
        parts.queryItems = items
        return parts.url!
    }

    private static func oneLine(_ text: String) -> String {
        String(text.filter { !$0.isNewline && $0.unicodeScalars.first?.properties.generalCategory != .control })
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: 앱 클립 → 앱

    /// 앱 클립이 담아 둔다 — 앱을 받아 처음 열면 친구의 하늘이 그대로 뜬다.
    func keepForApp() {
        UserDefaults(suiteName: Self.group)?.set(url.absoluteString, forKey: Self.handoffKey)
    }

    /// 앱이 한 번 꺼내 간다.
    static func takeFromClip() -> ClipInvite? {
        guard let defaults = UserDefaults(suiteName: group), let text = defaults.string(forKey: handoffKey) else { return nil }
        defaults.removeObject(forKey: handoffKey)
        return ClipInvite(url: URL(string: text))
    }
}
