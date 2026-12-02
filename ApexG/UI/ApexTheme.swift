import SwiftUI
import UIKit

public enum ApexLayout {
    public static let gridGap: CGFloat = 12
    public static let cardPadding: CGFloat = 14
    public static let cardRadius: CGFloat = 20
    public static let iconSlotWidth: CGFloat = 14
}

public enum ApexPalette {
    public static let oledBlack = Color.black
    public static let cardFillTop = Color(red: 0.055, green: 0.068, blue: 0.095)
    public static let cardFillBottom = Color(red: 0.025, green: 0.032, blue: 0.045)
    public static let warning = Color(red: 1.00, green: 0.62, blue: 0.04)
    public static let danger = Color(red: 1.00, green: 0.23, blue: 0.20)
    public static let brakeRed = Color(red: 1.00, green: 0.28, blue: 0.24)
    public static let lateralBlue = Color(red: 0.24, green: 0.74, blue: 1.00)
    public static let pbGold = Color(red: 1.00, green: 0.80, blue: 0.24)

    public static func accent(for theme: ApexColorTheme) -> Color {
        switch theme {
        case .trackGreen: return Color(red: 0.118, green: 0.910, blue: 0.541) // #1EE88A
        case .bmwAmber: return Color(red: 1.00, green: 0.584, blue: 0.00)   // #FF9500
        case .crimson: return Color(red: 1.00, green: 0.231, blue: 0.188)   // #FF3B30
        case .iceWhite: return Color(red: 0.902, green: 0.941, blue: 1.00)  // #E6F0FF
        }
    }

    public static func glow(for theme: ApexColorTheme) -> Color {
        accent(for: theme).opacity(0.32)
    }

    public static func subtleFill(for theme: ApexColorTheme) -> Color {
        accent(for: theme).opacity(0.12)
    }
}

public struct ApexInstrumentCardModifier: ViewModifier {
    var highlightBorder: Color? = nil

    public func body(content: Content) -> some View {
        let topRim = highlightBorder?.opacity(0.65) ?? Color.white.opacity(0.18)
        let bottomRim = highlightBorder?.opacity(0.14) ?? Color.white.opacity(0.03)

        content
            .padding(ApexLayout.cardPadding)
            .background(
                RoundedRectangle(cornerRadius: ApexLayout.cardRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [ApexPalette.cardFillTop, ApexPalette.cardFillBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: ApexLayout.cardRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [topRim, bottomRim], startPoint: .top, endPoint: .bottom),
                        lineWidth: highlightBorder != nil ? 1.1 : 0.65
                    )
            )
            .shadow(color: (highlightBorder ?? .clear).opacity(0.16), radius: 14, x: 0, y: 4)
    }
}

public extension View {
    func apexCard(highlightBorder: Color? = nil) -> some View {
        modifier(ApexInstrumentCardModifier(highlightBorder: highlightBorder))
    }
}

public struct ApexCardHeader<Trailing: View>: View {
    public let icon: String
    public let title: String
    public let accent: Color
    @ViewBuilder public let trailing: () -> Trailing

    public init(
        icon: String,
        title: String,
        accent: Color = .secondary,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.icon = icon
        self.title = title
        self.accent = accent
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: ApexLayout.iconSlotWidth, height: 14, alignment: .center)
            Text(title)
                .font(.system(size: 11.5, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 6)
            trailing().layoutPriority(1)
        }
        .frame(minHeight: 18)
    }
}

public extension ApexCardHeader where Trailing == EmptyView {
    init(icon: String, title: String, accent: Color = .secondary) {
        self.init(icon: icon, title: title, accent: accent) {
            EmptyView()
        }
    }
}

public struct ApexStatusPill: View {
    public let text: String
    public let tint: Color
    public let dotColor: Color?
    public let icon: String?

    public init(_ text: String, tint: Color = .secondary, dotColor: Color? = nil, icon: String? = nil) {
        self.text = text
        self.tint = tint
        self.dotColor = dotColor
        self.icon = icon
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let dotColor {
                Circle().fill(dotColor).frame(width: 5.5, height: 5.5)
            }
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .bold))
            }
            Text(text)
                .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(tint.opacity(0.14), in: Capsule())
        .overlay(
            Capsule().strokeBorder(tint.opacity(0.25), lineWidth: 0.5)
        )
    }
}

public struct ApexSegmentedControl<Item: Hashable & Identifiable>: View {
    public let items: [Item]
    @Binding public var selection: Item
    public let accent: Color
    public let titleProvider: (Item) -> String

    @Namespace private var pillNS

    public init(
        items: [Item],
        selection: Binding<Item>,
        accent: Color,
        titleProvider: @escaping (Item) -> String
    ) {
        self.items = items
        self._selection = selection
        self.accent = accent
        self.titleProvider = titleProvider
    }

    public var body: some View {
        HStack(spacing: 3) {
            ForEach(items) { item in
                let isSelected = item == selection
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy(duration: 0.22)) {
                        selection = item
                    }
                } label: {
                    Text(titleProvider(item))
                        .font(.system(size: 11.5, weight: isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? Color.black : Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(accent)
                                    .shadow(color: accent.opacity(0.28), radius: 6, x: 0, y: 1)
                                    .matchedGeometryEffect(id: "apexSegPill", in: pillNS)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .frame(height: 34)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                )
        )
    }
}
