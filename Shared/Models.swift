import Foundation
import SwiftUI

// MARK: - 班次（可自由增删、改时间）

struct ShiftType: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String        // 白班
    var short: String       // 白
    var startMinutes: Int   // 从 0 点起算的分钟
    var endMinutes: Int     // 小于开始时间表示跨天
    var isRest: Bool
    var colorHex: String
    /// 跨天班次是否“以结束日为该格日期”（夜班默认是：4日夜班 = 3日20:00 → 4日8:00）
    var endAnchor: Bool?

    init(id: UUID = UUID(), name: String, short: String,
         startMinutes: Int, endMinutes: Int,
         isRest: Bool = false, colorHex: String, endAnchor: Bool? = nil) {
        self.id = id
        self.name = name
        self.short = short
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
        self.isRest = isRest
        self.colorHex = colorHex
        self.endAnchor = endAnchor
    }

    var durationMinutes: Int {
        if isRest { return 0 }
        var d = endMinutes - startMinutes
        if d <= 0 { d += 1440 }
        return d
    }

    var overnight: Bool { !isRest && endMinutes <= startMinutes }

    var timeText: String {
        if isRest { return "休息" }
        let s = String(format: "%02d:%02d", startMinutes / 60, startMinutes % 60)
        let e = String(format: "%02d:%02d", endMinutes / 60, endMinutes % 60)
        return overnight ? "\(s) – 次日 \(e)" : "\(s) – \(e)"
    }

    var hoursText: String {
        if isRest { return "—" }
        let h = Double(durationMinutes) / 60.0
        return h == Double(Int(h)) ? "\(Int(h)) 小时" : String(format: "%.1f 小时", h)
    }
}

// MARK: - 班组（数量、名称、颜色、相位都可改）

struct Crew: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var colorHex: String
    var offset: Int     // 简单模式下相对基准序列错开的天数
    var leaderName: String?

    init(id: UUID = UUID(), name: String, colorHex: String, offset: Int = 0, leaderName: String? = nil) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.offset = offset
        self.leaderName = leaderName
    }
}

// MARK: - 排班表

struct Schedule: Codable {
    var shiftTypes: [ShiftType]
    var crews: [Crew]
    var cycleLength: Int
    var anchorDate: Date              // 周期第 0 天
    var slots: [[UUID]]               // 行 = 班组，列 = 周期第几天
    var overrides: [String: UUID] = [:]   // 单日单班组的临时调整
    var myCrewID: UUID?
    var useSimple: Bool = false       // true = 一个基准序列 + 各班组相位
    var baseSlots: [UUID] = []
    var timeOverrides: [String: [Int]] = [:]   // 单日单班组的上下班时间 [start, end]
    var widgetCrewIDs: [UUID]? = nil           // 小组件要显示的班组；空 = 只显示我的班组
    var showLeaderNames: Bool? = nil           // 是否显示班组长姓名
    var countdownEnabled: Bool? = nil          // 小组件是否显示倒计时
    var countdownMaxDays: Int? = nil           // 倒计时最多显示多少天
    var countdownLeftLabel: String? = nil      // 左侧倒计时标题，默认“距上班”
    var countdownRightLabel: String? = nil     // 右侧倒计时标题，默认“距休息”

    // 预留，方便以后扩展
    var note: String = ""
}

// MARK: - 计算引擎

enum Engine {
    static let cal = Calendar(identifier: .gregorian)

    static func key(_ date: Date, _ crewID: UUID) -> String {
        dateKey(date) + "|" + crewID.uuidString
    }

