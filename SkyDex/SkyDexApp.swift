import AppIntents
import LeeoKit
import SwiftData
import SwiftUI
import UserNotifications

@main
struct SkyDexApp: App {
    private let container: ModelContainer
    @Environment(\.scenePhase) private var scenePhase
    /// 친구가 링크로 보낸 하늘 (→ ClipInvite.swift)
    @State private var friendSky: ClipInvite?

    init() {
        // 백업 금고 · 사용량 기록 · 분석 싱크 · 크래시 진단 · 사용현황 스냅샷. 전부 실패해도
        // 앱은 그대로 돈다 — 이 줄이 앱의 동작을 좌우해서는 안 된다.
        // 금고가 예약된 복원을 적용해야 하므로 저장소를 열기 전에 켠다.
        LeeoKit.bootstrap(SkyDexSpec.self)

        let container = SkyDexApp.makeContainer()
        CloudSync.shared.begin(syncing: SkyDexApp.usesCloud)
        // Before any `@Query` is live, so the repair is not racing a view that
        // is already reading the rows it rewrites.
        SkyEntry.repairLegacyRows(in: container.mainContext)
        self.container = container
        // Siri · Spotlight 인텐트가 같은 저장소를 읽게 한다 (→ Support/SkyIntents.swift).
        AppDependencyManager.shared.add(dependency: container)
        // 노을 알림을 누르면 바로 찍는 화면을 연다 (→ Support/ComebackReminder.swift).
        UNUserNotificationCenter.current().delegate = ComebackReminderDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                // 앱 색(AccentColor)을 직접 단다. 없으면 이 기기에서 시스템 파랑으로 나왔다.
                .tint(Color("AccentColor"))
                // 아랍어에서는 숫자 0-9 · 그레고리력. 다른 언어는 기기 그대로 (→ Support/SkyLocale.swift).
                .environment(\.locale, SkyLocale.current)
                .environment(\.calendar, SkyLocale.calendar)
                // 개발자가 보낸 의견에 답장하면, 앱이 앞으로 올 때 답장을 시트로 보여 준다 (LeeoKit).
                .leeoFeedbackReplyNotice(SkyDexSpec.self)
                // 감사 · 축하, 그리고 두 번째 실행부터 Siri 에게 할 말을 한 번 알린다 (LeeoKit).
                .leeoCelebrations(appName: SkyDexSpec.displayName)
                // 하늘을 담은 뒤 즐겁게 쓰는지 한 번 묻는다 (만족 → 리뷰, 아쉬움 → 의견, LeeoKit)
                .leeoSatisfactionCheck(SkyDexSpec.self)
                // App Store 이벤트 링크(<번들 ID>://paywall)로 열리면 요금제를 띄운다 (LeeoKit).
                .leeoPaywallLink { PaywallView() }
                .storeFallbackNotice()
                // 창 크기로 접힘을 재서 아래로 흘린다. 시트 · 알림창도 접힌 선을 비킨다 (LeeoKit Fold).
                .foldAware()
                // 친구가 보낸 하늘 — 앱이 깔려 있으면 앱 클립 대신 여기로 온다. 앱 클립에서 보고 앱을 깔았으면 처음 열 때 꺼낸다.
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let invite = ClipInvite(url: activity.webpageURL) { friendSky = invite }
                }
                .task { if friendSky == nil { friendSky = ClipInvite.takeFromClip() } }
                .sheet(item: $friendSky) { invite in
                    NavigationStack {
                        ScrollView { SkyCardView(invite: invite).padding(20) }
                            .navigationTitle(Text("친구가 보낸 하늘"))
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) { Button("닫기") { friendSky = nil } }
                            }
                    }
                    .presentationDetents([.medium, .large])
                }
                // Spotlight 에 싣는 하늘을 지금 것에 맞춘다. 열 때 한 번, 뒤로 보낼 때마다.
                .task { await SkyLibrary.reindex(container) }
                // 산 것 · 먼저 쓴 사람 · 파는 상품을 켤 때 한 번 읽는다 (→ Support/SkyPlan.swift).
                .task { await SkyStore.shared.refresh() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background { Task { await SkyLibrary.reindex(container) } }
                    // 노을 알림을 앞으로 30일, 지금 위치로 다시 셈한다.
                    if phase == .background { ComebackReminder.refresh() }
                    // 다른 기기에서 산 것 · 해지 · 환불을 앞으로 나올 때마다 다시 읽는다.
                    if phase == .active { Task { await SkyStore.shared.refresh() } }
                }
        }
        .modelContainer(container)
    }

    /// `.modelContainer(for:)` calls `fatalError` when the store will not open,
    /// which turns any schema problem into an app that cannot launch — and an
    /// app that cannot launch cannot be fixed from the inside. So the store is
    /// opened by hand, and a store that refuses is moved aside rather than
    /// deleted: the rows are still on disk if they turn out to be recoverable,
    /// and meanwhile the app starts.
    ///
    /// Four attempts, in order of how much they cost the collection. The store
    /// on disk is the same file every time — only what is done with it changes.
    private static func makeContainer() -> ModelContainer {
        #if DEBUG
        if ScreenshotDemo.isOn { return ScreenshotDemo.makeContainer() }
        #endif
        settleInstall()

        // 1. iCloud, for whoever it is on for (→ `shouldSync`), or for the one
        //    run that fetches skies collected before (→ Support/SkyRecovery.swift).
        //    Rows already on disk stay put and start uploading.
        isPulling = UserDefaults.standard.bool(forKey: pullKey)
        if isPulling || syncsAtLaunch,
           let synced = try? ModelContainer(for: SkyEntry.self, configurations: cloudConfiguration) {
            usesCloud = true
            return synced
        }

        // 2. The same file without sync. A missing entitlement, an unsigned
        //    build, a container that was never provisioned — every one of those
        //    is a reason not to sync and none of them is a reason to touch a
        //    photograph. This is what the app was before iCloud existed.
        if let local = try? ModelContainer(for: SkyEntry.self, configurations: localConfiguration) { return local }

        // 3. Only now is the store itself the suspect.
        archiveStore()
        if let fresh = try? ModelContainer(for: SkyEntry.self, configurations: localConfiguration) { return fresh }

        // 4. Last resort: run without persistence rather than not at all — and say so.
        return StoreFallback.memoryContainer(
            schema: Schema([SkyEntry.self]),
            after: CocoaError(.fileReadCorruptFile)
        )
    }

    /// The private database of the app's own container — the user's iCloud, not
    /// the developer's. Nothing here is readable by anyone else, and no server
    /// of ours is involved in holding it.
    ///
    /// Named rather than `.automatic` so a build signed with the wrong
    /// entitlement fails at step 1 and falls through to the local store, instead
    /// of quietly syncing somewhere unintended.
    private static let cloudConfiguration = ModelConfiguration(
        url: StoreLocation.url,
        cloudKitDatabase: .private(cloudContainer)
    )

    /// Steps 2 and 3: the same file. Left unsaid, SwiftData syncs with whatever
    /// container the entitlement names — so it has to say `.none`, or the photos
    /// keep going up behind a screen that says they don't.
    static let localConfiguration = ModelConfiguration(url: StoreLocation.url, cloudKitDatabase: .none)

    /// Named in one place: the configuration opens it, and `CloudSync` asks it
    /// whether there is an account to sync with.
    static let cloudContainer = "iCloud.com.leeo.SkyDex"

    /// Set once, by `makeContainer`, before any view exists.
    private(set) static var usesCloud = false

    /// The switch in the settings screen. Read once, at launch: a store cannot
    /// change its mind about syncing while it is open, so the screen says the
    /// change waits for the next launch rather than pretending otherwise.
    static let cloudEnabledKey = "skydex.cloud.enabled"

    /// 무료로도 동기화하던 기기인가. 이 버전 전에는 요금제와 상관없이 모든 기기가 동기화했다.
    /// 그때부터 쓰던 기기는 그대로 둔다 — 쓰던 것을 잃는 사람이 없게. 처음 켤 때 한 번 정한다.
    private static let cloudKeptKey = "skydex.cloud.kept"
    /// 지난번에 영수증을 읽었을 때 Pro 였는가. 저장소는 영수증보다 먼저 열리므로 적어 둔 답을 본다.
    private static let cloudProKey = "skydex.cloud.pro"
    /// iCloud 의 옛 하늘을 한 번 받아 오기로 했는가 (→ Support/SkyRecovery.swift).
    private static let pullKey = "skydex.cloud.pullOnce"

    static var keepsCloud: Bool { UserDefaults.standard.bool(forKey: cloudKeptKey) }

    /// 스위치가 서 있는 자리. 손대지 않았으면 예전부터 동기화하던 기기와 Pro 는 켜져 있다.
    static var wantsCloud: Bool {
        UserDefaults.standard.object(forKey: cloudEnabledKey) as? Bool
            ?? (keepsCloud || UserDefaults.standard.bool(forKey: cloudProKey))
    }

    static func setWantsCloud(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: cloudEnabledKey)
    }

    /// 영수증을 읽은 뒤 적어 둔다. 다음 실행부터 쓴다.
    static func notePro(_ isPro: Bool) {
        UserDefaults.standard.set(isPro, forKey: cloudProKey)
    }

    /// 이번 실행을 동기화하며 열 것인가.
    /// - chosen: 설정에서 고른 것(없으면 nil) · kept: 예전부터 동기화하던 기기 · isPro: Pro 를 가졌다
    /// - open: 이 기기에서 Pro 기능이 열려 있다(상품을 아직 팔지 않는 기기 포함). 이때는 직접 켠 사람만.
    static func shouldSync(chosen: Bool?, kept: Bool, isPro: Bool, open: Bool) -> Bool {
        if chosen == false { return false }
        return kept || isPro || (chosen == true && open)
    }

    private static var syncsAtLaunch: Bool {
        let defaults = UserDefaults.standard
        return shouldSync(chosen: defaults.object(forKey: cloudEnabledKey) as? Bool, kept: keepsCloud,
                          isPro: defaults.bool(forKey: cloudProKey), open: SkySnapshot.proOpen ?? false)
    }

    /// 옛 하늘을 받아 오려고 이번 실행만 동기화하는가.
    private(set) static var isPulling = false

    static func pullOnNextLaunch() { UserDefaults.standard.set(true, forKey: pullKey) }
    /// 다 받았으면 다음 실행부터는 다시 이 기기에만 둔다.
    static func pullFinished() { UserDefaults.standard.removeObject(forKey: pullKey) }

    /// 처음 켤 때 한 번. 이미 저장 파일이 있으면 예전부터 동기화하던 기기이고,
    /// 없으면 새 설치다 — 되찾을 하늘이 iCloud 에 있는지 찾아본다.
    private static func settleInstall() {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: cloudKeptKey) == nil else { return }
        let existing = FileManager.default.fileExists(atPath: storeDirectory.appending(path: "default.store").path)
        defaults.set(existing, forKey: cloudKeptKey)
        if !existing { SkyRecovery.expect() }
    }

    /// Where `default.store` is: the app's own Application Support, not the
    /// app group — a locked file in a shared container gets a suspended app
    /// killed with `0xdead10cc` (→ Support/StoreLocation.swift).
    private static var storeDirectory: URL {
        StoreLocation.url.deletingLastPathComponent()
    }

    private static func archiveStore() {
        let base = storeDirectory.appending(path: "default.store").path
        let stamp = Int(Date().timeIntervalSince1970)
        for suffix in ["", "-shm", "-wal"] {
            let from = URL(fileURLWithPath: base + suffix)
            let to = URL(fileURLWithPath: "\(base)\(suffix).unreadable-\(stamp)")
            try? FileManager.default.moveItem(at: from, to: to)
        }
    }
}

