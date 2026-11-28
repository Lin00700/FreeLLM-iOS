import SwiftUI
import UIKit

/// 水墨配色：宣纸浅色 / 墨夜深色，两套都由系统外观自动切换。
enum Ink {
    static func dyn(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(UIColor { trait in
            trait.userInterfaceStyle == .dark ? dark : light
        })
    }

    static let paper = dyn(UIColor(red: 0.965, green: 0.953, blue: 0.925, alpha: 1),
                           UIColor(red: 0.071, green: 0.078, blue: 0.102, alpha: 1))
    static let paperDeep = dyn(UIColor(red: 0.925, green: 0.906, blue: 0.855, alpha: 1),
                               UIColor(red: 0.043, green: 0.047, blue: 0.063, alpha: 1))
    static let surface = dyn(UIColor(red: 1.0, green: 0.996, blue: 0.976, alpha: 1),
                             UIColor(red: 0.106, green: 0.122, blue: 0.153, alpha: 1))
    static let surfaceRaised = dyn(UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1),
                                   UIColor(red: 0.137, green: 0.157, blue: 0.196, alpha: 1))
    static let ink = dyn(UIColor(red: 0.118, green: 0.125, blue: 0.133, alpha: 1),
                         UIColor(red: 0.929, green: 0.902, blue: 0.847, alpha: 1))
    static let inkSoft = dyn(UIColor(red: 0.322, green: 0.337, blue: 0.349, alpha: 1),
                             UIColor(red: 0.722, green: 0.706, blue: 0.667, alpha: 1))
    static let inkFaint = dyn(UIColor(red: 0.482, green: 0.490, blue: 0.494, alpha: 1),
                              UIColor(red: 0.545, green: 0.541, blue: 0.522, alpha: 1))
    static let indigo = dyn(UIColor(red: 0.231, green: 0.357, blue: 0.427, alpha: 1),
                            UIColor(red: 0.561, green: 0.698, blue: 0.776, alpha: 1))
    static let cinnabar = dyn(UIColor(red: 0.722, green: 0.231, blue: 0.165, alpha: 1),
                              UIColor(red: 0.878, green: 0.408, blue: 0.310, alpha: 1))
    static let moss = dyn(UIColor(red: 0.353, green: 0.463, blue: 0.376, alpha: 1),
                          UIColor(red: 0.608, green: 0.718, blue: 0.624, alpha: 1))
    static let gold = dyn(UIColor(red: 0.702, green: 0.588, blue: 0.373, alpha: 1),
                          UIColor(red: 0.847, green: 0.737, blue: 0.525, alpha: 1))
    static let hairline = dyn(UIColor(red: 0.118, green: 0.125, blue: 0.133, alpha: 0.09),
                              UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.12))

    static func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

enum ThemeMode: String, CaseIterable, Identifiable {
    case system
    case paper
    case night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .paper: return "宣纸"
        case .night: return "墨夜"
        }
    }

    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .paper: return "sun.max"
        case .night: return "moon"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .paper: return .light
        case .night: return .dark
        }
    }
}

/// 宣纸底：暖白（或墨夜）加上几团淡淡的墨晕。
struct PaperBackground: View {
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Ink.paper
                LinearGradient(
                    colors: [Ink.surface.opacity(0.55), Ink.paperDeep.opacity(0.75)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Circle()
                    .fill(Ink.indigo.opacity(0.10))
                    .frame(width: geometry.size.width * 0.95, height: geometry.size.width * 0.95)
                    .blur(radius: 80)
                    .offset(x: -geometry.size.width * 0.24, y: -geometry.size.height * 0.26)
                Circle()
                    .fill(Ink.ink.opacity(0.06))
                    .frame(width: geometry.size.width * 0.8, height: geometry.size.width * 0.8)
                    .blur(radius: 70)
                    .offset(x: geometry.size.width * 0.34, y: geometry.size.height * 0.36)
            }
        }
        .ignoresSafeArea()
    }
}

/// 朱砂印章。
struct InkSeal: View {
    var text: String
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                .fill(Ink.cinnabar)
            RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                .stroke(Ink.cinnabar.opacity(0.4), lineWidth: 1.2)
                .padding(-3)
            Text(text)
                .font(Ink.serif(size * 0.46, .semibold))
                .foregroundColor(Color(red: 0.98, green: 0.95, blue: 0.90))
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(-3))
        .shadow(color: Ink.cinnabar.opacity(0.25), radius: 5, x: 0, y: 2)
    }
}

/// 纸卡片。
struct InkCard<Content: View>: View {
    var padding: CGFloat
    var cornerRadius: CGFloat
    let content: () -> Content

    init(padding: CGFloat = 16, cornerRadius: CGFloat = 18, @ViewBuilder content: @escaping () -> Content) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.content = content
    }

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Ink.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Ink.hairline, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 12, x: 0, y: 6)
    }
}

/// 小标签。
struct InkTag: View {
    var text: String
    var tint: Color = Ink.indigo
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.3)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(filled ? 0.22 : 0.12)))
            .foregroundColor(tint)
    }
}

/// 描边输入框。
struct InkFieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Ink.surfaceRaised.opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Ink.hairline, lineWidth: 1)
            )
    }
}

extension View {
    func inkField() -> some View { modifier(InkFieldStyle()) }
}

/// 主按钮：朱砂。
struct InkPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(Color(red: 0.98, green: 0.95, blue: 0.90))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Ink.cinnabar.opacity(configuration.isPressed ? 0.82 : 1))
            )
            .shadow(color: Ink.cinnabar.opacity(0.24), radius: 8, x: 0, y: 4)
    }
}

/// 次要按钮：墨色描边。
struct InkGhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(Ink.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Ink.surfaceRaised.opacity(configuration.isPressed ? 0.55 : 0.85))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Ink.hairline, lineWidth: 1)
            )
    }
}

/// 页面标题。
struct InkHeader: View {
    var title: String
    var subtitle: String?
    var seal: String

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Ink.serif(26, .semibold))
                    .foregroundColor(Ink.ink)
                if let subtitle = subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(Ink.inkFaint)
                }
            }
            Spacer(minLength: 8)
            InkSeal(text: seal, size: 40)
        }
    }
}

/// 顶部临时提示。
struct InkToast: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(Color(red: 0.98, green: 0.95, blue: 0.90))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Ink.ink.opacity(0.92)))
            .shadow(color: Color.black.opacity(0.2), radius: 10, x: 0, y: 4)
    }
}

/// 小节标题。
struct InkSectionLabel: View {
    var text: String
    var tint: Color = Ink.inkFaint

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .tracking(1.2)
            .foregroundColor(tint)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 空状态。
struct InkEmptyMark: View {
    var symbol: String = "square.stack.3d.up"
    var text: String

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Ink.indigo.opacity(0.08))
                    .frame(width: 150, height: 150)
                    .blur(radius: 20)
                Image(systemName: symbol)
                    .font(.system(size: 46, weight: .light))
                    .foregroundColor(Ink.ink.opacity(0.55))
                Circle()
                    .fill(Ink.cinnabar)
                    .frame(width: 9, height: 9)
                    .offset(x: 46, y: 38)
            }
            Text(text)
                .font(.system(size: 14))
                .foregroundColor(Ink.inkFaint)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
        }
    }
}