    static func dateKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone.current
        return f.string(from: date)
    }

    static func dayIndex(_ date: Date, anchor: Date) -> Int {
        let a = cal.startOfDay(for: anchor)
        let d = cal.startOfDay(for: date)
        return cal.dateComponents([.day], from: a, to: d).day ?? 0
    }

    static func mod(_ i: Int, _ n: Int) -> Int {
        guard n > 0 else { return 0 }
        let m = i % n
        return m < 0 ? m + n : m
    }

    static func type(_ id: UUID?, in s: Schedule) -> ShiftType? {
        guard let id = id else { return nil }
        return s.shiftTypes.first { $0.id == id }
    }

    /// 某天某班组的班次（含单日覆盖）
    static func shiftID(date: Date, crew: Crew, in s: Schedule) -> UUID? {
        if let ov = s.overrides[key(date, crew.id)] { return ov }
        guard let ci = s.crews.firstIndex(where: { $0.id == crew.id }),
              ci < s.slots.count else { return nil }
        let row = s.slots[ci]
        guard !row.isEmpty, s.cycleLength > 0 else { return nil }
        let idx = mod(dayIndex(date, anchor: s.anchorDate), s.cycleLength)
        return row[min(idx, row.count - 1)]
    }

    static func shift(date: Date, crew: Crew, in s: Schedule) -> ShiftType? {
        type(shiftID(date: date, crew: crew, in: s), in: s)
    }

    /// 生效的上下班时间（分钟），优先取当天单独设置
    static func times(date: Date, crew: Crew?, in s: Schedule) -> (start: Int, end: Int)? {
        guard let crew = crew, let t = shift(date: date, crew: crew, in: s), !t.isRest else { return nil }
        if let ov = s.timeOverrides[key(date, crew.id)], ov.count == 2 {
            return (ov[0], ov[1])
        }
        return (t.startMinutes, t.endMinutes)
    }

    static func spanMinutes(_ start: Int, _ end: Int) -> Int {
        var d = end - start
        if d <= 0 { d += 1440 }
        return d
    }

    static func timeText(date: Date, crew: Crew?, in s: Schedule) -> String? {
        guard let t = times(date: date, crew: crew, in: s),
              let type = crew.flatMap({ shift(date: date, crew: $0, in: s) }) else { return nil }
        let sh = String(format: "%02d:%02d", t.start / 60, t.start % 60)
        let eh = String(format: "%02d:%02d", t.end / 60, t.end % 60)
        if t.end <= t.start {
            return isEndAnchored(type) ? "\(sh) – \(eh)" : "\(sh) – 次日 \(eh)"
        }
        return "\(sh) – \(eh)"
    }

    static func hoursText(date: Date, crew: Crew?, in s: Schedule) -> String? {
        guard let t = times(date: date, crew: crew, in: s) else { return nil }
        let h = Double(spanMinutes(t.start, t.end)) / 60.0
        return h == Double(Int(h)) ? "\(Int(h)) 小时" : String(format: "%.1f 小时", h)
    }

    /// 跨天班是否按“结束日”记（夜班：4日夜班 = 3日20:00 → 4日08:00）
    static func isEndAnchored(_ t: ShiftType) -> Bool {
        if let v = t.endAnchor { return v }
        return t.overnight && t.durationMinutes <= 12 * 60
    }

    /// 某天某班组的实际时间区间
    static func interval(date: Date, crew: Crew, in s: Schedule) -> (start: Date, end: Date, type: ShiftType)? {
        guard let t = shift(date: date, crew: crew, in: s), !t.isRest,
              let tm = times(date: date, crew: crew, in: s) else { return nil }
        let base = cal.startOfDay(for: date)
        let duration = TimeInterval(spanMinutes(tm.start, tm.end) * 60)

        if isEndAnchored(t) && tm.end <= tm.start {
            let end = base.addingTimeInterval(TimeInterval(tm.end * 60))
            return (end.addingTimeInterval(-duration), end, t)
        }
        let start = base.addingTimeInterval(TimeInterval(tm.start * 60))
        return (start, start.addingTimeInterval(duration), t)
    }

    /// 交接：上一班是谁（我接谁的班）、下一班是谁（谁接我的班）
    static func handover(date: Date, crew: Crew, in s: Schedule) -> (prev: Crew?, next: Crew?) {
        guard let mine = interval(date: date, crew: crew, in: s) else { return (nil, nil) }
        var prev: Crew?
        var next: Crew?
        for c in s.crews where c.id != crew.id {
            for delta in [-1, 0, 1] {
                guard let d = cal.date(byAdding: .day, value: delta, to: date),
                      let iv = interval(date: d, crew: c, in: s) else { continue }
                if abs(iv.end.timeIntervalSince(mine.start)) < 60 { prev = c }
                if abs(iv.start.timeIntervalSince(mine.end)) < 60 { next = c }
            }
        }
        return (prev, next)
    }

    /// 交接（含班次信息与对方那天的日期）
    static func handoverDetail(date: Date, crew: Crew, in s: Schedule)
        -> (prev: (crew: Crew, type: ShiftType, date: Date)?, next: (crew: Crew, type: ShiftType, date: Date)?) {
        guard let mine = interval(date: date, crew: crew, in: s) else { return (nil, nil) }
        var prev: (Crew, ShiftType, Date)?
        var next: (Crew, ShiftType, Date)?
        for c in s.crews where c.id != crew.id {
            for delta in [-1, 0, 1] {
                guard let d = cal.date(byAdding: .day, value: delta, to: date),
                      let iv = interval(date: d, crew: c, in: s) else { continue }
                if abs(iv.end.timeIntervalSince(mine.start)) < 60 { prev = (c, iv.type, d) }
                if abs(iv.start.timeIntervalSince(mine.end)) < 60 { next = (c, iv.type, d) }
            }
        }
        return (prev, next)
    }

    /// 距下次上班（天）
    static func daysToNextWork(crew: Crew, now: Date, in s: Schedule, limit: Int) -> (days: Int, date: Date, type: ShiftType)? {
        let today = cal.startOfDay(for: now)
        for i in 0...max(1, limit) {
            guard let d = cal.date(byAdding: .day, value: i, to: today),
                  let t = shift(date: d, crew: crew, in: s), !t.isRest else { continue }
            if let iv = interval(date: d, crew: crew, in: s), iv.end > now {
                return (i, d, t)
            }
        }
        return nil
    }

    /// 距下次休息（天）
    static func daysToNextRest(crew: Crew, now: Date, in s: Schedule, limit: Int) -> (days: Int, date: Date, type: ShiftType)? {
        let today = cal.startOfDay(for: now)
        for i in 0...max(1, limit) {
            guard let d = cal.date(byAdding: .day, value: i, to: today),
                  let t = shift(date: d, crew: crew, in: s), t.isRest else { continue }
            return (i, d, t)
        }
        return nil
    }

    /// 最近 N 天（含今天）的我的班次
    static func upcoming(days: Int, myCrew: Crew, in s: Schedule) -> [(date: Date, type: ShiftType?)] {
        let today = cal.startOfDay(for: Date())
        return (0..<days).compactMap { i in
            guard let d = cal.date(byAdding: .day, value: i, to: today) else { return nil }
            return (d, shift(date: d, crew: myCrew, in: s))
        }
    }
}

