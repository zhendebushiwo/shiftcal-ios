import SwiftUI

struct DayRef: Identifiable {
    let id = UUID()
    let date: Date
}

struct CalendarView: View {
    @EnvironmentObject var store: Store
    @State private var monthAnchor: Date = Engine.cal.date(from: Engine.cal.dateComponents([.year, .month], from: Date())) ?? Date()
    @State private var detail: DayRef?

    private var schedule: Schedule { store.schedule }
    private var crew: Crew? { schedule.myCrew }

    private let weekNames = ["一", "二", "三", "四", "五", "六", "日"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    grid
                    legend
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
            .background(ScreenBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("月历").font(.system(size: 17, weight: .semibold, design: .rounded))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { monthAnchor = Date() } label: {
                        Text("回到今天").font(.system(size: 13, weight: .medium))
                    }
                }
            }
            .sheet(item: $detail) { ref in
                DayDetailView(date: ref.date)
                    .environmentObject(store)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private var header: some View {
        HStack {
            Button { shiftMonth(-1) } label: {
                Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold))
            }
            Spacer()
            Text(Fmt.monthTitle.string(from: monthAnchor))
                .font(.system(size: 17, weight: .semibold, design: .rounded))
            Spacer()
            Button { shiftMonth(1) } label: {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
            }
        }
        .padding(.horizontal, 8)
    }

    private func shiftMonth(_ delta: Int) {
        if let d = Engine.cal.date(byAdding: .month, value: delta, to: monthAnchor) {
            monthAnchor = Engine.cal.date(from: Engine.cal.dateComponents([.year, .month], from: d)) ?? d
        }
    }

    private var grid: some View {
        let firstWeekday = Engine.cal.component(.weekday, from: monthAnchor)
        let leading = (firstWeekday + 5) % 7
        let days = Engine.cal.range(of: .day, in: .month, for: monthAnchor)?.count ?? 30
        let cells: [Int?] = Array(repeating: nil, count: leading) + (1...days).map { Optional($0) }

        return VStack(spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 6) {
                ForEach(weekNames, id: \.self) { w in
                    Text(w)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                    if let day = day, let date = dayDate(day) {
                        cell(day: day, date: date)
                    } else {
                        Color.clear.frame(height: 52)
                    }
                }
            }
        }
        .padding(12)
        .glassCard(radius: 22, padding: 8)
    }

    private func dayDate(_ day: Int) -> Date? {
        var comps = Engine.cal.dateComponents([.year, .month], from: monthAnchor)
        comps.day = day
        return Engine.cal.date(from: comps)
    }

    private func cell(day: Int, date: Date) -> some View {
        let type = crew.flatMap { Engine.shift(date: date, crew: $0, in: schedule) }
        let isToday = Engine.cal.isDateInToday(date)
        let color = type.map { Color(hex: $0.colorHex) } ?? Color.gray

        return Button {
            detail = DayRef(date: date)
        } label: {
            VStack(spacing: 3) {
                Text("\(day)")
                    .font(.system(size: 12, weight: isToday ? .bold : .regular, design: .rounded))
                    .foregroundStyle(isToday ? Color(hex: "3D6BFF") : Color.primary.opacity(0.75))
                if let t = type {
                    Text(t.isRest ? "休" : t.short)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(color)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                        .background(color.opacity(t.isRest ? 0.06 : 0.16), in: RoundedRectangle(cornerRadius: 5))
                }
            }
            .frame(height: 50)
            .frame(maxWidth: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isToday ? Color(hex: "3D6BFF").opacity(0.10) : Color.white.opacity(0.32))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(isToday ? Color(hex: "3D6BFF").opacity(0.5) : Color.white.opacity(0.35), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .opacity(day == 0 ? 0 : 1)
    }

    private var legend: some View {
        HStack(spacing: 14) {
            ForEach(schedule.shiftTypes) { t in
                HStack(spacing: 5) {
                    Circle().fill(Color(hex: t.colorHex)).frame(width: 7, height: 7)
                    Text(t.short).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 6)
    }
}
