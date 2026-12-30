import LeeoKit
import StoreKit
import SwiftUI

/// The gear behind the archive.
///
/// This app has almost no settings and should keep it that way — the board is
/// not configurable, the colours are not adjustable, and a screen full of
/// switches would suggest otherwise. Four things earn a row: where the photos
/// are kept, what you have paid for, how to say something to whoever wrote
/// this, and the version.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    /// What the user asked for. What is actually running is
    /// `SkyDexApp.usesCloud`, decided when the store opened, and the two can
    /// disagree until the app is next launched.
    @State private var chosenCloud: Bool?
    /// 동기화하지 않는 기기인데 iCloud 에 예전 하늘이 있다 (→ Support/SkyRecovery.swift).
    @State private var hasOldSkies = false
    @State private var willPull = false

    @State private var plans = SkyStore.shared
    @State private var paywall: SkyFeature?
    @State private var managingSubscription = false
    @State private var showingGraduation = false

    /// LeeoKit's developer switch — seven taps on the version row. The same
    /// flag gates its feedback inbox, so the two developer rows appear together
    /// or not at all.
    @AppStorage("dev.masterMode") private var devMode = false

    var body: some View {
        NavigationStack {
            LeeoSettingsList(SkyDexSpec.self) {
                planSection
            } content: {
                // 노을 지기 30분 전 알림 — 무료 (→ Support/ComebackReminder.swift)
                Section {
                    ComebackReminderRows(title: "노을 알림")
                }

                Section {
                    // 이어 쓰기(동기화)는 Pro 다. 백업과 복원은 아래 '정보 ▸ 백업 및 복원' 에 무료로 있다. 잠겨 있으면 켜는 순간 Pro 를 앞에 세운 페이월이 뜨고, 스위치는 꺼진 채로 둔다.
                    // 이미 이 기기에 있는 하늘은 그대로다 — 꺼도 지워지지 않는다.
                    Toggle(isOn: cloudSwitch) {
                        HStack {
                            Text("여러 기기에서 이어 쓰기")
                            if !cloudIsOpen { PlanLockBadge(feature: .cloud) }
                        }
                    }
                    if hasOldSkies {
                        Button("iCloud에 있는 예전 하늘 가져오기") {
                            SkyDexApp.pullOnNextLaunch()
                            willPull = true
                        }
                        .disabled(willPull)
                    }
                } header: {
                    Text("보관")
                } footer: {
                    // Two sentences at most: what is true now, and — only when
                    // it applies — what is waiting on a relaunch.
                    Text(storageFooter)
                }

                if devMode {
                    Section {
                        NavigationLink {
                            LeeoUsageStatsView<SkyDexSpec>()
                        } label: {
                            Label("사용 통계", systemImage: "chart.bar")
                        }
                    } header: {
                        Text("개발자")
                    } footer: {
                        Text("설치 수와 버전 분포. 읽으려면 허브 컨테이너의 read 권한이 필요합니다.")
                    }
                }
            }
            // 피사계 심도: 요금제 · 평생 전환 시트가 뜬 동안 설정이 뒤로 물러난다.
            .leeoDepth(paywall != nil || showingGraduation)
            .task {
                guard !cloudIsOpen, !SkyDexApp.usesCloud else { return }
                hasOldSkies = (try? await SkyRecovery.cloudHasSkies()) ?? false
            }
            .paywall(for: $paywall)
            .sheet(isPresented: $showingGraduation) {
                LeeoGraduationOfferView(graduate: plans.product(SkyProducts.graduateID)) {
                    await plans.refresh()
                }
            }
            .manageSubscriptionsSheet(isPresented: $managingSubscription)
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료", systemImage: "checkmark") { dismiss() }
                }
            }
        }
    }

    /// The switch as it is shown: on only when it is both asked for and open.
    private var cloudSwitch: Binding<Bool> {
        Binding {
            (chosenCloud ?? SkyDexApp.wantsCloud) && cloudIsOpen
        } set: { on in
            if on, !cloudIsOpen {
                paywall = .cloud
                return
            }
            chosenCloud = on
            SkyDexApp.setWantsCloud(on)
        }
    }

    /// Pro 이거나, 예전부터 무료로 동기화하던 기기.
    private var cloudIsOpen: Bool { plans.allows(.cloud) || SkyDexApp.keepsCloud }

    /// 설정 맨 위 '요금제와 응원': 지금 쓰는 칸 · 올리기 · 개발자 응원하기 · 선물하기 (LeeoKit 이 그린다).
    /// 구독 관리 · 평생으로 바꾸기는 내 회원 카드 안에, 구매 복원 · 코드 사용은 요금제 화면 아래에 있다.
    private var planSection: some View {
        LeeoPlanSection<SkyDexSpec>(tiers: ["Plus", "Pro"], plan: plans.tier.plan,
                                    tipJar: plans.tipJar, gifts: plans.store.gifts) {
            PaywallView()
        } manage: {
            if plans.subscription != nil {
                Button("구독 관리") { managingSubscription = true }
                if plans.product(SkyProducts.graduateID) != nil, !plans.ownsLifetime(.pro) {
                    Button(LeeoLadderText.switchToLifetimeEntry) { showingGraduation = true }
                }
            }
        }
    }

    private var storageFooter: String {
        let now = CloudSync.shared.line
        guard willPull || (cloudSwitch.wrappedValue != SkyDexApp.usesCloud && !SkyDexApp.isPulling) else { return now }
        return now + "\n" + String(localized: "바꾼 것은 앱을 다시 열 때 적용됩니다.")
    }
}
