import SwiftUI
import UserNotifications

/// 노을 지기 30분 전에 하늘을 담으러 다시 부르는 알림 — 기기 안에서만 예약한다(서버 없음). 무료 기능이라 요금제 게이트가 없다.
/// 위치를 이미 알면(Place 가 저장한 좌표) 날마다 해 지는 시각을 셈해 앞으로 30일을 하루씩 예약한다(64개 한도 안).
/// 위치를 모르면 위치를 따로 묻지 않고, 사람이 고른 시각에 매일 울린다. 누르면 바로 찍는 화면을 연다.
enum ComebackReminder {
    static let onKey = "comeback.on"
    /// 위치를 모를 때 쓰는 시각. 자정부터 센 분.
    static let timeKey = "comeback.minutes"
    static let defaultMinutes = 17 * 60
    static let days = 30
    /// 노을 몇 분 전에 울리는가.
    static let lead = 30.0
    private static let idPrefix = "comeback.day."
    private static let link = "skydex://handoff/capture"

    /// Place 가 좌표를 저장해 두었는가 (위치 권한을 받은 적이 있다).
    static var knowsPlace: Bool { UserDefaults.standard.object(forKey: "skydex.latitude") is Double }

    /// 그날 노을 30분 전. 해가 지지 않는 날이면 nil.
    static func fireDate(on day: Date, latitude: Double, longitude: Double, calendar: Calendar = .current) -> Date? {
        guard let sunset = SunTimes(date: day, latitude: latitude, longitude: longitude, calendar: calendar).sunset else { return nil }
        return calendar.startOfDay(for: day).addingTimeInterval((sunset - lead) * 60)
    }

    /// 켜져 있으면 다시 채우고, 꺼져 있으면 지운다.
    @MainActor static func refresh() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: (0..<days).map { idPrefix + "\($0)" })
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: onKey) else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "곧 노을이 져요")
        content.sound = .default
        content.userInfo = ["link": link]

        guard knowsPlace,
              let latitude = defaults.object(forKey: "skydex.latitude") as? Double,
              let longitude = defaults.object(forKey: "skydex.longitude") as? Double else {
            // 위치를 모르면 고른 시각에 매일.
            let minutes = defaults.object(forKey: timeKey) as? Int ?? defaultMinutes
            content.body = String(localized: "오늘 하늘은 어떤 색일까요? 한 장 담아 보세요.")
            center.add(UNNotificationRequest(identifier: idPrefix + "0", content: content, trigger: UNCalendarNotificationTrigger(
                dateMatching: DateComponents(hour: minutes / 60, minute: minutes % 60), repeats: true)))
            return
        }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        var n = 0
        for offset in 0...days where n < days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = fireDate(on: day, latitude: latitude, longitude: longitude, calendar: calendar),
                  fire > .now else { continue }
            let sunset = fire.addingTimeInterval(lead * 60)
            content.body = String(localized: "오늘 해는 \(sunset.formatted(date: .omitted, time: .shortened))에 져요. 노을 하늘을 한 장 담아 보세요.")
            let when = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: idPrefix + "\(n)", content: content.copy() as! UNNotificationContent,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            n += 1
        }
    }
}

/// 알림을 누르면 찍는 화면을 연다(skydex://handoff/capture → RootView). 앱이 앞에 있어도 배너를 보인다.
final class ComebackReminderDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = ComebackReminderDelegate()

    /// `@MainActor` 가 없으면 끝났다는 답이 메인 밖에서 나가 UIKit 이 앱을 멈춘다(알림을 누르면 꺼짐).
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let link = response.notification.request.content.userInfo["link"] as? String,
              let url = URL(string: link) else { return }
        await MainActor.run { UIApplication.shared.open(url) }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// 설정의 스위치 하나 (+ 위치를 모르면 시각). 처음 켤 때 권한을 묻고, 막혀 있으면 설정 앱으로 가는 한 줄을 보인다.
struct ComebackReminderRows: View {
    let title: LocalizedStringKey
    @AppStorage(ComebackReminder.onKey) private var on = false
    @AppStorage(ComebackReminder.timeKey) private var minutes = ComebackReminder.defaultMinutes
    @State private var denied = false

    var body: some View {
        Toggle(title, isOn: $on)
            .onChange(of: on) { _, isOn in
                guard isOn else { return ComebackReminder.refresh() }
                Task {
                    let granted = (try? await UNUserNotificationCenter.current()
                        .requestAuthorization(options: [.alert, .sound])) ?? false
                    denied = !granted
                    if !granted { on = false }
                    ComebackReminder.refresh()
                }
            }
            .task {
                let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                denied = on && status == .denied
            }
        // 위치를 알면 노을 시각을 셈하고, 모르면 사람이 고른 시각에 울린다.
        if on, !ComebackReminder.knowsPlace {
            DatePicker("시간", selection: time, displayedComponents: .hourAndMinute)
        }
        if denied {
            Button("알림이 꺼져 있어요. 설정에서 켜 주세요.") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .font(.footnote)
        }
    }

    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            ComebackReminder.refresh()
        }
    }
}
