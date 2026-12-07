import AppIntents
import SwiftUI
import WidgetKit

/// Two widgets, and neither of them is a notification.
///
/// The app's whole argument is that the sky is worth looking up at, so a widget
/// for it must not become the thing you look at instead. Both of these are
/// quiet: no counts, no streaks, nothing that goes red when a day is missed.
/// One shows the day as a board, the other shows the sky you got today, and if
/// you have not been out yet they say so plainly and leave it there.
@main
struct SkyDexWidgets: WidgetBundle {
    var body: some Widget {
        BoardWidget()
        TodaySkyWidget()
        if #available(iOS 18.0, *) {
            SkyCameraControl()
        }
    }
}

/// One tap from Control Center or the Lock Screen to the camera. Taking a sky
/// is free, so unlike the two widgets this is never locked.
@available(iOS 18.0, *)
struct OpenSkyCameraIntent: AppIntent {
    static let title = LocalizedStringResource("하늘 찍기", comment: "Control: open the camera to capture the sky")
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult & OpensIntent {
        // The app's own hand-off for "a sky now" (RootView.onOpenURL) — it opens the camera.
        .result(opensIntent: OpenURLIntent(URL(string: "skydex://handoff/capture")!))
    }
}

@available(iOS 18.0, *)
struct SkyCameraControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.leeo.SkyDex.Capture") {
            ControlWidgetButton(action: OpenSkyCameraIntent()) {
                Label("하늘 찍기", systemImage: "camera")
            }
        }
        .displayName("하늘 찍기")
        .description("카메라를 열어 지금 하늘을 찍습니다.")
    }
}

/// One reading of the shared shelf, at one minute.
struct SkyEntryTimeline: TimelineEntry {
    let date: Date
    let snapshot: SkySnapshot?

    /// The widgets are Pro. The extension cannot ask the App Store, so it reads
    /// the one line the app left (`SkySnapshot.proOpen`). The gallery is never
    /// locked: what you are choosing has to be visible to be chosen.
    var locked = false

    /// Which of the forty-eight this minute falls in. Worked out here rather
    /// than read from the file, because the file is written when the app is open
    /// and this has to be right at three in the morning.
    var nowSlot: Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return SkyBoard.slot(forMinute: (parts.hour ?? 0) * 60 + (parts.minute ?? 0)).id
    }

    /// Today's sky, or nothing. A snapshot left over from another day still
    /// draws a board — the sun moves a minute a day — but it cannot supply a
    /// photograph for a heading that says today.
    var today: SkySnapshot.Latest? {
        guard let snapshot, snapshot.isToday else { return nil }
        return snapshot.latest
    }
}

/// Reads the shelf and wakes at the top of each slot.
///
/// Nothing here fetches, decodes a library, or touches a store. The heaviest
/// thing it does is read a few hundred bytes of JSON that the app already wrote.
///
/// The refresh times are the board's own: the ring has to move when the slot
/// does, and there is no reason to wake in between. Forty-eight boundaries a day
/// is well inside what the system will give a widget, and the app reloads the
/// timeline itself whenever a new sky lands.
struct SkyProvider: TimelineProvider {
    func placeholder(in context: Context) -> SkyEntryTimeline {
        SkyEntryTimeline(date: .now, snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (SkyEntryTimeline) -> Void) {
        completion(SkyEntryTimeline(date: .now, snapshot: SkySnapshot.read(),
                                    locked: !context.isPreview && SkyProvider.isLocked))
    }

    /// Nobody having asked yet reads as open (→ SkySnapshot.proOpen).
    static var isLocked: Bool { SkySnapshot.proOpen == false }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SkyEntryTimeline>) -> Void) {
        let snapshot = SkySnapshot.read()
        let now = Date.now
        var dates = [now]
        var cursor = now
        for _ in 0..<8 {
            guard let next = SkyProvider.nextBoundary(after: cursor) else { break }
            dates.append(next)
            cursor = next
        }
        let locked = SkyProvider.isLocked
        let entries = dates.map { SkyEntryTimeline(date: $0, snapshot: snapshot, locked: locked) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    /// When the board's current slot next changes.
    static func nextBoundary(after date: Date) -> Date? {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let minute = Int(date.timeIntervalSince(start) / 60)
        if let slot = SkyBoard.slots.first(where: { $0.startMinute > minute }) {
            return calendar.date(byAdding: .minute, value: slot.startMinute, to: start)
        }
        // Past the last slot of the day, the next change is midnight.
        return calendar.date(byAdding: .day, value: 1, to: start)
    }
}

/// What stands in a widget's place without Pro.
///
/// Never an empty square — a blank on the home screen reads as broken. It says
/// which widget this is and where it opens, and the whole face is the way there
/// (`SkySnapshot.paywallURL`).
struct WidgetLockedView: View {
    let name: LocalizedStringKey

    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryInline:
                Label("Pro에서 열려요", systemImage: "lock.fill")
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.caption2)
                    Label("Pro에서 열려요", systemImage: "lock.fill").font(.headline)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                VStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(name)
                        .font(.headline)
                    Text("Pro에서 열려요")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .widgetURL(SkySnapshot.paywallURL)
        .accessibilityElement(children: .combine)
    }
}
