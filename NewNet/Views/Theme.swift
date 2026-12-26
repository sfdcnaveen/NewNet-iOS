import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Unified Layout Tokens (Single 4 pt Base Scale)

public enum NewNetLayout {
    public enum Spacing {
        /// 4 pt — tight inline icon-to-label, label-to-value micro gap
        public static let xxs: CGFloat = 4
        /// 8 pt — grid gutter, compact element spacing
        public static let xs: CGFloat = 8
        /// 12 pt — internal section rhythm, vertical scroll padding, HIG bezeled control clearance
        public static let sm: CGFloat = 12
        /// 16 pt — compact horizontal screen margin, standard card inner padding, card-to-card gap
        public static let md: CGFloat = 16
        /// 20 pt — hero card inner padding, major intra-card spacing
        public static let lg: CGFloat = 20
        /// 24 pt — regular-width horizontal screen margin, HIG bezel-less control clearance
        public static let xl: CGFloat = 24
    }

    public enum Radius {
        /// 4 pt — thin inline comparison/progress bars
        public static let bar: CGFloat = 4
        /// 12 pt — subtle inner controls where needed
        public static let inner: CGFloat = 12
        /// 16 pt — native iOS inset grouped card radius
        public static let card: CGFloat = 16
        /// 20 pt — primary hero card
        public static let hero: CGFloat = 20
    }

    public enum HitTarget {
        /// 44 pt — Apple HIG default & recommended minimum touch target on iOS/iPadOS
        public static let minimum: CGFloat = 44
    }

    public enum Width {
        /// Maximum width for focused single-column content on regular width (iPad)
        public static let readableMax: CGFloat = 680
        /// Maximum width for paired two-column card grids on regular width (iPad)
        public static let twoColumnMax: CGFloat = 1040
    }

    public static func horizontalPadding(for sizeClass: UserInterfaceSizeClass?) -> CGFloat {
        sizeClass == .regular ? Spacing.xl : Spacing.md
    }
}

// MARK: - Native System Colors (Monochrome Hierarchy + Single App Tint)

public extension AccentTheme {
    /// Native Apple system colors rather than custom neon palettes.
    var color: Color {
        switch self {
        case .red, .system:
            return Color.red
        case .emerald:
            return Color.green
        case .amber:
            return Color.orange
        case .indigo:
            return Color.indigo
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

    #if canImport(UIKit)
    var userInterfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .dark: return .dark
        case .light: return .light
        }
    }
    #endif
}

public enum NewNetTheme {
    // MARK: Semantic System Surfaces (Pure Native Inset Grouped Look — No Card Borders)

    public static var screenBackground: Color {
        #if canImport(UIKit)
        Color(.systemGroupedBackground)
        #else
        Color.gray.opacity(0.1)
        #endif
    }

    public static var cardBackground: Color {
        #if canImport(UIKit)
        Color(.secondarySystemGroupedBackground)
        #else
        Color.white
        #endif
    }

    public static var separator: Color {
        #if canImport(UIKit)
        Color(.separator)
        #else
        Color.primary.opacity(0.12)
        #endif
    }

    // MARK: Restrained Semantic Status Tint (Icons & Critical States Only — Never Badge Fills)

    public static func gradeColor(_ grade: BufferbloatGrade) -> Color {
        switch grade {
        case .aPlus, .a, .b, .unknown:
            return .secondary
        case .c:
            return .orange
        case .d, .f:
            return .red
        }
    }

    public static func gradeIcon(_ grade: BufferbloatGrade) -> String {
        switch grade {
        case .aPlus, .a: return "checkmark.circle"
        case .b: return "gauge.with.dots.needle.33percent"
        case .c: return "exclamationmark.triangle"
        case .d, .f: return "xmark.octagon"
        case .unknown: return "minus.circle"
        }
    }

    public static func statusColor(_ status: HijackStatus) -> Color {
        switch status {
        case .clean, .unavailable: return .secondary
        case .differentIPs: return .orange
        case .intercepted: return .red
        }
    }

    public static func statusIcon(_ status: HijackStatus) -> String {
        switch status {
        case .clean: return "checkmark.shield"
        case .differentIPs: return "exclamationmark.triangle"
        case .intercepted: return "xmark.shield"
        case .unavailable: return "questionmark.circle"
        }
    }

