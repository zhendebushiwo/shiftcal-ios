import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var text: String = ""
    @State private var anchor: Date = Date()
    @State private var parsed: Parsed?
    @State private var message: String?
    @State private var showFilePicker = false

    struct Parsed {
        var crews: [String]
        var rows: [[String]]
        var length: Int
        var warnings: [String]
        var newTokens: [String]
    }

    private let sample = """
    班组\t1日\t2日\t3日\t4日\t5日\t6日\t7日\t8日
    一班\t夜\t休\t休\t白\t休\t夜\t白\t休
    二班\t白\t休\t夜\t休\t休\t白\t休\t夜
    三班\t休\t白\t休\t夜\t白\t休\t夜\t休
    四班\t休\t夜\t白\t休\t夜\t休\t休\t白
    """

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 190)
                        .font(.system(size: 13, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("粘贴排班表")
                } footer: {
                    Text("一行一个班组：第一列是班组名，后面每列是周期内一天的班次（白/夜/中/休，也可写白班、夜班）。用 Tab、逗号或空格分隔，从 Excel/微信复制的表格都能识别。")
                }

                Section {
                    Button("解析预览") { parse() }
                    Button("填入示例") { text = sample; parse() }
                    Button {
                        showFilePicker = true
                    } label: {
                        Label("从 CSV / TXT 文件导入", systemImage: "doc.badge.plus")
                    }
                }

                if let p = parsed {
                    Section {
                        HStack {
                            Text("班组")
                            Spacer()
                            Text("\(p.crews.count) 个").foregroundStyle(.secondary)
                        }
                        HStack {
                            Text("周期长度")
                            Spacer()
                            Text("\(p.length) 天").foregroundStyle(.secondary)
                        }
                        ForEach(Array(p.rows.enumerated()), id: \.offset) { idx, row in
                            HStack(spacing: 6) {
                                Text(idx < p.crews.count ? p.crews[idx] : "第\(idx+1)行")
                                    .font(.system(size: 13, weight: .medium))
                                    .frame(width: 46, alignment: .leading)
                                Text(row.joined(separator: " "))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer()
                            }
                        }
                        if !p.warnings.isEmpty {
                            ForEach(p.warnings, id: \.self) { w in
                                Text(w).font(.system(size: 11)).foregroundStyle(Color(hex: "D9822B"))
                            }
                        }
                        DatePicker("第 1 天对应日期", selection: $anchor, displayedComponents: .date)
                        Button("套用这张表") { apply(p) }
                            .font(.system(size: 15, weight: .semibold))
                    } header: {
                        Text("预览")
                    } footer: {
                        Text("套用后会覆盖当前班组、周期与手动调整；班次时间可在“设置 → 班次”里再改。")
                    }
                }

                if let m = message {
                    Section { Text(m).font(.system(size: 13)).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("导入排班表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { result in
                loadFile(result)
            }
        }
    }

    // MARK: 解析

    private func parse() {
        message = nil
        let lines = text.components(separatedBy: .newlines)
            .map { $0.replacingOccurrences(of: "\u{FEFF}", with: "").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        guard lines.count >= 2 else {
            message = "至少需要表头（或第一行班组）+ 一行班次"
            parsed = nil
            return
        }

        var rows: [[String]] = []
        var names: [String] = []
        var warnings: [String] = []
        var skippedHeader = false

        for (i, line) in lines.enumerated() {
            var cells = split(line)
            guard !cells.isEmpty else { continue }
            if !skippedHeader && i == 0 {
                let first = cells[0]
                if first.contains("班组") || first.contains("日期") || first.contains("班次") || cells.contains(where: { $0.contains("日期") }) {
                    skippedHeader = true
                    continue
                }
            }
            let name = cells.removeFirst()
            if name.contains("日期") || name == "班组" { continue }
            names.append(name)
            rows.append(cells)
        }

        // 对齐列数（按最多的一行）
        let length = rows.map { $0.count }.max() ?? 0
        guard length > 0, !rows.isEmpty else {
            message = "没识别到班次数据，检查一下每行是否有“白/夜/休”"
            parsed = nil
            return
        }
        if rows.count != names.count { warnings.append("行列不完全对齐，已按左对齐处理") }

        var normalized: [[String]] = []
        for row in rows {
            var r = row
            if r.count < length { r.append(contentsOf: Array(repeating: "休", count: length - r.count)) }
            if r.count > length { r = Array(r.prefix(length)) }
            normalized.append(r)
        }

        // 找出当前不认识的班次
        var known = Set<String>()
        for t in store.schedule.shiftTypes { known.insert(t.short); known.insert(t.name) }
        var unknown: [String] = []
        for row in normalized {
            for tok in row where !known.contains(tok) && !unknown.contains(tok) {
                unknown.append(tok)
            }
        }
        if !unknown.isEmpty {
            warnings.append("新增班次：\(unknown.joined(separator: "、"))，时间默认 08:00–20:00，可在“班次”里改")
        }

        parsed = Parsed(crews: names, rows: normalized, length: length, warnings: warnings, newTokens: unknown)
        message = "识别到 \(names.count) 个班组、\(length) 天"
    }

    private func split(_ line: String) -> [String] {
        var cells = line.components(separatedBy: "\t")
        if cells.count < 2 {
            cells = line.components(separatedBy: ",")
        }
        if cells.count < 2 {
            cells = line.components(separatedBy: "，")
        }
        if cells.count < 2 {
            cells = line.components(separatedBy: ";")
        }
        if cells.count < 2 {
            cells = line.split(whereSeparator: { $0 == " " || $0 == "　" }).map { String($0) }
        }
        return cells.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func loadFile(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let content = try? String(contentsOf: url, encoding: .utf8) {
                text = content
                parse()
            } else {
                message = "读取文件失败，换 UTF-8 编码的 CSV 试试"
            }
        case .failure(let err):
            message = err.localizedDescription
        }
    }

    // MARK: 应用

    private func apply(_ p: Parsed) {
        var s = store.schedule

        var map: [String: UUID] = [:]
        for t in s.shiftTypes {
            map[t.short] = t.id
            map[t.name] = t.id
        }
        let palette = ["2FB27A", "3D6BFF", "F2952B", "8E5BFF", "E5484D", "48C9B0", "F5C242", "8E8E93"]
        var ci = 0
        for tok in p.newTokens {
            let color = palette[ci % palette.count]
            ci += 1
            let rest = tok.contains("休")
            var t = ShiftType(name: tok.hasSuffix("班") ? tok : tok + "班", short: tok,
                              startMinutes: 8 * 60, endMinutes: 20 * 60,
                              isRest: rest, colorHex: rest ? "8E8E93" : color)
            if tok.contains("夜") {
                t.startMinutes = 20 * 60
                t.endMinutes = 8 * 60
                t.endAnchor = true
                t.colorHex = palette[1]
            }
            s.shiftTypes.append(t)
            map[tok] = t.id
            map[t.name] = t.id
        }

        let crewPalette = ["4C9BFF", "FF8A5B", "B07CFF", "F5C242", "48C9B0", "FF6B9A", "7BC043", "9E9E9E"]
        var crews: [Crew] = []
        for (i, name) in p.crews.enumerated() {
            if let old = s.crews.first(where: { $0.name == name }) {
                var c = old
                c.offset = i
                crews.append(c)
            } else {
                crews.append(Crew(name: name, colorHex: crewPalette[i % crewPalette.count], offset: i))
            }
        }

        var slots: [[UUID]] = []
        for row in p.rows {
            slots.append(row.map { tok in map[tok] ?? s.shiftTypes.first { $0.isRest }?.id ?? UUID() })
        }

        s.crews = crews
        s.slots = slots
        s.cycleLength = p.length
        s.anchorDate = Engine.cal.startOfDay(for: anchor)
        s.useSimple = false
        s.baseSlots = slots.first ?? []
        s.overrides = [:]
        s.timeOverrides = [:]
        if s.myCrewID == nil || !crews.contains(where: { $0.id == s.myCrewID }) {
            s.myCrewID = crews.first?.id
        }
        if let ids = s.widgetCrewIDs {
            s.widgetCrewIDs = ids.filter { id in crews.contains(where: { $0.id == id }) }
        }

        store.schedule = s
        message = "已套用：\(crews.count) 个班组、\(p.length) 天周期"
        dismiss()
    }
}
