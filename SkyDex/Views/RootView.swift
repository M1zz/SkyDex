import AVFoundation
import CoreLocation
import PhotosUI
import SwiftData
import SwiftUI
import LeeoKit

/// Which of the two screens is showing.
enum Screen {
    case board
    case archive

    var other: Screen { self == .board ? .archive : .board }
}

/// The shell.
///
/// There is no tab bar. One bar sits at the bottom of both screens with the same
/// two controls in the same two places — take a sky, and go to the other screen
/// — so the button you press to switch is still under your thumb when you
/// arrive. A tab bar was saying the same thing twice: it named the screen you
/// were already looking at, while the bar above it already offered the only
/// other place to be.
///
/// Capture lives here rather than on the board, because the button that starts
/// it is now on both screens. A capture made from the archive still lands on the
/// board, which is the only place a slot exists.
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.foldLayout) private var fold

    @State private var screen: Screen = .board

    /// 새 짜임(설정 ▸ 앞으로 만들 기능 ▸ 새 디자인). 기본은 꺼짐.
    /// 켜면 손으로 그린 아래 막대 대신 시스템 도구 막대를 쓴다: 판이 하나뿐인 화면이고
    /// 기록은 그 위로 시트로 올라오며(쓸어내리면 판으로 돌아온다), 찍기는 시스템 아래 도구 막대에 하나.
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false
    /// 새 짜임에서 기록 시트가 올라와 있는가.
    @State private var showingArchive = false
    @State private var place = Place()
    @State private var showCamera = false
    /// Siri 로 들어온 찍기 요청 (→ Support/SkyIntents.swift)
    @Bindable private var skyRouter = SkyRouter.shared
    @State private var showLibrary = false
    @State private var pickerItem: PhotosPickerItem?

    /// The slot a capture just landed in, held long enough for one pulse.
    @State private var landed: Int?

    /// The sky just taken, held while its card is open. A line about a sky is
    /// worth most while you are still standing under it, so the card comes to
    /// you rather than waiting to be found on the board.
    @State private var writingCard: SkyEntry?

    /// The sky the last capture was framed under, so the card it opens can put
    /// that colour straight back on the photograph.
    @State private var borrowedForCard: String?

    /// Whether the board has already done its one opening reveal. Held here
    /// rather than in `BoardView`, which is rebuilt every time you come back
    /// from the archive — a reveal that replays on every visit is a stutter.
    @State private var boardRevealed = false

    /// The sky currently laid under the board, if any. Held here rather than in
    /// `BoardView` because the bar draws over it and has to know whether it is
    /// standing on paper or on a photograph.
    @State private var reading: ReadingSky?

    @State private var plans = SkyStore.shared
    @State private var paywall: SkyFeature?
    @State private var showingGraduation = false

    /// 첫 실행 안내를 본 적이 있는가. 판도 이 값을 보고, 안내가 끝난 뒤에야 위치를 묻는다.
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showOnboarding = false
    /// 안내를 닫으며 고른 것. 덮개가 다 내려간 뒤에 카메라나 사진 고르기를 연다.
    @State private var onboardingExit: OnboardingView.Exit?

    /// 하늘이 하나라도 있는지만 본다. iCloud 에서 기록이 내려오면 안내를 닫는 데 쓴다.
    @Query(RootView.anySky) private var firstSky: [SkyEntry]
    private static var anySky: FetchDescriptor<SkyEntry> {
        var descriptor = FetchDescriptor<SkyEntry>()
        descriptor.fetchLimit = 1
        return descriptor
    }

    var body: some View {
        // 아이폰 듀오를 펴면 아래(가로면 왼쪽)에 판과 셔터, 위(오른쪽)에 기록이 선다.
        // 찍은 하늘이 판에 앉는 동안 그날까지의 하늘이 옆에 쌓여 있다.
        // 접혀 있으면 판만, 지금 화면 그대로.
        FoldSplitView {
            screens
        } result: {
            ArchiveView()
                .environment(\.foldLayout, .single)
        }
        // 펼치면 기록은 옆 판에 늘 서 있으므로, 기록을 보던 중이었으면 판으로 돌아온다.
        .onChange(of: fold.isUnfolded, initial: true) { _, unfolded in
            if unfolded { screen = .board; showingArchive = false }
        }
        .onChange(of: skyRouter.cameraRequest, initial: true) { _, request in
            if request > 0 { showCamera = true }
        }
        // Siri · Spotlight 에서 고른 하늘 → 그 하늘 카드
        .onChange(of: skyRouter.entryRequest, initial: true) { _, id in
            guard let id else { return }
            skyRouter.entryRequest = nil
            let match = FetchDescriptor<SkyEntry>(predicate: #Predicate { $0.uuid == id })
            guard let entry = try? context.fetch(match).first else { return }
            showCamera = false
            borrowedForCard = nil
            writingCard = entry
        }
        .fullScreenCover(isPresented: $showCamera) {
            SquareCameraView(
                onCapture: { data, date, borrowed in save(data, at: date, borrowed: borrowed) },
                onPickFromLibrary: {
                    // Presenting a picker while the full-screen cover is still
                    // animating away silently does nothing.
                    Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        showLibrary = true
                    }
                }
            )
            .foldConfined()
        }
        .fullScreenCover(item: $writingCard) { entry in
            PhotoDetailView(entry: entry, borrowed: borrowedForCard)
                .foldConfined()
        }
        .photosPicker(isPresented: $showLibrary, selection: $pickerItem, matching: .images)
        // 잠긴 위젯을 누르고 들어온 사람 — 그 자리에서 Pro 를 앞에 세운 페이월 (→ SkySnapshot.paywallURL).
        .onOpenURL { url in
            if url == SkySnapshot.paywallURL { paywall = .widgets }
            // 다른 앱에서 "지금 하늘 한 장" 으로 넘어온 길(skydex://handoff/capture). 찍는 화면만 연다 —
            // 값은 받지 않고, 남기는 일은 셔터가 한다. 카드를 쓰는 중이거나 다른 시트가 떠 있으면 끼어들지 않는다.
            if url.scheme?.lowercased() == "skydex", url.host == "handoff", url.path == "/capture",
               writingCard == nil, paywall == nil, !showingGraduation, !showLibrary, !showOnboarding {
                showCamera = true
            }
        }
        .paywall(for: $paywall)
        // 구독 중인 사람에게 6개월째와 갱신 7일 전에 한 번씩, 평생으로 옮겨 가는 길.
        .sheet(isPresented: $showingGraduation) {
            LeeoGraduationOfferView(graduate: plans.product(SkyProducts.graduateID)) {
                await plans.refresh()
            }
            .onAppear { plans.markGraduationOffered() }
        }
        .onChange(of: plans.graduationIsDue) { _, due in
            // 찍는 중이거나 카드를 쓰는 중에는 끼어들지 않는다. 다음에 앱을 열 때 다시 묻는다.
            if due, !showCamera, writingCard == nil, paywall == nil, !showOnboarding { showingGraduation = true }
        }
        .fullScreenCover(isPresented: $showOnboarding, onDismiss: afterOnboarding) {
            OnboardingView { exit in
                LeeoAnalyticsCenter.track(.custom(
                    name: exit == .skipped ? "onboarding_skipped" : "onboarding_completed",
                    parameters: [:]
                ))
                onboardingExit = exit
                hasSeenOnboarding = true
                showOnboarding = false
            }
            .foldConfined()
        }
        .task { decideOnboarding() }
        // 다른 기기의 하늘이 iCloud 로 내려오면 이미 쓰던 사람이다 — 안내는 조용히 닫는다.
        .onChange(of: firstSky.isEmpty) { _, empty in
            guard !empty, !hasSeenOnboarding, !Self.forceOnboarding else { return }
            hasSeenOnboarding = true
            showOnboarding = false
        }
        #if DEBUG
        .task {
            if ["palette", "log", "repeats", "settings"].contains(ScreenshotDemo.screen) {
                screen = .archive
                // 새 짜임의 기록은 판 위로 올라오는 시트다. 판이 먼저 선 뒤에 올린다.
                if newDesign {
                    try? await Task.sleep(for: .milliseconds(1200))
                    showingArchive = true
                }
            }
        }
        #endif
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await loadFromLibrary(item) }
        }
    }

    /// 판과 기록. 펼친 화면에서는 고르는 쪽 판에 선다.
    @ViewBuilder
    private var screens: some View {
        if newDesign { plainScreens } else { legacyScreens }
    }

    /// 새 짜임: 시스템 도구 막대와 시트만 쓴다.
    ///
    /// 판은 그대로다. 그 둘레에서 단추 둘이 자리를 옮겼다 — 기록을 여는 단추는 위 막대에,
    /// 찍기는 아래 막대에 하나. 기록에는 찍기도 화면 바꾸기도 없다(쓸어내리거나 닫기).
    /// 기록을 내비게이션으로 밀어 넣지 않는 까닭: 팔레트 · 되풀이를 연 채로 밀면 iOS 26 의
    /// 내비게이션이 화면을 끝없이 다시 만들었다(시뮬레이터에서 멈춤). 시트는 제 내비게이션을 가진다.
    /// 키 컬러는 찍기 하나에만 쓴다.
    private var plainScreens: some View {
        NavigationStack {
            BoardView(
                landed: landed,
                place: place,
                revealed: $boardRevealed,
                reading: $reading,
                plain: true
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 펼친 화면에서는 기록이 옆 판에 늘 있어 갈 곳이 없다.
                if !fold.isUnfolded {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("기록", systemImage: "list.bullet") { showingArchive = true }
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button("하늘 찍기", systemImage: "camera.fill") { showCamera = true }
                        .buttonStyle(.borderedProminent)
                        .tint(Color("AccentColor"))
                        .foregroundStyle(Color("SkyOnNoon"))
                }
            }
        }
        .sheet(isPresented: $showingArchive) {
            ArchiveView(closable: true)
                .foldConfined()
        }
        .onChange(of: showingArchive) { _, _ in reading = nil }
        .sensoryFeedback(trigger: showCamera) { _, opening in
            opening ? .impact(weight: .medium) : nil
        }
    }

    /// 지금 화면: 판과 기록이 서로 자리를 바꾸고, 아래 막대가 둘 다에 선다.
    private var legacyScreens: some View {
        ZStack {
            // The archive lives to the right of the board, so it arrives from
            // the right and leaves the same way. Without that the two screens
            // just replace each other and there is nothing to tell you whether
            // you went somewhere or came back.
            switch screen {
            case .board:
                BoardView(
                    landed: landed,
                    place: place,
                    revealed: $boardRevealed,
                    reading: $reading
                )
                    .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
            case .archive:
                ArchiveView()
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.88), value: screen)
        // A photograph laid under the board belongs to the board. Leaving it up
        // behind the archive, or waiting under it for the trip back, would make
        // it a mode rather than something you are looking at.
        .onChange(of: screen) { _, _ in reading = nil }
        // The bar sits outside the transition and does not move. It is the one
        // thing on screen that is in the same place before and after.
        .safeAreaInset(edge: .bottom) { bar }
    }

    /// The strip along the bottom: the shutter and the switch, on the same paper
    /// as the screen behind them.
    ///
    /// No material and no bar of its own. `.bar` was a holdover from having a tab
    /// bar underneath, and all it did once that left was draw a seam across a
    /// board that is meant to be one field of colour.
    private var bar: some View {
        shutter
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .background {
            // The page's own colour, faded upward. On the board this is
            // invisible — it is the same paper — and on the archive it stops
            // rows from sliding out from under the buttons as the list scrolls.
            // A material would do the same job, at the cost of drawing a seam
            // across a board that is meant to be one field of colour.
            LinearGradient(
                // With a sky laid under the board the page is a photograph, and
                // fading it into white at the bottom would draw the seam this
                // gradient exists to avoid. It fades into the dark instead.
                colors: reading == nil
                    ? [Color(.systemBackground).opacity(0), Color(.systemBackground)]
                    : [.black.opacity(0), .black.opacity(0.3)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }

    /// The shutter is round and carries no label. "하늘 찍기" was explaining a
    /// camera glyph on the one screen where taking a photo is the only thing to
    /// do, and a circle is the shape this whole app is made of.
    private var shutter: some View {
        Button {
            showCamera = true
        } label: {
            Image(systemName: "camera.fill")
                .font(.system(size: 25, weight: .medium))
                .frame(width: 64, height: 64)
        }
        .buttonStyle(BarButton(prominent: true, subdued: reading != nil))
        .accessibilityLabel("하늘 찍기")
        .frame(maxWidth: .infinity)
        // An overlay rather than a third item in a row, so the shutter stays on
        // the centre line and does not shift when the switch changes icon.
        .overlay(alignment: .trailing) {
            // 펼친 화면에서는 기록이 옆 판에 늘 있어 오갈 곳이 없다.
            if !fold.isUnfolded {
                Button {
                    screen = screen.other
                } label: {
                    Image(systemName: screen == .board ? "list.bullet" : "circle.grid.3x3.fill")
                        .font(.system(size: 17, weight: .medium))
                        .frame(width: 46, height: 46)
                }
                .buttonStyle(BarButton(prominent: false, subdued: reading != nil))
                .accessibilityLabel(screen == .board ? "기록" : "하늘")
                // The glyph changes at the moment the screens cross over, so it
                // turns over rather than blinking.
                .contentTransition(.symbolEffect(.replace))
            }
        }
        // The shutter knocks, the switch ticks. Both are answers to a press
        // rather than decoration: the camera takes a moment to appear and the
        // screens cross over, and neither is instant enough to feel like a
        // button on its own.
        .sensoryFeedback(trigger: showCamera) { _, opening in
            opening ? .impact(weight: .medium) : nil
        }
        .sensoryFeedback(.selection, trigger: screen)
    }

    // MARK: - First launch

    /// 새로 설치한 사람에게만 안내를 띄운다. 하늘이 이미 있거나 카메라 · 위치를 이미 물은 적이 있으면
    /// 쓰던 사람이니 본 것으로 적는다. 스크린샷 · 시험 실행에서는 띄우지도 적지도 않는다.
    private func decideOnboarding() {
        #if DEBUG
        // 실기기에서 보여 줄 때: 기록이 있어도 안내를 띄운다(디버그 빌드만).
        if Self.forceOnboarding { showOnboarding = true; return }
        #endif
        guard !hasSeenOnboarding else { return }
        #if DEBUG
        if ScreenshotDemo.isOn { return }
        #endif
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        let asked = AVCaptureDevice.authorizationStatus(for: .video) != .notDetermined
            || CLLocationManager().authorizationStatus != .notDetermined
        if !firstSky.isEmpty || asked {
            hasSeenOnboarding = true
            return
        }
        // Siri · 다른 앱에서 찍으러 바로 들어온 길이면 막지 않는다. 다음에 열 때 다시 본다.
        guard !showCamera, writingCard == nil else { return }
        showOnboarding = true
    }

    /// `-ForceOnboarding` 으로 켜면 쓰던 사람이어도 안내를 띄운다. 출시 빌드에서는 늘 거짓.
    private static var forceOnboarding: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-ForceOnboarding")
        #else
        false
        #endif
    }

    private func afterOnboarding() {
        switch onboardingExit {
        case .camera: showCamera = true
        case .library: showLibrary = true
        default: break
        }
        onboardingExit = nil
    }

    // MARK: - Saving

    private func loadFromLibrary(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        save(data, at: .now, borrowed: nil)
    }

    private func save(_ data: Data, at date: Date, borrowed: String?) {
        // Decoding a 12 MP frame, squaring it, two JPEG encodes and reading the
        // colour out of it took a few hundred milliseconds — on the main thread,
        // right as the camera was animating away. It is pure work on bytes, so it
        // goes off the main thread and only the insert comes back.
        Task {
            let developed = await Task.detached(priority: .userInitiated) {
                Self.develop(data)
            }.value
            keep(developed, at: date, borrowed: borrowed)
        }
    }

    private struct Developed: Sendable {
        let rgb: RGB
        let lab: Lab
        let photo: Data?
        let thumbnail: Data?
    }

    private nonisolated static func develop(_ data: Data) -> Developed {
        let prepared = SkyImage.prepare(data: data)
        let grey = RGB(r: 0.5, g: 0.5, b: 0.5)
        let colour: (rgb: RGB, lab: Lab) = prepared
            .map { SkyColorExtractor.skyColor(from: $0.square) } ?? (grey, Lab(grey))
        return Developed(rgb: colour.rgb, lab: colour.lab, photo: prepared?.photo, thumbnail: prepared?.thumbnail)
    }

    private func keep(_ developed: Developed, at date: Date, borrowed: String?) {
        let colour = (rgb: developed.rgb, lab: developed.lab)
        let prepared = (photo: developed.photo, thumbnail: developed.thumbnail)

        borrowedForCard = borrowed

        let entry = SkyEntry(
            capturedAt: date,
            rgb: colour.rgb,
            lab: colour.lab,
            photoData: prepared.photo,
            thumbnailData: prepared.thumbnail
        )
        context.insert(entry)
        LeeoAnalyticsCenter.track(.custom(name: "sky_saved", parameters: [:]))

        // A capture taken from the archive has no bead to pulse, so go and show
        // the board it just landed on.
        screen = .board
        showingArchive = false
        // And it lands on the board itself, not under whatever was being read.
        reading = nil

        // The bead that lights up is the one this sky was taken in. It used to
        // be a colour question — whichever of today's colours this sky was
        // nearest, and nothing at all if none of them were near enough — which
        // meant a photo of a sky the forecast had got wrong went into the
        // collection with nowhere to pulse. A sky taken now is what now looks
        // like, so it fills its own half hour and there is always somewhere.
        //
        // Only for a sky taken today, which is every sky the app can take right
        // now. A photo brought in from an older day is still a colour question,
        // and pulsing a bead it did not fill would be a lie the moment library
        // imports start carrying their own date.
        let landing = Calendar.current.isDateInToday(date)
            ? SkyBoard.slot(forMinute: SkyEntry.minuteOfDay(of: date)).id
            : nil

        landed = landing
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            if landed == landing {
                withAnimation(.easeOut(duration: 0.3)) { landed = nil }
            }
        }

        Task {
            // The camera is still animating away, and presenting into that does
            // nothing at all.
            try? await Task.sleep(for: .milliseconds(450))
            writingCard = entry
        }
    }
}

