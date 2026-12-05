import SwiftUI

struct CycleEditorView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Int = 1

    private var schedule: Schedule { store.schedule }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("模式", selection: $mode) {
                        Text("相位模式").tag(0)
                        Text("逐班组编辑").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { value in
                        store.schedule.useSimple = (value == 0)
                        if value == 0 { syncBase() }
                    }
                } footer: {
                    if mode == 0 {
                        Text("设定一个基准序列，各班组按「相位偏移」自动错开。适合规则轮转。")
                    } else {
                        Text("直接编辑每个班组在周期内每天的班次，最灵活，可精确复刻实际排班表。")
                    }
                }

                Section("周期长度") {
                    Stepper("周期 \(schedule.cycleLength) 天", value: Binding(
                        get: { max(1, store.schedule.cycleLength) },
                        set: { setLength($0) }
                    ), in: 1...31)
                }

                if mode == 0 {
                    simpleSection
                } else {
                    gridSection
                }

                Section("预设模板") {
                    ForEach(Presets.all) { p in
                        Button {
                            store.schedule.apply(p)
                            mode = 0
                        } label: {
                            HStack {
                                Text(p.name).foregroundStyle(.primary)
                                Spacer()
                                Text("\(p.crews) 班组").font(.system(size: 12)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("排班周期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear { mode = schedule.useSimple ? 0 : 1 }
        }
    }

    // MARK: 相位模式

    private var simpleSection: some View {
        Group {
            Section("基准序列（点击方块切换班次）") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(0..<max(1, schedule.cycleLength), id: \.self) { j in
                            baseCell(j)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("各班组相位") {
                ForEach(Array(schedule.crews.enumerated()), id: \.element.id) { idx, c in
                    Stepper(value: Binding(
                        get: { store.schedule.crews[idx].offset },
                        set: { v in
                            store.schedule.crews[idx].offset = v
                            store.schedule.rebuildFromSimple()
                        }
                    ), in: 0...max(1, schedule.cycleLength - 1)) {
                        HStack(spacing: 8) {
                            Circle().fill(Color(hex: c.colorHex)).frame(width: 9, height: 9)
                            Text(c.name)
                            Spacer()
                            Text("\(c.offset) 天").foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func baseCell(_ j: Int) -> some View {
        let id = baseID(j)
        let t = Engine.type(id, in: schedule)
        return Button {
            setBase(j, nextTypeID(after: id))
        } label: {
            VStack(spacing: 2) {
                Text(t?.short ?? "?")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: t?.colorHex ?? "999999"))
                Text("\(j + 1)")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 42, height: 46)
            .background(Color(hex: t?.colorHex ?? "999999").opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(hex: t?.colorHex ?? "999999").opacity(0.35), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: 逐班组模式

    private var gridSection: some View {
        Section("每个班组 × 每天") {
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(schedule.crews.enumerated()), id: \.element.id) { ci, c in
                        HStack(spacing: 5) {
                            HStack(spacing: 5) {
                                Circle().fill(Color(hex: c.colorHex)).frame(width: 8, height: 8)
                                Text(c.name).font(.system(size: 12, weight: .medium)).frame(width: 40, alignment: .leading)
                            }
                            ForEach(0..<max(1, schedule.cycleLength), id: \.self) { j in
                                gridCell(ci: ci, j: j)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func gridCell(ci: Int, j: Int) -> some View {
        let id = slotID(ci, j)
        let t = Engine.type(id, in: schedule)
        return Button {
            setSlot(ci, j, nextTypeID(after: id))
        } label: {
            VStack(spacing: 1) {
                Text(t?.short ?? "?")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: t?.colorHex ?? "999999"))
                Text("\(j + 1)").font(.system(size: 8)).foregroundStyle(.secondary)
            }
            .frame(width: 34, height: 40)
            .background(Color(hex: t?.colorHex ?? "999999").opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color(hex: t?.colorHex ?? "999999").opacity(0.3), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: 数据操作

    private func syncBase() {
        let restID = store.schedule.shiftTypes.first { $0.isRest }?.id ?? store.schedule.shiftTypes.first?.id ?? UUID()
        var base = store.schedule.baseSlots
        while base.count < store.schedule.cycleLength { base.append(restID) }
        if base.count > store.schedule.cycleLength { base = Array(base.prefix(store.schedule.cycleLength)) }
        store.schedule.baseSlots = base
        store.schedule.rebuildFromSimple()
    }

    private func baseID(_ j: Int) -> UUID {
        let base = store.schedule.baseSlots
        if j < base.count { return base[j] }
        return store.schedule.shiftTypes.first?.id ?? UUID()
    }

    private func setBase(_ j: Int, _ id: UUID) {
        syncBase()
        if j < store.schedule.baseSlots.count {
            store.schedule.baseSlots[j] = id
            store.schedule.rebuildFromSimple()
        }
    }

    private func slotID(_ ci: Int, _ j: Int) -> UUID {
        guard ci < store.schedule.slots.count, j < store.schedule.slots[ci].count else {
            return store.schedule.shiftTypes.first?.id ?? UUID()
        }
        return store.schedule.slots[ci][j]
    }

    private func setSlot(_ ci: Int, _ j: Int, _ id: UUID) {
        normalize()
        guard ci < store.schedule.slots.count, j < store.schedule.slots[ci].count else { return }
        store.schedule.slots[ci][j] = id
        store.schedule.useSimple = false
        store.schedule.overrides = [:]
    }

    private func setLength(_ n: Int) {
        let len = max(1, n)
        let restID = store.schedule.shiftTypes.first { $0.isRest }?.id ?? store.schedule.shiftTypes.first?.id ?? UUID()
        store.schedule.cycleLength = len
        for i in store.schedule.slots.indices {
            var row = store.schedule.slots[i]
            while row.count < len { row.append(restID) }
            if row.count > len { row = Array(row.prefix(len)) }
            store.schedule.slots[i] = row
        }
        var base = store.schedule.baseSlots
        while base.count < len { base.append(restID) }
        if base.count > len { base = Array(base.prefix(len)) }
        store.schedule.baseSlots = base
        if store.schedule.useSimple { store.schedule.rebuildFromSimple() }
    }

    private func normalize() {
        let restID = store.schedule.shiftTypes.first { $0.isRest }?.id ?? store.schedule.shiftTypes.first?.id ?? UUID()
        while store.schedule.slots.count < store.schedule.crews.count {
            store.schedule.slots.append(Array(repeating: restID, count: store.schedule.cycleLength))
        }
        for i in store.schedule.slots.indices {
            while store.schedule.slots[i].count < store.schedule.cycleLength {
                store.schedule.slots[i].append(restID)
            }
        }
    }

    private func nextTypeID(after id: UUID) -> UUID {
        let types = store.schedule.shiftTypes
        guard !types.isEmpty else { return UUID() }
        guard let i = types.firstIndex(where: { $0.id == id }) else { return types[0].id }
        return types[(i + 1) % types.count].id
    }
}
