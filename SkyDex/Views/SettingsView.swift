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
    /// 처음부터 고르는 페이월(들어온 기능 없이).
    @State private var showingPlans = false
    @State private var managingSubscription = false
    @State private var showingGraduation = false
    @State private var redeemingCode = false

    /// LeeoKit's developer switch — seven taps on the version row. The same
    /// flag gates its feedback inbox, so the two developer rows appear together
    /// or not at all.
    @AppStorage("dev.masterMode") private var devMode = false

    var body: some View {
        NavigationStack {
            List {
                planSection

                // 노을 지기 30분 전 알림 — 무료 (→ Support/ComebackReminder.swift)
                Section {
                    ComebackReminderRows(title: "노을 알림")
                }

                Section {
                    // 이어 쓰기(동기화)는 Pro 다. 백업과 복원은 아래 '지원 ▸ 백업 및 복원' 에 무료로 있다. 잠겨 있으면 켜는 순간 Pro 를 앞에 세운 페이월이 뜨고, 스위치는 꺼진 채로 둔다.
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

                Section {
                    // 피드백 보내기 · 리뷰 남기기 · 개인정보 처리방침 · 지원 페이지 ·
                    // 버전(7번 탭하면 개발자 모드). 전부 LeeoKit이 준다.
                    LeeoSupportSection<SkyDexSpec>()
                    // 앞으로 만들 기능 — 원본은 SkyDexRoadmap.swift. 설정을 늘리는 줄이 아니라 알리는 줄이다.
                    NavigationLink(LeeoRoadmapText.entry) { RoadmapScreen() }
                    LeeoShareAppLink<SkyDexSpec>()
                } header: {
                    Text("지원")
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
            .task {
                guard !cloudIsOpen, !SkyDexApp.usesCloud else { return }
                hasOldSkies = (try? await SkyRecovery.cloudHasSkies()) ?? false
            }
            .paywall(for: $paywall)
            .sheet(isPresented: $showingPlans) { PaywallView() }
            .sheet(isPresented: $showingGraduation) {
                LeeoGraduationOfferView(graduate: plans.product(SkyProducts.graduateID)) {
                    await plans.refresh()
                }
            }
            .manageSubscriptionsSheet(isPresented: $managingSubscription)
            .offerCodeRedemption(isPresented: $redeemingCode) { _ in
                Task { await plans.refresh() }
            }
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

    /// 설정 맨 위 '요금제와 응원': 지금 쓰는 칸, 구독 관리, 평생으로 바꾸기, 내 회원 카드, 개발자 응원하기, 선물하기, 복원.
    private var planSection: some View {
        Section {
            // 산 사람은 눌러서 내 회원 카드로 들어간다
            LeeoPlanLink<SkyDexSpec>(plans.tier.plan) {
                HStack {
                    Text("지금 쓰는 칸")
                    Spacer()
                    Text(plans.tier.title).foregroundStyle(.secondary)
                }
            } plans: {
                PaywallView()
            }
            if plans.tier < .pro {
                Button(plans.tier == .free ? "Plus · Pro 보기" : "Pro로 올리기") { showingPlans = true }
            }
            // 구독 중일 때만. 구독을 관리하는 자리 바로 옆에 평생으로 옮겨 가는 길을 늘 둔다.
            if plans.subscription != nil {
                Button("구독 관리") { managingSubscription = true }
                if plans.product(SkyProducts.graduateID) != nil, !plans.ownsLifetime(.pro) {
                    Button(LeeoLadderText.switchToLifetimeEntry) { showingGraduation = true }
                }
            }
            // 개발자 응원하기: 판매 중인 팁이 있어야 선다.
            LeeoTipJarLink<SkyDexSpec>(tipJar: plans.tipJar)
            if let first = plans.store.gifts.first, let last = plans.store.gifts.last {
                GiftLink(first: first, last: last, gifts: plans.store.gifts)
            }
            Button("구매 복원") { Task { await plans.restore() } }
                .disabled(plans.isWorking)
            Button("코드 사용") { redeemingCode = true }
                .disabled(plans.isWorking)
        } header: {
            Text(LeeoTipText.planSection)
        } footer: {
            Text(plans.isEarlySky
                 ? String(localized: "먼저 하늘을 모아 주신 분께는 Pro를 그대로 드려요. 고마워요.")
                 : String(localized: "판 · 기록 · 사진 저장과 공유는 값을 받지 않아요. Plus와 Pro는 구독이나 평생 중에서 골라요."))
        }
    }

    private var storageFooter: String {
        let now = CloudSync.shared.line
        guard willPull || (cloudSwitch.wrappedValue != SkyDexApp.usesCloud && !SkyDexApp.isPulling) else { return now }
        return now + "\n" + String(localized: "바꾼 것은 앱을 다시 열 때 적용됩니다.")
    }
}

// MARK: - 선물하기

/// 설정 ▸ 선물하기. 들어가면 칸 · 기간(Plus · Pro 1개월 · 1년)을 고르고 선물하는 한 화면이다(LeeoKit `LeeoGiftPickerView`).
/// ⚠️ 상품이 App Store 에서 와야 줄이 선다(`isAvailable`). 이미 보냈거나 결제만 되고 코드를 못 받은 선물이 있으면 늘 선다.
/// ⚠️ 선물 엔진은 따로 지켜본다 — 상품은 앱이 뜬 뒤에 온다. 적힌 순서대로 불러오므로 마지막이 오면 다 온 것이다.
/// ⚠️ 선물 화면 문구는 LeeoKit 카탈로그(`LeeoGiftText`)에 있다. 설정 줄 "선물하기" 만 앱 카탈로그에 있다.
private struct GiftLink: View {
    @ObservedObject var first: LeeoGiftStore
    @ObservedObject var last: LeeoGiftStore
    let gifts: [LeeoGiftStore]
    @State private var showSupport = false

    private var senders: [LeeoGiftStore] {
        gifts.filter { $0.isAvailable || $0.pendingCount > 0 || !$0.sentGifts.isEmpty }
    }

    var body: some View {
        let senders = self.senders
        if !senders.isEmpty {
            NavigationLink {
                LeeoGiftPickerView<SkyDexSpec>(gifts: senders, showsRedeemLink: false,
                                               onContactSupport: { showSupport = true })
                    .sheet(isPresented: $showSupport) {
                        NavigationStack {
                            LeeoFeedbackView<SkyDexSpec>(initialType: .bug,
                                                         extraInfo: gifts.flatMap(\.supportLines),
                                                         initialCategory: .purchase)
                        }
                    }
            } label: {
                Label("선물하기", systemImage: "gift")
            }
        }
    }
}
