import WidgetKit
import SwiftUI

struct ShiftEntry: TimelineEntry {
    let date: Date
    let schedule: Schedule
    let crew: Crew?
    let today: Date
}

struct ShiftProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShiftEntry {
        let s = Schedule.makeDefault()
        return ShiftEntry(date: Date(), schedule: s, crew: s.myCrew,
                          today: Engine.cal.startOfDay(for: Date()))
    }

    func getSnapshot(in context: Context, completion: @escaping (ShiftEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShiftEntry>) -> Void) {
        let entry = makeEntry()
        let fourHours = Date().addingTimeInterval(4 * 3600)
        let tomorrow = Engine.cal.startOfDay(for: Date()).addingTimeInterval(24 * 3600 + 60)
        let next = min(fourHours, tomorrow)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func makeEntry() -> ShiftEntry {
        let s = Store.loadFromWidget() ?? Schedule.makeDefault()
        return ShiftEntry(date: Date(), schedule: s, crew: s.myCrew,
                          today: Engine.cal.startOfDay(for: Date()))
    }
}

struct ShiftCalWidget: Widget {
    let kind = "ShiftCalWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ShiftProvider()) { entry in
            WidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(hex: "E9EFF9"), Color(hex: "F4F1FA")],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
        }
        .configurationDisplayName("我的倒班")
        .description("桌面显示所选班组的今日班次，锁屏显示我的班和交接。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct WidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShiftEntry

    private var today: Date { entry.today }

    private var myType: ShiftType? {
        guard let c = entry.crew else { return nil }
        return Engine.shift(date: today, crew: c, in: entry.schedule)
    }

    private var selectedCrews: [Crew] { entry.schedule.widgetCrews }

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(inlineText)
        case .accessoryRectangular:
            rectangular
        case .systemMedium:
            medium
        default:
            small
        }
    }

    private var inlineText: String {
        guard let t = myType, !t.isRest else { return "今天休息" }
        return "\(t.short) \(Engine.timeText(date: today, crew: entry.crew, in: entry.schedule) ?? "")"
    }

    // MARK: 锁屏

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(Color(hex: entry.crew?.colorHex ?? "999999")).frame(width: 7, height: 7)
                Text(entry.crew?.name ?? "未设置")
                    .font(.system(size: 12, weight: .semibold))
                if let l = entry.crew?.leaderName, !l.isEmpty {
                    Text("班长 " + l).font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Text(myType?.name ?? "休息")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: myType?.colorHex ?? "8E8E93"))
            if myType?.isRest == false {
                Text(Engine.timeText(date: today, crew: entry.crew, in: entry.schedule) ?? "")
                    .font(.system(size: 12, weight: .medium))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 小号

    private var small: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("今日")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(FmtLike.monthDay(today))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            ForEach(Array(selectedCrews.prefix(3).enumerated()), id: \.element.id) { _, c in
                crewRow(c, compact: true)
            }

            if selectedCrews.count > 3 {
                Text("还有 \(selectedCrews.count - 3) 个班组，用中号组件看全部")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 中号

    private var medium: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("今日各班")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(FmtLike.monthDay(today) + " " + FmtLike.weekday(today))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }

            VStack(spacing: 5) {
                ForEach(Array(selectedCrews.prefix(4).enumerated()), id: \.element.id) { _, c in
                    crewRow(c, compact: false)
                }
            }

            Spacer(minLength: 0)

            let ho = entry.crew.map { Engine.handoverDetail(date: today, crew: $0, in: entry.schedule) }
            if let p = ho?.prev, let n = ho?.next {
                HStack(spacing: 4) {
                    Text("我的交接").font(.system(size: 10)).foregroundStyle(.secondary)
                    Text("接 \(p.crew.name)").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color(hex: p.crew.colorHex))
                    Text("· 交给 \(n.crew.name)").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color(hex: n.crew.colorHex))
                    Spacer()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func crewRow(_ c: Crew, compact: Bool) -> some View {
        let t = Engine.shift(date: today, crew: c, in: entry.schedule)
        let color = t.map { Color(hex: $0.colorHex) } ?? Color.gray
        let time = Engine.timeText(date: today, crew: c, in: entry.schedule) ?? ""

        return HStack(spacing: 6) {
            Circle().fill(Color(hex: c.colorHex)).frame(width: 6, height: 6)
            Text(c.name)
                .font(.system(size: compact ? 11 : 12, weight: .semibold))
                .frame(width: compact ? 34 : 46, alignment: .leading)

            Text(t?.short ?? "休")
                .font(.system(size: compact ? 10 : 11, weight: .bold))
                .foregroundStyle(color)
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(color.opacity(0.14), in: Capsule())

            Text(t?.isRest == true ? "休息" : time)
                .font(.system(size: compact ? 9 : 10))
                .foregroundStyle(.secondary)

            Spacer(minLength: 0)

            if !compact, let l = c.leaderName, !l.isEmpty {
                Text(l)
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

enum FmtLike {
    static func monthDay(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f.string(from: d)
    }

    static func weekday(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEE"
        return f.string(from: d)
    }
}

@main
struct ShiftCalWidgetBundle: WidgetBundle {
    var body: some Widget {
        ShiftCalWidget()
    }
}
