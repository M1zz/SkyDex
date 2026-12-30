import LeeoKit
import SwiftData
import SwiftUI

/// Everything collected, three ways.
///
/// The board only ever shows today: forty-eight colours today's sky is expected
/// to run through, filled by whatever in the collection is near enough. Which
/// means a sky can be missing from the board through no fault of its own — a
/// January dusk simply is not one of today's colours in July.
///
/// So nothing is only on the board. **기록** is the calendar: every capture in the
/// order it happened. **팔레트** is the collection itself, every colour ever
/// collected laid out as one long day, whether today's sky wants it or not.
/// **되풀이** is the only argument the collection can make: the same half hour
/// stood in on many days, side by side, never once the same colour twice.
struct ArchiveView: View {
    @Query(sort: \SkyEntry.capturedAt, order: .reverse) private var entries: [SkyEntry]
    @Environment(\.modelContext) private var context

    /// 새 짜임에서는 판 위로 올라오는 시트다. 그때만 닫기 단추를 단다(쓸어내려도 닫힌다).
    var closable = false
    @Environment(\.dismiss) private var dismiss

    /// 새 짜임(설정 ▸ 앞으로 만들 기능 ▸ 새 디자인): 줄 · 묶음 머리의 숫자와 늘 떠 있는 상태 글을 뺀다.
    @AppStorage(LeeoPreview.key("design.new")) private var plain = false

    @State private var selected: SkyEntry?
    #if DEBUG
    @State private var showingSettings = ScreenshotDemo.screen == "settings"
    @State private var showing: Showing = ScreenshotDemo.screen == "palette" ? .palette
        : ScreenshotDemo.screen == "repeats" ? .repeats : .list
    #else
    @State private var showingSettings = false
    @State private var showing: Showing = .list
    #endif
    /// 기록을 목록 대신 달력으로 본다(Pro). 구독이 끝나면 목록으로 돌아간다.
    @AppStorage("archive.asCalendar") private var wantsCalendar = false
    private var asCalendar: Bool { wantsCalendar && plans.allows(.calendar) }
    @State private var groups: [PaletteGroup] = []
    @State private var plans = SkyStore.shared
    /// 잠긴 자리를 눌러 연 페이월.
    @State private var paywall: SkyFeature?
    /// 무료로 처음 한 번 보여 준 되풀이. 이 화면에 있는 동안은 그대로 둔다.
    @State private var repeatTaste = false

    private enum Showing: String, CaseIterable, Identifiable {
        case list = "기록"
        case palette = "팔레트"
        case repeats = "되풀이"

        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack { archive }
    }

