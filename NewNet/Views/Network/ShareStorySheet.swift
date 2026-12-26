import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct ShareStorySheet: View {
    public let result: SpeedTestResult

    @Environment(\.dismiss) private var dismiss
    @State private var sharePayload: SharePayload?

    private static let shareMessage = "Speed test by @newnetapp"

    public init(result: SpeedTestResult) {
        self.result = result
    }

    public var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.08, blue: 0.09)
                .ignoresSafeArea()

            VStack(spacing: NewNetLayout.Spacing.lg) {
                // Header
                ZStack {
                    Text("Share")
                        .font(.headline)
                        .foregroundStyle(.white)

                    HStack {
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 36, height: 36, alignment: .center)
                                .background(Color.white.opacity(0.14), in: Circle())
                                .frame(minWidth: NewNetLayout.HitTarget.minimum, minHeight: NewNetLayout.HitTarget.minimum)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close")
                    }
                }
                .padding(.horizontal, NewNetLayout.Spacing.md)
                .padding(.top, NewNetLayout.Spacing.xs)

                // Symmetric 9:16 Editorial Preview (zero clipping, rounded on all 4 corners)
                EditorialPreview(result: result)
                    .padding(.horizontal, NewNetLayout.Spacing.lg)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Primary White Capsule Share Button
                Button {
                    renderAndShare()
                } label: {
                    HStack(spacing: NewNetLayout.Spacing.xs) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 16, weight: .semibold))
                            .offset(y: -1) // optical vertical centering for upward arrow glyph
                        Text("Share")
                            .font(.body.weight(.semibold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Color.white, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, NewNetLayout.Spacing.md)
                .padding(.bottom, NewNetLayout.Spacing.md)
            }
        }
        .sheet(item: $sharePayload) { payload in
            #if canImport(UIKit)
            ActivityShareView(items: [payload.image, Self.shareMessage])
                .ignoresSafeArea()
            #endif
        }
        .preferredColorScheme(.dark)
    }

    @MainActor
    private func renderAndShare() {
        #if canImport(UIKit)
        let exportView = EditorialStoryCanvas(result: result)
            .frame(width: 360, height: 640)
        let renderer = ImageRenderer(content: exportView)
        renderer.scale = 3.0 // 1080 x 1920 crisp Story resolution
        if let image = renderer.uiImage {
            sharePayload = SharePayload(image: image)
        }
        #endif
    }
}

private struct SharePayload: Identifiable {
    let id = UUID()
    #if canImport(UIKit)
    let image: UIImage
    #endif
}

// MARK: - Centered Aspect-Fit 9:16 Preview

private struct EditorialPreview: View {
    let result: SpeedTestResult

    var body: some View {
        GeometryReader { geo in
            let maxW = geo.size.width
            let maxH = geo.size.height
            let scale = min(maxW / 360.0, maxH / 640.0)
            let renderW = 360.0 * scale
            let renderH = 640.0 * scale

            EditorialStoryCanvas(result: result)
                .frame(width: 360, height: 640)
                .scaleEffect(scale, anchor: .center)
                .frame(width: renderW, height: renderH)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.4), radius: 24, x: 0, y: 12)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

// MARK: - Fixed 360x640 Editorial Canvas (Exports 1080x1920 @3x)

private struct EditorialStoryCanvas: View {
    let result: SpeedTestResult

    private var downloadStr: String { SpeedFormatter.mbpsString(result.downloadMegabitsPerSecond) }
    private var uploadStr: String { SpeedFormatter.mbpsString(result.uploadMegabitsPerSecond) }
    private var pingStr: String { LatencyFormatter.milliseconds(result.pingMilliseconds) }
    private var jitterStr: String { LatencyFormatter.milliseconds(result.jitterMilliseconds) }
    private var edgeText: String { result.serverCodeLabel ?? result.connectionType }
    private var dateText: String {
        let f = DateFormatter()
        f.dateFormat = "d MMM yyyy"
        return f.string(from: result.date)
    }

    var body: some View {
        ZStack {
            // Warm editorial paper surface
            Color(red: 0.965, green: 0.953, blue: 0.925)

            VStack(alignment: .leading, spacing: 0) {
                // Top masthead
                HStack(alignment: .center) {
                    Text("NewNet")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(white: 0.1))
                    Spacer()
                    Text("\(edgeText) • \(dateText)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(white: 0.38))
                }
                .padding(.top, 52)

                Rectangle()
                    .fill(Color.black.opacity(0.12))
                    .frame(height: 1)
                    .padding(.top, 14)

                Spacer(minLength: 28)

                // Hero Download Headline (New York serif)
                VStack(alignment: .leading, spacing: 10) {
                    Text("SPEED TEST")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(1.6)
                        .foregroundStyle(Color(white: 0.42))

                    Text(downloadStr)
                        .font(.system(size: 50, weight: .bold, design: .serif))
                        .monospacedDigit()
                        .foregroundStyle(Color(white: 0.08))
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)

                    Text("Measured on \(result.connectionType) with \(pingStr) idle ping.")
                        .font(.system(size: 21, weight: .regular, design: .serif))
                        .foregroundStyle(Color(white: 0.2))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 32)

                // Detailed Stats + Real Default App Icon
                HStack(alignment: .bottom, spacing: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        statRow(icon: "arrow.down", label: "Download", value: downloadStr)
                        statRow(icon: "arrow.up", label: "Upload", value: uploadStr)
                        HStack(spacing: 18) {
                            miniStat(label: "Ping", value: pingStr)
                            miniStat(label: "Jitter", value: jitterStr)
                        }
                    }

                    Spacer(minLength: 8)

                    Image("AppIconArtwork")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 88, height: 88)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .shadow(color: .black.opacity(0.18), radius: 12, x: 0, y: 6)
                }

                Spacer(minLength: 40)

                Rectangle()
                    .fill(Color.black.opacity(0.1))
                    .frame(height: 1)

                Text("Speed test by @newnetapp")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(white: 0.38))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 16)
                    .padding(.bottom, 40)
            }
            .padding(.horizontal, 30)
        }
    }

    private func statRow(icon: String, label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(white: 0.42))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color(white: 0.42))
            }
            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color(white: 0.1))
        }
    }

    private func miniStat(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(white: 0.42))
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Color(white: 0.16))
        }
    }
}

#if canImport(UIKit)
private struct ActivityShareView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