// MARK: - 预设排班方式

struct Preset: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var crews: Int
    var cycle: [String]      // 基准序列（按班次简称）
    var offsets: [Int]       // 各班组相位
}

enum Presets {
    static let all: [Preset] = [
        Preset(name: "四班两倒（白2夜2休4）", crews: 4,
               cycle: ["白", "白", "夜", "夜", "休", "休", "休", "休"],
               offsets: [0, 2, 4, 6]),
        Preset(name: "四班三倒（白2中2夜2休2）", crews: 4,
               cycle: ["白", "白", "中", "中", "夜", "夜", "休", "休"],
               offsets: [0, 2, 4, 6]),
        Preset(name: "三班两倒（白2夜2休2）", crews: 3,
               cycle: ["白", "白", "夜", "夜", "休", "休"],
               offsets: [0, 2, 4]),
        Preset(name: "白夜休休（2班组）", crews: 2,
               cycle: ["白", "夜", "休", "休"],
               offsets: [0, 2]),
        Preset(name: "上24休48", crews: 1,
               cycle: ["全天", "休", "休"],
               offsets: [0]),
    ]
}

// MARK: - 默认数据（按 2026 年度真实倒班表）

extension Schedule {
    static func makeDefault() -> Schedule {
        let day = ShiftType(name: "白班", short: "白", startMinutes: 8 * 60, endMinutes: 20 * 60, colorHex: "2FB27A")
        let night = ShiftType(name: "夜班", short: "夜", startMinutes: 20 * 60, endMinutes: 8 * 60, colorHex: "3D6BFF")
        let mid = ShiftType(name: "中班", short: "中", startMinutes: 16 * 60, endMinutes: 24 * 60, colorHex: "F2952B")
        let full = ShiftType(name: "全天班", short: "全天", startMinutes: 8 * 60, endMinutes: 8 * 60, colorHex: "8E5BFF")
        let rest = ShiftType(name: "休息", short: "休", startMinutes: 0, endMinutes: 0, isRest: true, colorHex: "8E8E93")

        let types = [day, night, mid, full, rest]

        let c1 = Crew(name: "一班", colorHex: "4C9BFF")
        let c2 = Crew(name: "二班", colorHex: "FF8A5B")
        let c3 = Crew(name: "三班", colorHex: "B07CFF")
        let c4 = Crew(name: "四班", colorHex: "F5C242")

        func t(_ s: String) -> UUID {
            types.first { $0.short == s }!.id
        }

        // 真实表 8 天循环（2026-01-01 为周期第 0 天）
        let rows: [[String]] = [
            ["夜", "休", "休", "白", "休", "夜", "白", "休"],
            ["白", "休", "夜", "休", "休", "白", "休", "夜"],
            ["休", "白", "休", "夜", "白", "休", "夜", "休"],
            ["休", "夜", "白", "休", "夜", "休", "休", "白"],
        ]

        var slots: [[UUID]] = []
        for r in rows { slots.append(r.map { t($0) }) }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone.current
        let anchor = cal.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? Date()

        return Schedule(shiftTypes: types,
                        crews: [c1, c2, c3, c4],
                        cycleLength: 8,
                        anchorDate: anchor,
                        slots: slots,
                        overrides: [:],
                        myCrewID: c4.id,
                        useSimple: false,
                        baseSlots: rows[0].map { t($0) })
    }