    private var archive: some View {
            Group {
                if entries.isEmpty {
                    if plain {
                        // 비어 있다는 사실만. 무엇을 하라고 덧붙이지 않는다.
                        ContentUnavailableView("아직 모은 하늘이 없어요", systemImage: "list.bullet")
                    } else {
                        ContentUnavailableView(
                            "아직 모은 하늘이 없어요",
                            systemImage: "list.bullet",
                            description: Text("밖을 한 번 올려다보는 것으로 시작합니다.")
                        )
                    }
                } else if showing == .palette {
                    if plans.allows(.palette) {
                        palette
                    } else {
                        palettePreview
                    }
                } else if showing == .repeats {
                    // The same collection asked a different question: not what
                    // colours are in it, but whether any of them ever came back.
                    if plans.allows(.repeats) || repeatTaste || !SkyFreeTaste.hasSeenRepeat {
                        RepeatView(entries: entries, onUnlock: plans.allows(.repeats) ? nil : { paywall = .repeats }) { selected = $0 }
                            .sensoryFeedback(.selection, trigger: selected?.uuid)
                            .onAppear { tasteRepeatIfFree() }
                    } else {
                        repeatsLocked
                    }
                } else if asCalendar {
                    SkyCalendarView(entries: entries, onOpen: { selected = $0 }, row: row)
                } else {
                    // Same paper as the board. A list on its own grey while the
                    // board sits on white made the two screens look like two
                    // apps, and the bar between them had to pick a side.
                    List {
                        // 모은 하늘을 돌아보는 자리. 숫자가 쌓였을 때만, 드물게 응원을 부탁한다.
                        // 응원 부탁은 이미 Pro 인 사람에게만. 아직 값을 내지 않은 사람에게 팁부터 청하지 않는다.
                        if plans.tier == .pro {
                            LeeoTipAskSlot<SkyDexSpec>(tipJar: plans.tipJar,
                                                       reached: SkyDexTipMoments.reached(collectedCount: entries.count))
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                        }
                        ForEach(grouped, id: \.key) { section in
                            Section(Season.label(forKey: section.key)) {
                                ForEach(section.value) { entry in
                                    Button {
                                        selected = entry
                                    } label: {
                                        row(entry)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .onDelete { offsets in
                                    delete(offsets, in: section.value)
                                }
                            }
                        }
                        // Where the photos are, at the foot of the list of
                        // photos. This is the screen where "did I lose any of
                        // it" gets asked, so this is where it is answered — and
                        // it answers with a fact, not a promise: what iCloud
                        // last agreed to, and when.
                        // 새 짜임에서는 뺀다. 같은 줄이 설정 ▸ 보관 아래에 있다.
                        // 다만 백업이 넘쳐 올라가지 못한 것은 여기서도 알린다.
                        if !plain || (CloudSync.shared.state == .local && CloudSync.backupIsTooLarge) {
                            Section {
                                EmptyView()
                            } footer: {
                                Text(CloudSync.shared.line)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            // 옆으로 돌리기: 기록 · 팔레트 · 되풀이는 나란히 놓인 세 자리다.
            .leeoPan(Showing.allCases.firstIndex(of: showing) ?? 0)
            .background(Color(.systemBackground))
            // The switch is the title. Centred in the bar, `.principal` rather
            // than trailing — a segmented control shoved to one end reads as a
            // setting, and this is the name of what you are looking at. The large
            // title is gone with it: it was saying the same word twice.
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !entries.isEmpty {
                    ToolbarItem(placement: .principal) {
                        Picker("", selection: $showing) {
                            ForEach(Showing.allCases) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        // Left to itself a segmented control in a toolbar takes
                        // the whole width it is given. 250 was enough for 기록 · 팔레트 ·
                        // 되풀이 but cut "Wiederholungen" and "Repetições" short, so it
                        // may grow to 320 and still gives way on a narrow phone.
                        .frame(minWidth: 250, maxWidth: 320)
                    }
                }
                // Always, including on an empty archive: the way to say
                // something to whoever wrote this cannot depend on having
                // collected something first.
                if closable {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("닫기", systemImage: "xmark") { dismiss() }
                    }
                }
                if !entries.isEmpty, showing == .list {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(asCalendar ? "목록으로 보기" : "달력으로 보기",
                               systemImage: asCalendar ? "list.bullet" : "calendar") {
                            if plans.allows(.calendar) { wantsCalendar.toggle() } else { paywall = .calendar }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("설정")
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
            }
            .paywall(for: $paywall)
            // 떠날 때 맛보기를 접는다. 다음에 돌아오면 그때부터 Plus.
            .onChange(of: showing) { _, now in if now != .repeats { repeatTaste = false } }
            // The way back to the board is in the bar at the bottom, in the
            // same place on both screens. It used to be up here, which meant the
            // control you pressed to arrive and the one to leave were at
            // opposite ends of the screen.
            .fullScreenCover(item: $selected) { entry in
                PhotoDetailView(entry: entry)
                    .foldConfined()
            }
    }

    private var grouped: [(key: String, value: [SkyEntry])] {
        Dictionary(grouping: entries, by: \.seasonKey)
            .sorted { $0.key > $1.key }
            .map { (key: $0.key, value: $0.value) }
    }

    /// The collection as a swatch page.
    ///
    /// A grid of floating circles was a list of colours; a palette is a thing you
    /// hold up against something. So the colours are packed — three points apart,
    /// barely rounded, no borders — and grouped, with the count of each in small
    /// type. Structure and restraint do the work; nothing here is decorated.
    ///
    /// Grouped by **what kind of colour it is**: 짙은 파랑, 푸른 회색, 모래빛,
    /// 주황. It used to be grouped by where the colour sat on the day and
    /// labelled with the hours — 여명, 늦은 오후 — which read as when the photo
    /// was taken and was not that at all. A grey taken at breakfast landed under
    /// 노을 because dusk is where grey lives on the curve, and the label was
    /// believed over the photograph.
    ///
    /// The palette is the one screen here that is not about time. The board is
    /// the day, 기록 is the order things happened, and this is the paint chips.
    private var palette: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(group.family.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if !plain {
                                Text("\(group.entries.count)")
                                    .leeoRolling(group.entries.count)
                                    .font(.caption2)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 3)

                        // One chip size for the whole page, not one per group.
                        // Sharing the row out between however many colours a
                        // family happens to hold made a family of one into a
                        // slab the width of the screen and a family of nine into
                        // stamps — the size of a swatch was reading as how
                        // *important* it was. A chip card is a chip card: the
                        // chips are all the same, and a short family simply ends
                        // early.
                        LazyVGrid(
                            // Six across, the same as the board. A chip is the
                            // same size on every family and on every screen, so
                            // the page is a card of chips rather than a set of
                            // bars whose size means something it should not.
                            columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 6),
                            spacing: 3
                        ) {
                            ForEach(group.entries) { entry in
                                Button {
                                    selected = entry
                                } label: {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(Color(entry.rgb))
                                        .frame(height: 52)
                                }
                                .buttonStyle(.plain)
                                // 색 조각을 색 없이도: 말로 한 색 이름과 찍은 때
                                .accessibilityLabel(SkySimiles.nearest(to: entry.lab).simile.name)
                                .accessibilityValue(Text(entry.capturedAt, format: .dateTime.month().day().hour().minute()))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            // Clear of the shutter, which floats over every screen.
            .padding(.bottom, 96)
        }
        .task { regroup() }
        .onChange(of: entries.count) { _, _ in regroup() }
        .sensoryFeedback(.selection, trigger: selected?.uuid)
    }

    /// The palette for someone without Plus: their own colours, grouped and
    /// counted, but out of focus. What is being sold is already theirs — the
    /// families and the counts are legible, the chips are not.
    ///
    /// Under ten skies it only says where the palette opens. Past that there is
    /// enough of a collection for the question "what colour have my skies been"
    /// to be a real one, and the Plus card comes to the front.
    private var palettePreview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if entries.count >= SkyFreeTaste.paletteCardAfter {
                    lockedCard(.palette,
                               title: String(localized: "내 하늘이 모인 색, 갈래별로"),
                               body: String(localized: "지금까지 모은 \(entries.count)장의 하늘이 파랑 · 회색 · 노을빛으로 나뉘어 있어요. Plus에서 또렷하게 펼쳐 봐요.", locale: SkyLocale.current))
                }
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(group.family.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(group.entries.count)")
                                .leeoRolling(group.entries.count)
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 3)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 6), spacing: 3) {
                            ForEach(group.entries.prefix(12)) { entry in
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color(entry.rgb))
                                    .frame(height: 52)
                            }
                        }
                        .blur(radius: 9)
                        .clipped()
                        .accessibilityHidden(true)
                    }
                }
                if entries.count < SkyFreeTaste.paletteCardAfter {
                    Button {
                        paywall = .palette
                    } label: {
                        HStack {
                            Text("팔레트는 Plus에서 또렷하게 열려요")
                            Spacer()
                            PlanLockBadge(feature: .palette)
                        }
                        .font(.body)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 96)
        }
        .task { regroup() }
        .onChange(of: entries.count) { _, _ in regroup() }
    }

    /// Repeats after the one free look. The rows are still counted, so it is
    /// plain that the comparison is there and waiting.
    private var repeatsLocked: some View {
        let runs = RepeatView.runs(of: entries)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                lockedCard(.repeats,
                           title: String(localized: "같은 시각, 다른 날의 하늘"),
                           body: runs.isEmpty
                               ? String(localized: "같은 시각의 하늘이 다른 날에 또 모이면, Plus에서 나란히 견줘 봐요.")
                               : String(localized: "같은 시각의 하늘이 \(runs.count)곳에서 다른 날과 나란히 서 있어요. Plus에서 계속 견줘 봐요.", locale: SkyLocale.current))
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 96)
        }
    }