    public static func captiveColor(_ state: CaptivePortalState) -> Color {
        switch state {
        case .open, .unknown: return .secondary
        case .captive: return .orange
        case .offline: return .red
        }
    }

    public static func captiveIcon(_ state: CaptivePortalState) -> String {
        switch state {
        case .open: return "checkmark.shield"
        case .captive: return "exclamationmark.shield"
        case .offline: return "wifi.slash"
        case .unknown: return "questionmark.circle"
        }
    }

    public static func httpStatusColor(_ statusCode: Int) -> Color {
        if (200..<300).contains(statusCode) { return .secondary }
        if (300..<400).contains(statusCode) { return .primary }
        return .orange
    }
}

// MARK: - Native Inset Grouped Card Surface (No Borders, No Fake Glass)

public struct CardSurfaceModifier: ViewModifier {
    public var cornerRadius: CGFloat = NewNetLayout.Radius.card
    public var padding: CGFloat = NewNetLayout.Spacing.md

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(NewNetTheme.cardBackground)
            )
    }
}

public extension View {
    func surfaceCard(
        cornerRadius: CGFloat = NewNetLayout.Radius.card,
        padding: CGFloat = NewNetLayout.Spacing.md
    ) -> some View {
        modifier(CardSurfaceModifier(cornerRadius: cornerRadius, padding: padding))
    }
}

// MARK: - Native Shared Components (Zero Pill Badges, Zero Nested Boxes)

/// Flat, native inline status indicator (icon + plain text, no background capsule or border).
public struct StatusLabel: View {
    public let text: String
    public let systemImage: String?
    public let iconColor: Color
    public var textColor: Color = .secondary

    public init(
        _ text: String,
        systemImage: String? = nil,
        iconColor: Color = .secondary,
        textColor: Color = .secondary
    ) {
        self.text = text
        self.systemImage = systemImage
        self.iconColor = iconColor
        self.textColor = textColor
    }

    public var body: some View {
        HStack(spacing: NewNetLayout.Spacing.xxs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(iconColor)
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(textColor)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .combine)
    }
}

/// Clean borderless native stat readout separated by whitespace and hairlines (no inner gray box).
public struct MetricTile: View {
    public let title: String
    public let value: String
    public var subtitle: String? = nil

    public init(title: String, value: String, subtitle: String? = nil) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title3, design: .default).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, NewNetLayout.Spacing.xs)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(accessibleValue)
    }

    private var accessibleValue: String {
        let spokenValue = value == "—" ? "Not available" : value
        if let subtitle, !subtitle.isEmpty {
            return "\(spokenValue), \(subtitle)"
        }
        return spokenValue
    }
}

/// 2-column metric grid that collapses cleanly to 1 column at Accessibility Dynamic Type sizes.
public struct MetricGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [
                GridItem(.flexible(), spacing: NewNetLayout.Spacing.md, alignment: .top),
                GridItem(.flexible(), spacing: NewNetLayout.Spacing.md, alignment: .top)
            ]
        LazyVGrid(columns: columns, alignment: .leading, spacing: NewNetLayout.Spacing.xs) {
            content
        }
    }
}

/// Flat native key-value row matching Apple Settings / Wi-Fi Details style.
public struct KeyValueRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    public let label: String
    public let value: String
    public var monospaced: Bool = false

    public init(label: String, value: String, monospaced: Bool = false) {
        self.label = label
        self.value = value
        self.monospaced = monospaced
    }

    public var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: NewNetLayout.Spacing.xxs) {
                    Text(label)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(monospaced ? .subheadline.monospaced() : .subheadline)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: NewNetLayout.Spacing.sm) {
                    Text(label)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: NewNetLayout.Spacing.xs)
                    Text(value)
                        .font(monospaced ? .subheadline.monospaced() : .subheadline)
                        .foregroundStyle(.primary)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(.vertical, NewNetLayout.Spacing.xs)
        .accessibilityElement(children: .combine)
    }
}

public struct SectionHeaderRow<Trailing: View>: View {
    public let title: String
    public let systemImage: String?
    private let trailing: Trailing

    public init(
        title: String,
        systemImage: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.systemImage = systemImage
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: NewNetLayout.Spacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: NewNetLayout.Spacing.xs)
            trailing
        }
        .frame(minHeight: NewNetLayout.HitTarget.minimum)
    }
}