    var myCrew: Crew? {
        if let id = myCrewID, let c = crews.first(where: { $0.id == id }) { return c }
        return crews.first
    }

    var showsLeader: Bool { showLeaderNames ?? true }
    var showCountdown: Bool { countdownEnabled ?? true }
    var countdownLimit: Int { countdownMaxDays ?? 30 }

    var countdownLeftLabelText: String {
        if let v = countdownLeftLabel, !v.isEmpty { return v }
        return "距上班"
    }

    var countdownRightLabelText: String {
        if let v = countdownRightLabel, !v.isEmpty { return v }
        return "距休息"
    }

    /// 小组件要显示的班组
    var widgetCrews: [Crew] {
        if let ids = widgetCrewIDs, !ids.isEmpty {
            let picked = crews.filter { ids.contains($0.id) }
            if !picked.isEmpty { return picked }
        }
        return myCrew.map { [$0] } ?? []
    }

    /// 用「基准序列 + 相位」重新生成所有班组的序列
    mutating func rebuildFromSimple() {
        guard cycleLength > 0, !baseSlots.isEmpty else { return }
        var rows: [[UUID]] = []
        for c in crews {
            var row: [UUID] = []
            for j in 0..<cycleLength {
                let i = Engine.mod(j - c.offset, baseSlots.count)
                row.append(baseSlots[min(i, baseSlots.count - 1)])
            }
            rows.append(row)
        }
        slots = rows
        overrides = [:]
        timeOverrides = [:]
    }

