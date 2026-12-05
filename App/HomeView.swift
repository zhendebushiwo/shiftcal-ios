import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: Store

    private var schedule: Schedule { store.schedule }
    private var crew: Crew? { schedule.myCrew }
    private var today: Date { Engine.cal.startOfDay(for: Date()) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    heroCard
                    handoverCard
                    upcomingCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 32)
            }
            .background(ScreenBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("我的班")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                }
                ToolbarItem(placement: .topBarTrailing) { crewMenu }
            }
        }
    }

    // MARK: 班组切换

    private var crewMenu: some View {
        Menu {
            ForEach(schedule.crews) { c in
                Button {
                    store.schedule.myCrewID = c.id
                } label: {
                    if c.id == crew?.id {
                        Label(c.name, systemImage: "checkmark")
                    } else {
                        Text(c.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Circle()
                    .fill(Color(hex: crew?.colorHex ?? "999999"))
                    .frame(width: 8, height: 8)
                Text(crew?.name ?? "选择班组")
                    .font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
        }
    }

    // MARK: 今日

    private var heroCard: some View {
        let type = crew.flatMap { Engine.shift(date: today, crew: $0, in: schedule) }
        let color = type.map { Color(hex: $0.colorHex) } ?? Color.secondary

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(Fmt.monthDay.string(from: today) + " " + Fmt.weekday.string(from: today))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if let c = crew {
                    Text(c.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(hex: c.colorHex))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color(hex: c.colorHex).opacity(0.13), in: Capsule())
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(type?.name ?? "休息")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                if let t = type, !t.isRest {
                    Text(Engine.hoursText(date: today, crew: crew, in: schedule) ?? t.hoursText)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            if let t = type, !t.isRest {
                Text(Engine.timeText(date: today, crew: crew, in: schedule) ?? t.timeText)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.75))
                shiftProgress(type: t)
            } else {
                Text("今天休息")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                if let next = nextShiftAfterToday() {
                    Text("下次上班：\(Fmt.monthDay.string(from: next.date)) \(Fmt.weekday.string(from: next.date)) · \(next.type.name) \(next.type.isRest ? "" : next.type.timeText)")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.primary.opacity(0.7))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func shiftProgress(type: ShiftType) -> some View {
        TimelineView(.periodic(from: .now, by: 60)) { _ in
            let tm = Engine.times(date: today, crew: crew, in: schedule) ?? (type.startMinutes, type.endMinutes)
            let start = Engine.cal.startOfDay(for: today).addingTimeInterval(TimeInterval(tm.start * 60))
            let end = start.addingTimeInterval(TimeInterval(Engine.spanMinutes(tm.start, tm.end) * 60))
            let now = Date()
            let total = max(1, end.timeIntervalSince(start))
            let done = min(1, max(0, now.timeIntervalSince(start) / total))

            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(LinearGradient(colors: [Color(hex: type.colorHex).opacity(0.85), Color(hex: type.colorHex)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(6, geo.size.width * done))
                    }
                }
                .frame(height: 6)

                HStack {
                    if now < end {
                        Text(now < start ? "距上班 \(Fmt.remaining(to: start))" : "进行中 · 距下班 \(Fmt.remaining(to: end))")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("本班已结束")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(Int(done * 100))%")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func nextShiftAfterToday() -> (date: Date, type: ShiftType)? {
        guard let c = crew else { return nil }
        for i in 1...30 {
            guard let d = Engine.cal.date(byAdding: .day, value: i, to: today) else { continue }
            if let t = Engine.shift(date: d, crew: c, in: schedule), !t.isRest {
                return (d, t)
            }
        }
        return nil
    }

    // MARK: 交接

    private var isRestToday: Bool {
        guard let c = crew, let t = Engine.shift(date: today, crew: c, in: schedule) else { return true }
        return t.isRest
    }

    private var handoverCard: some View {
        let ho = crew.map { Engine.handoverDetail(date: today, crew: $0, in: schedule) }

        return VStack(alignment: .leading, spacing: 14) {
            Text("班组交接")
                .font(.system(size: 15, weight: .semibold))

            handoverRow(title: "我们接谁的班",
                        crew: ho?.prev?.crew,
                        type: ho?.prev?.type,
                        hint: ho?.prev.map { "\(Fmt.weekday.string(from: $0.date)) · \($0.type.timeText)" })

            Divider().opacity(0.35)

            handoverRow(title: "谁来接我们的班",
                        crew: ho?.next?.crew,
                        type: ho?.next?.type,
                        hint: ho?.next.map { "\(Fmt.weekday.string(from: $0.date)) · \($0.type.timeText)" })

            if isRestToday {
                Text("今天休息，没有交接班")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func handoverRow(title: String, crew: Crew?, type: ShiftType?, hint: String?) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                if let c = crew, let t = type {
                    HStack(spacing: 8) {
                        Circle().fill(Color(hex: c.colorHex)).frame(width: 9, height: 9)
                        Text(c.name).font(.system(size: 16, weight: .semibold))
                        ShiftChip(type: t, size: 12)
                    }
                    if let h = hint {
                        Text(h).font(.system(size: 11)).foregroundStyle(.tertiary)
                    }
                } else {
                    Text("—").font(.system(size: 16, weight: .semibold)).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
    }

    // MARK: 未来 7 天

    private var upcomingCard: some View {
        let rows: [(date: Date, type: ShiftType?)] = crew.map { Engine.upcoming(days: 7, myCrew: $0, in: schedule) } ?? []

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("未来 7 天")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                NavigationLink("月历") { CalendarView() }
                    .font(.system(size: 12, weight: .medium))
            }

            ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                HStack(spacing: 10) {
                    Text(idx == 0 ? "今天" : Fmt.weekday.string(from: row.date))
                        .font(.system(size: 13, weight: idx == 0 ? .semibold : .regular))
                        .foregroundStyle(idx == 0 ? .primary : .secondary)
                        .frame(width: 46, alignment: .leading)
                    Text(Fmt.monthDay.string(from: row.date))
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .frame(width: 52, alignment: .leading)
                    ShiftChip(type: row.type, size: 12)
                    if let t = row.type, !t.isRest {
                        Text(t.timeText)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}
