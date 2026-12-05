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
        // 4 小时后或次日 0 点刷新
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
        .description("在桌面或锁屏直接看到今天上什么班、几点上下班，以及交接班组。")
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

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(Color(hex: entry.crew?.colorHex ?? "999999")).frame(width: 7, height: 7)
                Text(entry.crew?.name ?? "未设置")
                    .font(.system(size: 12, weight: .semibold))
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

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(Color(hex: entry.crew?.colorHex ?? "999999")).frame(width: 6, height: 6)
                Text(entry.crew?.name ?? "未设置").font(.system(size: 11, weight: .semibold))
                Spacer()
            }
            Spacer(minLength: 0)
            Text(myType?.name ?? "休息")
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: myType?.colorHex ?? "8E8E93"))
            if myType?.isRest == false {
                Text(Engine.timeText(date: today, crew: entry.crew, in: entry.schedule) ?? "")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            } else {
                Text(FmtLike.monthDay(today)).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let next = nextRow() {
                HStack(spacing: 4) {
                    Text("明天").font(.system(size: 10)).foregroundStyle(.secondary)
                    Text(next.0).font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color(hex: next.1))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(Color(hex: entry.crew?.colorHex ?? "999999")).frame(width: 7, height: 7)
                Text(entry.crew?.name ?? "未设置").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(FmtLike.monthDay(today) + " " + FmtLike.weekday(today))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(myType?.name ?? "休息")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: myType?.colorHex ?? "8E8E93"))
                if myType?.isRest == false {
                    Text(Engine.timeText(date: today, crew: entry.crew, in: entry.schedule) ?? "")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Divider()
            ForEach(Array(upcoming().enumerated()), id: \.offset) { idx, row in
                HStack(spacing: 6) {
                    Text(idx == 0 ? "明天" : FmtLike.weekday(row.0))
                        .font(.system(size: 10)).foregroundStyle(.secondary).frame(width: 26, alignment: .leading)
                    Text(row.1).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: row.2))
                    Text(row.3).font(.system(size: 10)).foregroundStyle(.secondary)
                    Spacer()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func nextRow() -> (String, String)? {
        guard let c = entry.crew else { return nil }
        for i in 1...5 {
            guard let d = Engine.cal.date(byAdding: .day, value: i, to: today),
                  let t = Engine.shift(date: d, crew: c, in: entry.schedule) else { continue }
            return (t.isRest ? "休" : t.short, t.colorHex)
        }
        return nil
    }

    private func upcoming() -> [(Date, String, String, String)] {
        guard let c = entry.crew else { return [] }
        var out: [(Date, String, String, String)] = []
        for i in 1...3 {
            guard let d = Engine.cal.date(byAdding: .day, value: i, to: today),
                  let t = Engine.shift(date: d, crew: c, in: entry.schedule) else { continue }
            out.append((d, t.isRest ? "休息" : t.name, t.colorHex, t.isRest ? "" : t.timeText))
        }
        return out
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
