import SwiftUI

public extension AccentTheme {
    var color: Color {
        switch self {
        case .ocean: return Color(red: 0.08, green: 0.65, blue: 0.96)
        case .emerald: return Color(red: 0.10, green: 0.78, blue: 0.56)
        case .amber: return Color(red: 0.96, green: 0.64, blue: 0.14)
        case .indigo: return Color(red: 0.44, green: 0.45, blue: 0.96)
        case .system: return .accentColor
        }
    }
}

public extension AppAppearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

public enum NewNetTheme {
    public static func cardBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.09, green: 0.10, blue: 0.13).opacity(0.92)
            : Color(.secondarySystemGroupedBackground)
    }

    public static func cardBorder(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.06)
    }

    public static func screenBackground(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.04, green: 0.05, blue: 0.07)
            : Color(.systemGroupedBackground)
    }

    public static func gradeColor(_ grade: BufferbloatGrade) -> Color {
        switch grade {
        case .aPlus, .a: return .green
        case .b: return .mint
        case .c: return .orange
        case .d, .f: return .red
        case .unknown: return .secondary
        }
    }

    public static func statusColor(_ status: HijackStatus) -> Color {
        switch status {
        case .clean: return .green
        case .differentIPs: return .orange
        case .intercepted: return .red
        case .unavailable: return .secondary
        }
    }

    public static func captiveColor(_ state: CaptivePortalState) -> Color {
        switch state {
        case .open: return .green
        case .captive: return .orange
        case .offline: return .red
        case .unknown: return .secondary
        }
    }
}

public struct GlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    public var cornerRadius: CGFloat = 20
    public var padding: CGFloat = 16

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(NewNetTheme.cardBackground(for: colorScheme))
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(NewNetTheme.cardBorder(for: colorScheme), lineWidth: 1)
                    }
            }
    }
}

public extension View {
    func glassCard(cornerRadius: CGFloat = 20, padding: CGFloat = 16) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, padding: padding))
    }
}

public struct StatusPill: View {
    public let text: String
    public let systemImage: String?
    public let color: Color

    public init(_ text: String, systemImage: String? = nil, color: Color) {
        self.text = text
        self.systemImage = systemImage
        self.color = color
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(color)
        .background(color.opacity(0.14), in: Capsule())
    }
}

public struct MetricTile: View {
    public let title: String
    public let value: String
    public var subtitle: String? = nil
    public var tint: Color = .primary

    public init(title: String, value: String, subtitle: String? = nil, tint: Color = .primary) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.tint = tint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

public struct SectionHeaderRow: View {
    public let title: String
    public let systemImage: String
    public var trailing: AnyView? = nil

    public init(title: String, systemImage: String, trailing: AnyView? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.trailing = trailing
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tint)
            Text(title)
                .font(.headline)
            Spacer()
            if let trailing {
                trailing
            }
        }
    }
}