// MARK: - 저장소를 못 연 날
//
// 원래 저장소를 못 열면 이번 실행만 메모리에서 연다. 디스크의 기록은 건드리지 않는다.
// 예전에는 아무 말 없이 넘어가서, 사용자는 저장되는 줄 알고 계속 적었다 — 이제는 알린다.

enum StoreFallback {
    /// 이번 실행이 임시(메모리) 저장소로 열렸는가
    private(set) static var isActive = false

    static func memoryContainer(schema: Schema, after error: Error) -> ModelContainer {
        isActive = true
        print("⚠️ 저장소를 열지 못해 이번 실행은 메모리에서 엽니다: \(error)")
        do {
            return try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            )
        } catch {
            // 메모리 저장소마저 안 되는 건 스키마 자체가 잘못된 것 — 개발 중에 바로 드러난다
            fatalError("메모리 저장소도 열지 못함: \(error)")
        }
    }
}

extension View {
    /// 임시 저장소로 열렸으면 한 번 알린다. 앱의 맨 바깥 화면에 붙인다.
    func storeFallbackNotice() -> some View {
        modifier(StoreFallbackNotice())
    }
}

private struct StoreFallbackNotice: ViewModifier {
    @State private var isPresented = StoreFallback.isActive

    func body(content: Content) -> some View {
        content.alert("기록을 열지 못했어요", isPresented: $isPresented) {
        } message: {
            Text("저장된 기록은 지워지지 않았어요. 다만 지금 적는 내용은 저장되지 않으니, 앱을 껐다 켜 보세요.")
        }
    }
}