/// Round, and it gives when pressed.
///
/// `.borderedProminent` draws the right thing but says nothing back to a thumb,
/// and the shutter is the one action this app exists for. Both controls in the
/// bar use this so they answer the same way.
///
/// Over a photograph they both step back. A blue disc on a sky you took is the
/// loudest thing on the screen and it is not what you opened; while a sky is up
/// the controls become glass — white at low strength, no accent colour — so they
/// are still where your thumb expects them and no longer the first thing the eye
/// lands on. They come back the moment the photograph goes away.
private struct BarButton: ButtonStyle {
    let prominent: Bool
    let subdued: Bool

    private var foreground: AnyShapeStyle {
        if subdued { return AnyShapeStyle(.white.opacity(prominent ? 0.8 : 0.6)) }
        return prominent ? AnyShapeStyle(Color("SkyOnNoon")) : AnyShapeStyle(Color("AccentColor"))
    }

    private var background: AnyShapeStyle {
        if subdued { return AnyShapeStyle(.white.opacity(prominent ? 0.2 : 0.13)) }
        return prominent ? AnyShapeStyle(Color("AccentColor")) : AnyShapeStyle(.fill.tertiary)
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(foreground)
            .background { Circle().fill(background) }
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.26, dampingFraction: 0.62), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.3), value: subdued)
    }
}

#Preview {
    RootView()
        .modelContainer(for: SkyEntry.self, inMemory: true)
}
