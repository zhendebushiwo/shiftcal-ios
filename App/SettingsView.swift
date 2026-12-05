import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @State private var showCycleEditor = false
    @State private var editingCrew: Crew?
    @State private var editingShift: ShiftType?
    @State private var showResetAlert = false
    @State private var showImport = false

    private var schedule: Schedule { store.schedule }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("我的班组", selection: Binding(
                        get: { store.schedule.myCrewID ?? store.schedule.crews.first?.id ?? UUID() },
                        set: { store.schedule.myCrewID = $0 }
                    )) {
                        ForEach(schedule.crews) { c in
                            Text(c.name).tag(c.id)
                        }
                    }
                } header: {
                    Text("我是谁")
                }

                Section {
                    ForEach(schedule.shiftTypes) { t in
                        Button {
                            editingShift = t
                        } label: {
                            HStack {
                                Circle().fill(Color(hex: t.colorHex)).frame(width: 9, height: 9)
                                Text(t.name).foregroundStyle(.primary)
                                Spacer()
                                Text(t.timeText).font(.system(size: 12)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { idx in
                        let ids = idx.map { schedule.shiftTypes[$0].id }
                        store.schedule.shiftTypes.remove(atOffsets: idx)
                        for i in store.schedule.slots.indices {
                            store.schedule.slots[i] = store.schedule.slots[i].map { ids.contains($0) ? fallbackID() : $0 }
                        }
                    }
                    Button {
                        editingShift = ShiftType(name: "新班次", short: "新", startMinutes: 8 * 60, endMinutes: 20 * 60, colorHex: "48C9B0")
                    } label: {
                        Label("添加班次", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("班次（可增删、改上下班时间）")
                } footer: {
                    Text("共 \(schedule.shiftTypes.count) 种班次。休息类班次请打开“休息”开关。")
                }

                Section {
                    ForEach(schedule.crews) { c in
                        Button {
                            editingCrew = c
                        } label: {
                            HStack {
                                Circle().fill(Color(hex: c.colorHex)).frame(width: 9, height: 9)
                                Text(c.name).foregroundStyle(.primary)
                                Spacer()
                                Text("相位 \(c.offset) 天").font(.system(size: 12)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { idx in
                        store.schedule.crews.remove(atOffsets: idx)
                        store.schedule.slots.remove(atOffsets: idx)
                        if store.schedule.myCrewID == nil { store.schedule.myCrewID = store.schedule.crews.first?.id }
                    }
                    Button {
                        addCrew()
                    } label: {
                        Label("添加班组", systemImage: "plus.circle.fill")
                    }
                } header: {
                    Text("班组（数量可自定义）")
                } footer: {
                    Text("当前 \(schedule.crews.count) 个班组。")
                }

                Section {
                    HStack {
                        Text("周期")
                        Spacer()
                        Text("\(schedule.cycleLength) 天 · \(schedule.useSimple ? "相位模式" : "逐班组模式")")
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        showCycleEditor = true
                    } label: {
                        Label("编辑排班周期", systemImage: "square.grid.3x3.fill")
                    }
                    Menu {
                        ForEach(Presets.all) { p in
                            Button(p.name) { apply(p) }
                        }
                    } label: {
                        Label("套用预设模板", systemImage: "wand.and.stars")
                    }
                    Button {
                        showImport = true
                    } label: {
                        Label("导入排班表（粘贴 / CSV）", systemImage: "square.and.arrow.down")
                    }
                    DatePicker("周期起始日", selection: Binding(
                        get: { store.schedule.anchorDate },
                        set: { store.schedule.anchorDate = Engine.cal.startOfDay(for: $0) }
                    ), displayedComponents: .date)
                } header: {
                    Text("排班方式")
                } footer: {
                    Text("周期第一天的班次由“编辑排班周期”决定；改起点不会改变已有手动调整。")
                }

                Section {
                    Toggle("显示班组长姓名", isOn: Binding(
                        get: { store.schedule.showLeaderNames ?? true },
                        set: { store.schedule.showLeaderNames = $0 }
                    ))
                    Toggle("显示倒计时", isOn: Binding(
                        get: { store.schedule.countdownEnabled ?? true },
                        set: { store.schedule.countdownEnabled = $0 }
                    ))
                    if store.schedule.countdownEnabled ?? true {
                        Stepper("倒计时最多 \(store.schedule.countdownLimit) 天", value: Binding(
                            get: { store.schedule.countdownLimit },
                            set: { store.schedule.countdownMaxDays = $0 }
                        ), in: 3...60)
                        TextField("左侧标题", text: Binding(
                            get: { store.schedule.countdownLeftLabelText },
                            set: { store.schedule.countdownLeftLabel = $0 }
                        ))
                        TextField("右侧标题", text: Binding(
                            get: { store.schedule.countdownRightLabelText },
                            set: { store.schedule.countdownRightLabel = $0 }
                        ))
                    }
                    ForEach(schedule.crews) { c in
                        Toggle(isOn: Binding(
                            get: {
                                let ids = store.schedule.widgetCrewIDs
                                    ?? (store.schedule.myCrewID.map { [$0] } ?? [])
                                return ids.contains(c.id)
                            },
                            set: { on in
                                var ids = store.schedule.widgetCrewIDs
                                    ?? (store.schedule.myCrewID.map { [$0] } ?? [])
                                if on {
                                    if !ids.contains(c.id) { ids.append(c.id) }
                                } else {
                                    ids.removeAll { $0 == c.id }
                                }
                                store.schedule.widgetCrewIDs = ids
                            }
                        )) {
                            HStack(spacing: 8) {
                                Circle().fill(Color(hex: c.colorHex)).frame(width: 9, height: 9)
                                Text(c.name)
                            }
                        }
                    }
                } header: {
                    Text("小组件")
                } footer: {
                    Text("小号最多 3 个班组，中号最多 4 个。倒计时在组件左右两侧，标题可改成自己的说法（如“距开班”“距休班”）。")
                }

                Section {
                    Button(role: .destructive) {
                        showResetAlert = true
                    } label: {
                        Text("恢复默认（按 2026 年度实际表）")
                    }
                } header: {
                    Text("数据")
                }
            }
            .scrollContentBackground(.hidden)
            .background(ScreenBackground())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showImport) {
                ImportView().environmentObject(store)
            }
            .sheet(isPresented: $showCycleEditor) {
                CycleEditorView().environmentObject(store)
            }
            .sheet(item: $editingCrew) { c in
                CrewEditorView(crew: c).environmentObject(store)
            }
            .sheet(item: $editingShift) { s in
                ShiftTypeEditorView(type: s).environmentObject(store)
            }
            .alert("恢复默认排班？", isPresented: $showResetAlert) {
                Button("取消", role: .cancel) {}
                Button("恢复", role: .destructive) {
                    store.schedule = Schedule.makeDefault()
                }
            } message: {
                Text("会清除所有手动调整，回到 4 班组 8 天的实际倒班表。")
            }
        }
    }

    private func fallbackID() -> UUID {
        let rest = store.schedule.shiftTypes.first { $0.isRest }
        return rest?.id ?? store.schedule.shiftTypes.first!.id
    }

    private func addCrew() {
        let palette = ["4C9BFF", "FF8A5B", "B07CFF", "F5C242", "48C9B0", "FF6B9A", "7BC043", "9E9E9E"]
        let names = ["一", "二", "三", "四", "五", "六", "七", "八"]
        let n = store.schedule.crews.count + 1
        let name = n <= names.count ? "\(names[n - 1])班" : "\(n)班"
        let c = Crew(name: name, colorHex: palette[(n - 1) % palette.count], offset: 0)
        store.schedule.crews.append(c)
        let restID = store.schedule.shiftTypes.first { $0.isRest }?.id ?? store.schedule.shiftTypes.first!.id
        store.schedule.slots.append(Array(repeating: restID, count: store.schedule.cycleLength))
    }

    private func apply(_ p: Preset) {
        store.schedule.apply(p)
    }
}

// MARK: - 班次编辑

struct ShiftTypeEditorView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: ShiftType

    init(type: ShiftType) {
        _draft = State(initialValue: type)
    }

    private let palette = ["2FB27A", "3D6BFF", "F2952B", "8E5BFF", "E5484D", "48C9B0", "8E8E93", "F5C242"]

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("名称", text: $draft.name)
                    TextField("简称（月历上显示）", text: $draft.short)
                    Toggle("是休息（不计算时间）", isOn: $draft.isRest)
                }

                if !draft.isRest {
                    Section("上下班时间") {
                        DatePicker("上班", selection: timeBinding(\.startMinutes), displayedComponents: .hourAndMinute)
                        DatePicker("下班", selection: timeBinding(\.endMinutes), displayedComponents: .hourAndMinute)
                        HStack {
                            Text("时长")
                            Spacer()
                            Text(draft.hoursText).foregroundStyle(.secondary)
                        }
                        if draft.overnight {
                            Toggle("跨天班按“结束日”记", isOn: Binding(
                                get: { draft.endAnchor ?? (draft.overnight && draft.durationMinutes <= 720) },
                                set: { draft.endAnchor = $0 }
                            ))
                            Text("开启后，“4日夜班”表示 3日20:00 到 4日08:00（夜班常规记法）；关闭则从 4日20:00 开始。")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                    }
                }

                Section("颜色") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 8), spacing: 10) {
                        ForEach(palette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(height: 26)
                                .overlay {
                                    Circle().strokeBorder(Color.primary.opacity(draft.colorHex == hex ? 0.6 : 0), lineWidth: 2)
                                }
                                .onTapGesture { draft.colorHex = hex }
                        }
                    }
                }

                Section {
                    Button("删除这个班次", role: .destructive) { deleteType() }
                }
            }
            .navigationTitle("编辑班次")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
        }
    }

    private func timeBinding(_ keyPath: WritableKeyPath<ShiftType, Int>) -> Binding<Date> {
        Binding(
            get: {
                let m = draft[keyPath: keyPath]
                var comps = Engine.cal.dateComponents([.year, .month, .day], from: Date())
                comps.hour = m / 60
                comps.minute = m % 60
                return Engine.cal.date(from: comps) ?? Date()
            },
            set: { d in
                let comps = Engine.cal.dateComponents([.hour, .minute], from: d)
                draft[keyPath: keyPath] = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
            }
        )
    }

    private func save() {
        if let i = store.schedule.shiftTypes.firstIndex(where: { $0.id == draft.id }) {
            store.schedule.shiftTypes[i] = draft
        } else {
            store.schedule.shiftTypes.append(draft)
        }
        dismiss()
    }

    private func deleteType() {
        guard let i = store.schedule.shiftTypes.firstIndex(where: { $0.id == draft.id }) else { return }
        let removed = draft.id
        store.schedule.shiftTypes.remove(at: i)
        let restID = store.schedule.shiftTypes.first { $0.isRest }?.id ?? store.schedule.shiftTypes.first?.id
        for r in store.schedule.slots.indices {
            store.schedule.slots[r] = store.schedule.slots[r].map { $0 == removed ? (restID ?? $0) : $0 }
        }
        store.schedule.overrides = store.schedule.overrides.filter { $0.value != removed }
        dismiss()
    }
}

