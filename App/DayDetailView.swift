import SwiftUI

struct DayDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let date: Date

    private var schedule: Schedule { store.schedule }
    private var crew: Crew? { schedule.myCrew }
    private var key: String { crew.map { Engine.key(date, $0.id) } ?? "" }

    private var hasOverride: Bool {
        !key.isEmpty && schedule.overrides[key] != nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    myCard
                    timeCard
                    allCrewCard
                    if hasOverride { resetCard }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(ScreenBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(Fmt.monthDay.string(from: date) + " " + Fmt.weekday.string(from: date))
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    // MARK: 我的班

    private var myCard: some View {
        let t = crew.flatMap { Engine.shift(date: date, crew: $0, in: schedule) }
        let color = t.map { Color(hex: $0.colorHex) } ?? Color.secondary

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("我的班").font(.system(size: 15, weight: .semibold))
                Spacer()
                if hasOverride {
                    Text("已手动调整").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color(hex: "F2952B"))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color(hex: "F2952B").opacity(0.14), in: Capsule())
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(t?.name ?? "休息")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                if let t = t, !t.isRest {
                    Text(t.timeText).font(.system(size: 13)).foregroundStyle(.secondary)
                }
                Spacer()
            }

            Text("这一天改成")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(schedule.shiftTypes) { st in
                        Button {
                            guard let c = crew else { return }
                            store.schedule.overrides[Engine.key(date, c.id)] = st.id
                        } label: {
                            Text(st.short)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color(hex: st.colorHex))
                                .frame(width: 40, height: 32)
                                .background(Color(hex: st.colorHex).opacity(t?.id == st.id ? 0.22 : 0.08),
                                            in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(Color(hex: st.colorHex).opacity(t?.id == st.id ? 0.9 : 0.25), lineWidth: 1)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    // MARK: 全部班组

    private var allCrewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("当天各班").font(.system(size: 15, weight: .semibold))

            ForEach(schedule.crews) { c in
                let t = Engine.shift(date: date, crew: c, in: schedule)
                HStack(spacing: 10) {
                    Circle().fill(Color(hex: c.colorHex)).frame(width: 9, height: 9)
                    Text(c.name).font(.system(size: 15, weight: c.id == crew?.id ? .semibold : .regular))
                    if schedule.showsLeader, let l = c.leaderName, !l.isEmpty {
                        Text("班长 " + l).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    if c.id == crew?.id {
                        Text("我").font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color(hex: "3D6BFF"), in: Capsule())
                    }
                    Spacer()
                    ShiftChip(type: t, size: 12)
                    if let t = t, !t.isRest {
                        Text(t.timeText).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
                .contextMenu {
                    Button("跟随周期（自动）") {
                        store.schedule.overrides[Engine.key(date, c.id)] = nil
                    }
                    ForEach(schedule.shiftTypes) { st in
                        Button(st.name) {
                            store.schedule.overrides[Engine.key(date, c.id)] = st.id
                        }
                    }
                }
                if c.id != schedule.crews.last?.id {
                    Divider().opacity(0.3)
                }
            }

            Text("长按某个班组可临时调整这一天")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    // MARK: 当天上下班时间

    @ViewBuilder private var timeCard: some View {
        if let c = crew,
           let ty = Engine.shift(date: date, crew: c, in: schedule), !ty.isRest {
            let tm = Engine.times(date: date, crew: c, in: schedule) ?? (ty.startMinutes, ty.endMinutes)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("当天上下班时间").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    if hasTimeOverride {
                        Button("恢复默认") {
                            store.schedule.timeOverrides[Engine.key(date, c.id)] = nil
                        }
                        .font(.system(size: 12, weight: .medium))
                    }
                }

                HStack(spacing: 16) {
                    timePicker("上班", minutes: tm.start) { m in setTime(true, m, crew: c, type: ty) }
                    timePicker("下班", minutes: tm.end) { m in setTime(false, m, crew: c, type: ty) }
                    Spacer()
                    Text(Engine.hoursText(date: date, crew: c, in: schedule) ?? "")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                Text("只改这一天，不影响其它日期")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
        }
    }

    private func timePicker(_ title: String, minutes: Int, onChange: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
            DatePicker("", selection: Binding(
                get: { dateFromMinutes(minutes) },
                set: { onChange(minutesFromDate($0)) }
            ), displayedComponents: .hourAndMinute)
            .labelsHidden()
        }
    }

    private var hasTimeOverride: Bool {
        guard let c = crew else { return false }
        return schedule.timeOverrides[Engine.key(date, c.id)] != nil
    }

    private func dateFromMinutes(_ m: Int) -> Date {
        var comps = Engine.cal.dateComponents([.year, .month, .day], from: date)
        comps.hour = m / 60
        comps.minute = m % 60
        return Engine.cal.date(from: comps) ?? date
    }

    private func minutesFromDate(_ d: Date) -> Int {
        let comps = Engine.cal.dateComponents([.hour, .minute], from: d)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }

    private func setTime(_ isStart: Bool, _ m: Int, crew: Crew, type: ShiftType) {
        var pair = store.schedule.timeOverrides[Engine.key(date, crew.id)] ?? [type.startMinutes, type.endMinutes]
        if pair.count < 2 { pair = [type.startMinutes, type.endMinutes] }
        if isStart { pair[0] = m } else { pair[1] = m }
        store.schedule.timeOverrides[Engine.key(date, crew.id)] = pair
    }

    private var resetCard: some View {
        Button {
            if let c = crew { store.schedule.overrides[Engine.key(date, c.id)] = nil }
        } label: {
            Text("恢复为周期排班")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(hex: "3D6BFF"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