public extension SectionHeaderRow where Trailing == EmptyView {
    init(title: String, systemImage: String? = nil) {
        self.init(title: title, systemImage: systemImage) {
            EmptyView()
        }
    }
}

public struct SectionLabel: View {
    public let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

public struct AsyncActionLabel: View {
    public let title: String
    public let loadingTitle: String
    public let isLoading: Bool

    public init(_ title: String, loadingTitle: String, isLoading: Bool) {
        self.title = title
        self.loadingTitle = loadingTitle
        self.isLoading = isLoading
    }

    public var body: some View {
        HStack(spacing: NewNetLayout.Spacing.xs) {
            if isLoading {
                ProgressView()
                    .controlSize(.small)
            }
            Text(isLoading ? loadingTitle : title)
        }
    }
}

/// Ensures an interactive view meets Apple's 44x44 pt minimum hit region on iOS/iPadOS.
public struct MinimumHitTargetModifier: ViewModifier {
    public func body(content: Content) -> some View {
        content
            .frame(minWidth: NewNetLayout.HitTarget.minimum, minHeight: NewNetLayout.HitTarget.minimum)
            .contentShape(Rectangle())
    }
}

public extension View {
    func minimumHitTarget() -> some View {
        modifier(MinimumHitTargetModifier())
    }
}

/// Unified borderless input field style matching the exact 44 pt height of adjacent buttons.
public struct NewNetTextFieldStyle: TextFieldStyle {
    public init() {}

    public func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .font(.subheadline)
            .padding(.horizontal, NewNetLayout.Spacing.sm)
            .frame(minHeight: NewNetLayout.HitTarget.minimum)
            .background(
                Color(.tertiarySystemFill),
                in: RoundedRectangle(cornerRadius: NewNetLayout.Radius.inner, style: .continuous)
            )
    }
}

/// Native Apple-style search bar with leading magnifying glass, soft fill, and trailing clear button.
public struct NewNetSearchBar: View {
    public let placeholder: String
    @Binding public var text: String
    public var keyboardType: UIKeyboardType = .URL
    public var submitLabel: SubmitLabel = .search
    public var accessibilityLabelText: String
    public var onSubmit: () -> Void

    public init(
        _ placeholder: String,
        text: Binding<String>,
        keyboardType: UIKeyboardType = .URL,
        submitLabel: SubmitLabel = .search,
        accessibilityLabel: String? = nil,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.placeholder = placeholder
        self._text = text
        self.keyboardType = keyboardType
        self.submitLabel = submitLabel
        self.accessibilityLabelText = accessibilityLabel ?? placeholder
        self.onSubmit = onSubmit
    }

    public var body: some View {
        HStack(spacing: NewNetLayout.Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(placeholder, text: $text)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(keyboardType)
                .submitLabel(submitLabel)
                .accessibilityLabel(accessibilityLabelText)
                .onSubmit(onSubmit)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Color(.tertiaryLabel))
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear text")
            }
        }
        .padding(.leading, NewNetLayout.Spacing.sm)
        .padding(.trailing, NewNetLayout.Spacing.xs)
        .frame(minHeight: NewNetLayout.HitTarget.minimum)
        .background(
            Color(.tertiarySystemFill),
            in: RoundedRectangle(cornerRadius: NewNetLayout.Radius.inner, style: .continuous)
        )
    }
}

/// Consistent subtle Clear / Reset button matching adjacent action button heights.
public struct ResetButton: View {
    public let title: String
    public let action: () -> Void

    public init(_ title: String = "Reset", action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .frame(minWidth: 56, minHeight: 20)
        }
        .buttonStyle(.bordered)
        .tint(.primary)
        .controlSize(.regular)
    }
}

/// Optically centered circular accent action button with a crisp white SF Symbol.
public struct AccentCircleButton: View {
    public let systemImage: String
    public let accent: Color
    public var isLoading: Bool = false
    public var yOpticalOffset: CGFloat = 0
    public let action: () -> Void

    public init(
        systemImage: String,
        accent: Color,
        isLoading: Bool = false,
        yOpticalOffset: CGFloat = 0,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.accent = accent
        self.isLoading = isLoading
        self.yOpticalOffset = yOpticalOffset
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(accent)
                    .frame(width: 36, height: 36)
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .offset(y: yOpticalOffset)
                }
            }
            .frame(width: NewNetLayout.HitTarget.minimum, height: NewNetLayout.HitTarget.minimum, alignment: .center)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
