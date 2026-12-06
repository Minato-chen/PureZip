import AppKit
import SwiftUI
import Combine
import ArchiveCore
import ArchiveEngines


// MARK: - Native macOS Settings Building Blocks

struct NativeSettingsGroup<Trailing: View, Content: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    init(title: String, @ViewBuilder content: @escaping () -> Content) where Trailing == EmptyView {
        self.title = title
        self.trailing = { EmptyView() }
        self.content = content
    }

    init(title: String, @ViewBuilder trailing: @escaping () -> Trailing, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.primary)
                Spacer()
                trailing()
            }
            .padding(.horizontal, 4)

            content()
        }
    }
}

struct NativeSettingsCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(colorScheme == .dark ? Color(white: 0.16) : Color(white: 0.965))
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color(NSColor.separatorColor).opacity(colorScheme == .dark ? 0.45 : 0.35), lineWidth: 0.5)
        )
    }
}

struct NativeSettingsRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

struct NativeSettingsNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
    }
}

// MARK: - Brand Logo Views (Preserved Public API)

public struct PureZipLogoSymbolView: View {
    public let size: CGFloat

    public init(size: CGFloat = 28) {
        self.size = size
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let s = min(canvasSize.width, canvasSize.height)
            let scale = s / 824.0
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: (x - 100) * scale, y: (y - 100) * scale)
            }
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: (x - 100) * scale, y: (y - 100) * scale, width: w * scale, height: h * scale)
            }

            // 1. Apple Minimalist Blue squircle base (C-3)
            let base = Path(roundedRect: CGRect(x: 0, y: 0, width: s, height: s), cornerRadius: s * 0.228, style: .continuous)
            context.fill(
                base,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.133, green: 0.545, blue: 1.000),
                        Color(red: 0.000, green: 0.361, blue: 0.902)
                    ]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: s * 0.3, y: s)
                )
            )
            context.stroke(
                Path(roundedRect: CGRect(x: 0.5, y: 0.5, width: max(0, s - 1), height: max(0, s - 1)), cornerRadius: max(0, s * 0.228 - 0.5), style: .continuous),
                with: .color(Color.white.opacity(0.22)),
                lineWidth: 0.8
            )

            // 2. Crisp inner rounded square with clean Z cutout (even-odd)
            var badge = Path()
            badge.addRoundedRect(in: rect(256, 256, 512, 512), cornerSize: CGSize(width: 70 * scale, height: 70 * scale), style: .continuous)

            badge.move(to: pt(378, 364))
            badge.addCurve(to: pt(336, 406), control1: pt(354, 364), control2: pt(336, 382))
            badge.addCurve(to: pt(378, 448), control1: pt(336, 430), control2: pt(354, 448))
            badge.addLine(to: pt(544, 448))
            badge.addLine(to: pt(348, 614))
            badge.addCurve(to: pt(346, 668), control1: pt(332, 628), control2: pt(332, 652))
            badge.addCurve(to: pt(380, 682), control1: pt(355, 678), control2: pt(367, 682))
            badge.addLine(to: pt(646, 682))
            badge.addCurve(to: pt(688, 640), control1: pt(670, 682), control2: pt(688, 664))
            badge.addCurve(to: pt(646, 598), control1: pt(688, 616), control2: pt(670, 598))
            badge.addLine(to: pt(480, 598))
            badge.addLine(to: pt(676, 432))
            badge.addCurve(to: pt(678, 378), control1: pt(692, 418), control2: pt(692, 394))
            badge.addCurve(to: pt(644, 364), control1: pt(669, 368), control2: pt(657, 364))
            badge.closeSubpath()

            context.fill(
                badge,
                with: .linearGradient(
                    Gradient(colors: [
                        Color.white,
                        Color(red: 0.902, green: 0.933, blue: 0.980)
                    ]),
                    startPoint: pt(512, 256),
                    endPoint: pt(512, 768)
                ),
                style: FillStyle(eoFill: true)
            )
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.18), radius: size * 0.08, x: 0, y: size * 0.04)
    }
}

public struct PureZipBrandBadgeView: View {
    public let sublabel: String
    public let logoSize: CGFloat

    public init(_ sublabel: String, logoSize: CGFloat = 28) {
        self.sublabel = sublabel
        self.logoSize = logoSize
    }

    public var body: some View {
        HStack(spacing: 7) {
            PureZipLogoSymbolView(size: logoSize)

            VStack(alignment: .leading, spacing: 0) {
                Text("Pure")
                    .font(.system(size: logoSize * 0.44, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(sublabel)
                    .font(.system(size: logoSize * 0.35, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(height: logoSize, alignment: .center)
        }
    }
}
