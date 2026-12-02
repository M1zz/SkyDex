import SwiftUI
import UIKit

/// The first launch, in three steps, and the first of them is the app itself.
///
/// Nothing here explains the board in words before it has been seen working.
/// A sample evening sky is put through the same code a real photograph goes
/// through — `SkyImage.prepare`, then `SkyColorExtractor` — and the colour that
/// comes out is the one shown, named the way the board names it, and then set
/// down in its half hour on a small copy of the board.
///
/// The sample is never saved. The board is meant to hold only skies the person
/// was under, and a first bead they did not take would be the one thing on it
/// that is not theirs.
///
/// No permission is asked here. The camera asks for itself the moment the last
/// step opens it, which is exactly when the reason is obvious.
struct OnboardingView: View {

    /// How the person left, so the shell can open the camera or the picker
    /// once this cover is out of the way.
    enum Exit {
        case camera
        case library
        case later
        case skipped
    }

    let finish: (Exit) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step = 0
    @State private var sky: (rgb: RGB, lab: Lab)?
    @State private var extracting = false
    /// Flipped once the second step is on screen, so the bead lands rather than
    /// already being there.
    @State private var landed = false

    private static let steps = 3

    /// When the sample was "taken": an evening sky, so it sits in the sunset band.
    private static let sampleMinute = 18 * 60 + 40
    private static var sampleSlot: SkySlot { SkyBoard.slot(forMinute: sampleMinute) }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                Group {
                    switch step {
                    case 0: tryIt
                    case 1: board
                    default: start
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .transition(reduceMotion ? .opacity : .asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))
                .id(step)
            }
            .scrollBounceBehavior(.basedOnSize)
            footer
        }
        .background(Color(.systemBackground))
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.88), value: step)
        .sensoryFeedback(.selection, trigger: step)
    }

    // MARK: - Frame

    private var header: some View {
        HStack {
            // Three dots, the one you are on filled.
            HStack(spacing: 6) {
                ForEach(0..<Self.steps, id: \.self) { index in
                    Circle()
                        .fill(index == step ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(step + 1) / \(Self.steps)"))

            Spacer()

            if step < Self.steps - 1 {
                Button("건너뛰기") { finish(.skipped) }
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 10) {
            switch step {
            case 0:
                if sky == nil {
                    primary("이 하늘의 색 꺼내기", systemImage: "eyedropper") { extract() }
                        .disabled(extracting)
                } else {
                    primary("다음") { step = 1 }
                }
            case 1:
                primary("다음") { step = 2 }
            default:
                primary("하늘 찍기", systemImage: "camera.fill") { finish(.camera) }
                Button {
                    finish(.library)
                } label: {
                    Label("사진에서 고르기", systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                Button("나중에") { finish(.later) }
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func primary(_ title: LocalizedStringKey, systemImage: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let systemImage { Label(title, systemImage: systemImage) } else { Text(title) }
            }
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private func heading(_ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.title2.weight(.semibold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 1. Try it on a sample

    private var tryIt: some View {
        VStack(spacing: 28) {
            heading(
                "하늘 한 장이 색 하나가 돼요",
                "사진 속 하늘에서 가장 넓고 밝은 색을 꺼내 모아요. 먼저 이 저녁 하늘로 해 보세요."
            )

            Image("OnboardingSky")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 280)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    // The colour grows out of the photograph it came from.
                    if let sky {
                        Circle()
                            .fill(Color(sky.rgb))
                            .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                            .frame(width: 76, height: 76)
                            .offset(x: 18, y: 18)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                .accessibilityLabel("견본 저녁 하늘 사진")

            if let sky {
                let like = SkySimiles.nearest(to: sky.lab)
                VStack(spacing: 6) {
                    Text(verbatim: like.isClose ? like.simile.name : String(localized: "굳이 말하자면 \(like.simile.name)"))
                        .font(.headline)
                    Text(verbatim: like.simile.note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }
        }
    }

    /// The same two calls a real photograph goes through, off the main thread
    /// as `RootView` does it.
    private func extract() {
        extracting = true
        Task {
            let colour = await Task.detached(priority: .userInitiated) { () -> (rgb: RGB, lab: Lab)? in
                guard let image = UIImage(named: "OnboardingSky") else { return nil }
                return SkyColorExtractor.skyColor(from: SkyImage.prepare(image)?.square ?? image)
            }.value
            guard let colour else { extracting = false; return }
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.62)) {
                sky = colour
                extracting = false
            }
            UIAccessibility.post(notification: .announcement, argument: SkySimiles.nearest(to: colour.lab).simile.name)
        }
    }

    // MARK: - 2. It lands on the board

    private var board: some View {
        let slot = Self.sampleSlot
        return VStack(spacing: 28) {
            heading(
                "색은 찍은 시각의 자리에 앉아요",
                "하루를 마흔여덟 자리로 나눈 판이에요. 하늘을 찍을 때마다 그 시각의 자리가 진짜 하늘색으로 채워져요."
            )

            MiniBoard(sky: landed ? sky?.rgb : nil, slot: slot.id, reduceMotion: reduceMotion)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("하루 판. \(slot.timeLabel) 자리에 견본 하늘이 앉았어요."))

            Text(verbatim: "\(slot.timeLabel) · \(slot.band)")
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .opacity(landed ? 1 : 0)
                .accessibilityHidden(true)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 450))
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.55)) {
                landed = true
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: landed)
    }

    // MARK: - 3. Your own

    private var start: some View {
        VStack(spacing: 28) {
            heading(
                "이제 내 하늘을 담아 볼까요",
                "견본은 판에 남기지 않았어요. 판은 내가 찍은 하늘로만 채워져요."
            )

            Image(systemName: "sun.horizon.fill")
                .font(.system(size: 64))
                .symbolRenderingMode(.multicolor)
                .padding(.top, 12)
                .accessibilityHidden(true)
        }
    }
}

/// The board, small: forty-eight faded rings, and one bead filled in.
private struct MiniBoard: View {
    let sky: RGB?
    let slot: Int
    let reduceMotion: Bool

    private let diameter: CGFloat = 24
    private let gap: CGFloat = 8

    /// Ghosts do not depend on where the phone is, only on the slot.
    private let day = SkyDay(date: .now, latitude: Place.fallback.latitude, longitude: Place.fallback.longitude)

    var body: some View {
        let columns = Array(repeating: GridItem(.fixed(diameter), spacing: gap), count: SkyBoard.columns)
        LazyVGrid(columns: columns, spacing: gap) {
            ForEach(SkyBoard.slots) { each in
                ZStack {
                    if each.id == slot, let sky {
                        Circle()
                            .fill(Color(sky))
                            .overlay { Circle().strokeBorder(.white, lineWidth: 2) }
                            .scaleEffect(reduceMotion ? 1 : 1.18)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                    } else {
                        Circle()
                            .strokeBorder(Color(day.ghost(of: each)), lineWidth: 4)
                    }
                }
                .frame(width: diameter, height: diameter)
            }
        }
        .fixedSize()
    }
}

#Preview {
    OnboardingView { _ in }
}