    /// 应用预设
    mutating func apply(_ p: Preset) {
        // 补齐班次种类
        for s in p.cycle where !shiftTypes.contains(where: { $0.short == s }) {
            switch s {
            case "白": shiftTypes.append(ShiftType(name: "白班", short: "白", startMinutes: 8 * 60, endMinutes: 20 * 60, colorHex: "2FB27A"))
            case "夜": shiftTypes.append(ShiftType(name: "夜班", short: "夜", startMinutes: 20 * 60, endMinutes: 8 * 60, colorHex: "3D6BFF"))
            case "中": shiftTypes.append(ShiftType(name: "中班", short: "中", startMinutes: 16 * 60, endMinutes: 24 * 60, colorHex: "F2952B"))
            case "全天": shiftTypes.append(ShiftType(name: "全天班", short: "全天", startMinutes: 8 * 60, endMinutes: 8 * 60, colorHex: "8E5BFF"))
            default: shiftTypes.append(ShiftType(name: "休息", short: "休", startMinutes: 0, endMinutes: 0, isRest: true, colorHex: "8E8E93"))
            }
        }
        shiftTypes.sort { Self.rank($0.short) < Self.rank($1.short) }
        // 班组数量对齐（保留已有名称与颜色）
        let need = p.crews
        let palette = ["4C9BFF", "FF8A5B", "B07CFF", "F5C242", "48C9B0", "FF6B9A"]
        while crews.count < need {
            let n = crews.count + 1
            crews.append(Crew(name: "\(Self.cn(n))班", colorHex: palette[(n - 1) % palette.count]))
        }
        if crews.count > need { crews = Array(crews.prefix(need)) }
        for i in crews.indices {
            crews[i].offset = i < p.offsets.count ? p.offsets[i] : 0
        }
        cycleLength = p.cycle.count
        baseSlots = p.cycle.map { short in shiftTypes.first { $0.short == short }!.id }
        useSimple = true
        rebuildFromSimple()
    }

    private static func rank(_ s: String) -> Int {
        ["白": 0, "中": 1, "夜": 2, "全天": 3, "休": 4][s] ?? 5
    }

    private static func cn(_ n: Int) -> String {
        let names = ["一", "二", "三", "四", "五", "六", "七", "八"]
        return n <= names.count ? names[n - 1] : "\(n)"
    }
}

// MARK: - 本地存储（App 与小组件共享）

final class Store: ObservableObject {
    static let groupID = "group.com.example.shiftcal"
    static let storageKey = "shiftcal.schedule.v2"

    @Published var schedule: Schedule {
        didSet { save() }
    }

    init() {
        schedule = Store.load() ?? Schedule.makeDefault()
        if Store.load() == nil { save() }
    }

    static func sharedDefaults() -> UserDefaults {
        UserDefaults(suiteName: groupID) ?? UserDefaults.standard
    }

    static func load() -> Schedule? {
        guard let data = sharedDefaults().data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(Schedule.self, from: data)
    }

    static func loadFromWidget() -> Schedule? {
        if let s = load() { return s }
        if let data = UserDefaults.standard.data(forKey: storageKey) {
            return try? JSONDecoder().decode(Schedule.self, from: data)
        }
        return nil
    }

    func save() {
        guard let data = try? JSONEncoder().encode(schedule) else { return }
        Store.sharedDefaults().set(data, forKey: Store.storageKey)
        UserDefaults.standard.set(data, forKey: Store.storageKey)
    }
}

// MARK: - 颜色工具

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var v: UInt64 = 0
        Scanner(string: h).scanHexInt64(&v)
        let r, g, b: Double
        if h.count == 6 {
            r = Double((v & 0xFF0000) >> 16) / 255
            g = Double((v & 0x00FF00) >> 8) / 255
            b = Double(v & 0x0000FF) / 255
        } else {
            r = 1; g = 1; b = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}
