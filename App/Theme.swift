import SwiftUI

// MARK: - 玻璃质感

struct ScreenBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "E9EFF9"), Color(hex: "F7F8FC"), Color(hex: "EFEAF7")],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color(hex: "8FB8FF").opacity(0.26))
                .frame(width: 320, height: 320).blur(radius: 90).offset(x: -130, y: -280)
            Circle().fill(Color(hex: "C9A9FF").opacity(0.18))
                .frame(width: 300, height: 300).blur(radius: 90).offset(x: 150, y: 260)
        }
        .ignoresSafeArea()
    }
}

struct GlassCard: ViewModifier {
    var radius: CGFloat = 24
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .fill(LinearGradient(colors: [Color.white.opacity(0.42), Color.white.opacity(0.10)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.85), Color.white.opacity(0.12)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing),
                                          lineWidth: 1)
                    }
                    .shadow(color: Color(hex: "26304A").opacity(0.10), radius: 22, y: 12)
            }
    }
}

extension View {
    func glassCard(radius: CGFloat = 24, padding: CGFloat = 18) -> some View {
        modifier(GlassCard(radius: radius, padding: padding))
    }
}

// MARK: - 小组件样式

struct ShiftChip: View {
    let type: ShiftType?
    var size: CGFloat = 13

    private var color: Color { type.map { Color(hex: $0.colorHex) } ?? Color.gray }

    var body: some View {
        Text(type?.short ?? "休")
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, size * 0.72)
            .padding(.vertical, size * 0.34)
            .background(color.opacity(0.14), in: Capsule())
    }
}

// MARK: - 格式化

enum Fmt {
    static let monthDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()

    static let weekday: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEE"
        return f
    }()

    static let monthTitle: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f
    }()

    static func time(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    /// 距某个时间还有多久
    static func remaining(to date: Date) -> String {
        let sec = max(0, date.timeIntervalSinceNow)
        let h = Int(sec) / 3600
        let m = (Int(sec) % 3600) / 60
        if h > 24 { return "\(h / 24) 天 \(h % 24) 小时" }
        if h > 0 { return "\(h) 小时 \(m) 分" }
        return "\(m) 分"
    }
}
