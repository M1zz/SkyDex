import CoreLocation
import Observation

/// Roughly where the phone is, for one purpose: working out when the sun rises
/// and sets so the board's reference colours land at the right time of day.
///
/// Asked for once, at kilometre accuracy, and kept in `UserDefaults` — a city is
/// close enough for a sunrise and a coordinate that precise is not worth holding.
/// It is never written to a `SkyEntry`. Photos still carry no location, and the
/// board is still a single axis: what time it was.
///
/// Refusing is a normal answer. The board falls back to a default coordinate and
/// keeps working; the colours are then right for somewhere else, which is what
/// the app did for everyone before this existed.
@Observable
@MainActor
final class Place: NSObject {

    /// Seoul, because that is where this app was written and a fallback has to be
    /// somewhere. Anywhere temperate would do.
    static let fallback = (latitude: 37.5665, longitude: 126.9780)

    private(set) var latitude: Double
    private(set) var longitude: Double

    /// True once a real fix has been stored, so the UI can say the colours are
    /// aimed at nowhere in particular yet.
    private(set) var isKnown: Bool

    private let manager = CLLocationManager()
    private let defaults = UserDefaults.standard

    override init() {
        let saved = defaults.object(forKey: "skydex.latitude") as? Double
        latitude = saved ?? Place.fallback.latitude
        longitude = defaults.object(forKey: "skydex.longitude") as? Double
            ?? Place.fallback.longitude
        isKnown = saved != nil
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// 친구에게 보내는 하늘 카드에 적을 동네 이름 (→ ClipInvite.swift). 위치를 모르면 nil.
    /// 저장해 둔 대략의 좌표를 동네 이름으로만 바꾼다 — 좌표 자체는 링크에 넣지 않는다.
    static func areaName() async -> String? {
        let defaults = UserDefaults.standard
        guard let latitude = defaults.object(forKey: "skydex.latitude") as? Double,
              let longitude = defaults.object(forKey: "skydex.longitude") as? Double else { return nil }
        let marks = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: latitude, longitude: longitude))
        guard let mark = marks?.first else { return nil }
        return mark.subLocality ?? mark.locality ?? mark.administrativeArea
    }

    /// Call when the board appears. Asks the first time and then only takes a
    /// fresh reading, which matters for someone who travels a time zone.
    func refresh() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        default:
            break
        }
    }

}

/// The callbacks arrive on the queue the manager was created on, which is the
/// main one — `Place` is `@MainActor`, so it could only have been built there.
/// `@preconcurrency` states that rather than routing every fix through a hop
/// that would not change when or where it runs.
extension Place: @preconcurrency CLLocationManagerDelegate {

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus == .authorizedWhenInUse
            || manager.authorizationStatus == .authorizedAlways
        else {
            // Refused, or not allowed to be asked. The last known coordinate,
            // or the fallback, is the final answer for this launch.
            return
        }
        manager.requestLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        latitude = coordinate.latitude
        longitude = coordinate.longitude
        isKnown = true
        defaults.set(latitude, forKey: "skydex.latitude")
        defaults.set(longitude, forKey: "skydex.longitude")
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Nothing to do and nothing to say. The last known coordinate, or the
        // fallback, is still a usable answer for a sunrise.
    }
}