// MARK: - 班组编辑

struct CrewEditorView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Crew

    init(crew: Crew) {
        _draft = State(initialValue: crew)
    }

    private let palette = ["4C9BFF", "FF8A5B", "B07CFF", "F5C242", "48C9B0", "FF6B9A", "7BC043", "9E9E9E"]

    var body: some View {
        NavigationStack {
            Form {
                Section("名称") {
                    TextField("班组名", text: $draft.name)
                    TextField("班组长姓名（可不填）", text: Binding(
                        get: { draft.leaderName ?? "" },
                        set: { draft.leaderName = $0.isEmpty ? nil : $0 }
                    ))
                }
                Section("颜色") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 8), spacing: 10) {
                        ForEach(palette, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(height: 26)
                                .overlay {
                                    Circle().strokeBorder(Color.primary.opacity(draft.colorHex == hex ? 0.6 : 0), lineWidth: 2)
                                }
                                .onTapGesture { draft.colorHex = hex }
                        }
                    }
                }
                Section {
                    Stepper("相位偏移：\(draft.offset) 天", value: $draft.offset, in: 0...max(1, store.schedule.cycleLength - 1))
                } footer: {
                    Text("仅在「相位模式」（一个基准序列 + 各班组错开）下生效。")
                }
                Section {
                    Button("删除这个班组", role: .destructive) { remove() }
                }
            }
            .navigationTitle("编辑班组")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") { save() } }
            }
        }
    }

    private func save() {
        if let i = store.schedule.crews.firstIndex(where: { $0.id == draft.id }) {
            store.schedule.crews[i] = draft
        }
        if store.schedule.useSimple { store.schedule.rebuildFromSimple() }
        dismiss()
    }

    private func remove() {
        guard let i = store.schedule.crews.firstIndex(where: { $0.id == draft.id }) else { return }
        store.schedule.crews.remove(at: i)
        if i < store.schedule.slots.count { store.schedule.slots.remove(at: i) }
        if store.schedule.myCrewID == draft.id { store.schedule.myCrewID = store.schedule.crews.first?.id }
        dismiss()
    }
}
