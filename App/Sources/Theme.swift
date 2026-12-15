import SwiftUI

// 世界観：昼の雪の校庭を斜め上から。白い雪にうすい青の影、こちらは赤のニット帽、相手は青のニット帽。
// 旗は木の棒に黄色の布。見出しは運動会の横断幕のような、細めで太い斜体。
// 12/14 夜の群青と灯・12/13 氷の卓と土鍋と違う、明るい昼の白と空色。
enum Theme {
    // 雪 5 段（紙にあたる地 → 影）
    static let snow = Color(hex: 0xF7FAFD)
    static let snowLit = Color(hex: 0xFFFFFF)
    static let snowShade = Color(hex: 0xE3EDF6)
    static let snowShadow = Color(hex: 0xC4D7EA)
    static let snowDeep = Color(hex: 0x9DB8D4)

    // 空 3 段
    static let sky = Color(hex: 0xA9D4F2)
    static let skySoft = Color(hex: 0xDDEFFB)
    static let skyDeep = Color(hex: 0x3F7DB5)

    // 文字（紺の墨）
    static let ink = Color(hex: 0x1E3350)
    static let inkSoft = Color(hex: 0x4A5F7A)

    // こちら：赤の帽子 4 段
    static let red = Color(hex: 0xD8443A)
    static let redDeep = Color(hex: 0xA42D27)
    static let redSoft = Color(hex: 0xF6C9C2)
    static let redPaper = Color(hex: 0xFDF0EE)

    // 相手：青の帽子 4 段
    static let blue = Color(hex: 0x3566C6)
    static let blueDeep = Color(hex: 0x23478F)
    static let blueSoft = Color(hex: 0xC3D3F2)
    static let bluePaper = Color(hex: 0xEEF3FC)

    // 旗と木
    static let flag = Color(hex: 0xF3C12F)
    static let flagDeep = Color(hex: 0xC8951A)
    static let wood = Color(hex: 0x9A6A3D)
    static let woodDeep = Color(hex: 0x6E4826)

    /// 旗が狙われている（いちばん大事な警告）
    static let danger = Color(hex: 0xEE6A1F)
    static let skin = Color(hex: 0xF6D3B5)

    /// 帽子の色（Pro で 4 色）
    static func hat(_ h: HatColor) -> (main: Color, deep: Color) {
        switch h {
        case .red: (red, redDeep)
        case .green: (Color(hex: 0x2F9A6A), Color(hex: 0x1E6B49))
        case .orange: (Color(hex: 0xE98A22), Color(hex: 0xB3640F))
        case .purple: (Color(hex: 0x8A55C4), Color(hex: 0x5F3592))
        }
    }

    // 書体：横断幕（太い細め斜体）と本文
    static func banner(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .default).width(.condensed).italic()
    }
    static func label(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
    static func number(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .default).width(.condensed).monospacedDigit()
    }

    // 角丸 3 段・余白 4 段
    static let radiusS: CGFloat = 6
    static let radiusM: CGFloat = 12
    static let radiusL: CGFloat = 20
    static let gapS: CGFloat = 6
    static let gapM: CGFloat = 12
    static let gapL: CGFloat = 18
    static let gapXL: CGFloat = 26

    /// 地：上は空、下は雪の校庭
    static func background() -> some View {
        LinearGradient(colors: [skySoft, snow, snowShade], startPoint: .top, endPoint: .bottom)
    }
}

/// 雪のかたまりの影（斜め上からの光。影は右下にうすい青）
struct SnowShadow: ViewModifier {
    var lifted = false
    func body(content: Content) -> some View {
        content.shadow(color: Theme.snowDeep.opacity(lifted ? 0.45 : 0.3), radius: lifted ? 6 : 2, x: 2, y: lifted ? 5 : 2)
    }
}

extension View {
    func snowShadow(lifted: Bool = false) -> some View { modifier(SnowShadow(lifted: lifted)) }
}

/// 雪のかたまりの札（角が丸く、下にうすい影の縁）
struct SnowSlab: ViewModifier {
    var fill: Color = Theme.snowLit
    var radius: CGFloat = Theme.radiusM
    func body(content: Content) -> some View {
        // 手前に札の色、その後ろに 3pt 下げた影（background は後に付けたものほど奥）
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
            )
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.snowShadow)
                    .offset(y: 3)
            )
    }
}

extension View {
    func snowSlab(_ fill: Color = Theme.snowLit, radius: CGFloat = Theme.radiusM) -> some View {
        modifier(SnowSlab(fill: fill, radius: radius))
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}
