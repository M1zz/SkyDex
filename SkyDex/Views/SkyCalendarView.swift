import SwiftUI

/// 기록을 달력으로. 몇 달이 쌓이면 목록에서는 '그날'로 돌아가기 어렵다 — 날짜로 찾아가는 길이다.
///
/// 하늘을 모은 날에만 그날의 색이 아침부터 밤 차례로 쌓인다. 모으지 않은 날은 그냥 날짜다.
/// 빈 날을 세지도, 표시하지도 않는다(연속 기록을 두지 않는 까닭과 같다). 하늘이 없는 달은 건너뛴다.
struct SkyCalendarView<Row: View>: View {
    let entries: [SkyEntry]
    let onOpen: (SkyEntry) -> Void
    /// 하루에 여러 장일 때 달 아래에 펼치는 줄. 목록의 줄과 같은 것을 쓴다.
    @ViewBuilder let row: (SkyEntry) -> Row

    @Environment(\.locale) private var locale
    @State private var openDay: Date?

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.locale = locale
        return calendar
    }

    var body: some View {
        let calendar = calendar
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                ForEach(SkyMonth.months(of: entries, calendar: calendar)) { month in
                    page(month, calendar: calendar)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            // 어느 화면에나 떠 있는 셔터를 비킨다.
            .padding(.bottom, 96)
        }
    }

    private func page(_ month: SkyMonth, calendar: Calendar) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(month.start, format: .dateTime.year().month(.wide))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 8) {
                ForEach(0..<7, id: \.self) { column in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + column) % 7])
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityHidden(true)
                }
                ForEach(0..<month.leadingBlanks, id: \.self) { _ in Color.clear.accessibilityHidden(true) }
                ForEach(month.days, id: \.self) { day in
                    cell(day, skies: month.skies[day] ?? [])
                }
            }
            if let openDay, let skies = month.skies[openDay] {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(skies) { sky in
                        Button { onOpen(sky) } label: { row(sky).contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    @ViewBuilder
    private func cell(_ day: Date, skies: [SkyEntry]) -> some View {
        // 숫자만 — 날짜 모양으로 쓰면 한국어 · 일본어에서 "24일" 이 되어 칸이 빽빽하다
        let number = Text(calendar.component(.day, from: day), format: .number)
            .font(.body)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        if skies.isEmpty {
            VStack(spacing: 3) {
                number.foregroundStyle(.secondary)
                Color.clear.frame(height: 32)
            }
        } else {
            Button {
                if skies.count == 1 {
                    onOpen(skies[0])
                } else {
                    withAnimation(.snappy) { openDay = openDay == day ? nil : day }
                }
            } label: {
                VStack(spacing: 3) {
                    number
                    VStack(spacing: 0) {
                        ForEach(skies) { Color($0.rgb) }
                    }
                    .frame(height: 32)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay {
                        if openDay == day {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.primary, lineWidth: 2)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(day, format: .dateTime.month(.wide).day()))
            // 색을 색 없이도: 그날 하늘색들의 이름
            .accessibilityValue(Text(verbatim: skies.map { SkySimiles.nearest(to: $0.lab).simile.name }.joined(separator: ", ")))
            .accessibilityAddTraits(openDay == day ? .isSelected : [])
        }
    }
}

/// 하늘이 있는 한 달. 화면과 떨어진 순수 계산이라 시험이 같은 함수를 부른다.
struct SkyMonth: Identifiable {
    let start: Date
    /// 1일 앞에 비워 둘 칸 수 (한 주의 첫 요일은 달력을 따른다).
    let leadingBlanks: Int
    let days: [Date]
    /// 날마다 모은 하늘, 아침부터 밤 차례로.
    let skies: [Date: [SkyEntry]]

    var id: Date { start }

    /// 가까운 달부터. 하늘이 없는 달은 없다.
    static func months(of entries: [SkyEntry], calendar: Calendar) -> [SkyMonth] {
        let byMonth = Dictionary(grouping: entries) { entry in
            calendar.dateInterval(of: .month, for: entry.capturedAt)?.start ?? calendar.startOfDay(for: entry.capturedAt)
        }
        return byMonth.keys.sorted(by: >).map { start in
            let count = calendar.range(of: .day, in: .month, for: start)?.count ?? 0
            return SkyMonth(
                start: start,
                leadingBlanks: (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7,
                days: (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
                    .map { calendar.startOfDay(for: $0) },
                skies: Dictionary(grouping: byMonth[start] ?? []) { calendar.startOfDay(for: $0.capturedAt) }
                    .mapValues { $0.sorted { $0.capturedAt < $1.capturedAt } }
            )
        }
    }
}