    private func lockedCard(_ feature: SkyFeature, title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                PlanLockBadge(feature: feature)
            }
            Text(body)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                paywall = feature
            } label: {
                Text("\(feature.tier.title) 보기", comment: "Button on a locked screen: see this tier")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color("SkyOnNoon"))
                    .frame(maxWidth: .infinity, minHeight: 30)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(16)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// The one free look at repeats: shown whole the first time two days meet
    /// at the same hour, and spent when it is shown.
    private func tasteRepeatIfFree() {
        guard !plans.allows(.repeats), !SkyFreeTaste.hasSeenRepeat,
              !RepeatView.runs(of: entries).isEmpty else { return }
        SkyFreeTaste.markRepeatSeen()
        repeatTaste = true
    }

    private struct PaletteGroup: Identifiable {
        let family: SkyFamily
        let entries: [SkyEntry]
        var id: String { family.rawValue }
    }

    /// Sorting every colour into its family is done once per change rather than
    /// once per draw.
    ///
    /// Inside a family the run goes dark to light, which is how a paint chip
    /// card is printed and the only ordering that does not need a caption to
    /// explain it.
    private func regroup() {
        let byFamily = Dictionary(grouping: entries) { SkyFamily.of($0.lab) }
        groups = SkyFamily.allCases.compactMap { family in
            guard let items = byFamily[family], !items.isEmpty else { return nil }
            return PaletteGroup(
                family: family,
                entries: items.sorted { $0.lab.l < $1.lab.l }
            )
        }
    }

    private func row(_ entry: SkyEntry) -> some View {
        HStack(spacing: 12) {
            Group {
                if let image = entry.thumbnail {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color(entry.rgb)
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.capturedAt, format: .dateTime.month().day().hour().minute())
                    .font(.subheadline)
                Text(entry.note.isEmpty ? entry.band : entry.note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            // 색 번호는 카드에 있다. 새 짜임의 줄은 사진 · 찍은 때 · 한 줄.
            if !plain {
                Text(entry.hex)
                    .font(.caption2)
                    .monospaced()
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func delete(_ offsets: IndexSet, in list: [SkyEntry]) {
        SkyEntry.remove(offsets.map { list[$0] }, in: context)
    }
}
