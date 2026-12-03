import SwiftUI
import UIKit

/// 海报级赛道 Telemetry 成绩单预览与 3x 高清图片导出 Sheet
public struct RunResultShareSheet: View {
    public let record: ApexDragRunRecord
    public let theme: ApexColorTheme
    public let lang: ApexResolvedLanguage
    public let isNewPersonalBest: Bool
    @Environment(\.dismiss) private var dismiss

    @State private var shareImageItem: ShareImagePayload?

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        return df
    }()

    public init(
        record: ApexDragRunRecord,
        theme: ApexColorTheme,
        lang: ApexResolvedLanguage,
        isNewPersonalBest: Bool = false
    ) {
        self.record = record
        self.theme = theme
        self.lang = lang
        self.isNewPersonalBest = isNewPersonalBest
    }

    public var body: some View {
        let accent = ApexPalette.accent(for: theme)

        NavigationStack {
            ZStack {
                ApexPalette.oledBlack.ignoresSafeArea()
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 20) {
                        cardContent(accent: accent)
                            .padding(.horizontal, 18)

                        Button {
                            exportCardImage(accent: accent)
                        } label: {
                            Label(ApexL10n.t("分享高清成绩单图片", "Share Telemetry Card", lang: lang), systemImage: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 24)
                    }
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle(ApexL10n.t("性能战报卡片", "Telemetry Card", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ApexL10n.t("完成", "Done", lang: lang)) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .sheet(item: $shareImageItem) { payload in
                ActivityShareController(image: payload.image)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private func cardContent(accent: Color) -> some View {
        let validTint = record.isSlopeValid ? accent : ApexPalette.warning

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Circle().fill(accent).frame(width: 8, height: 8)
                    Text("ApexG")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                    Text("· \(modeHeaderText)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 4)
                HStack(spacing: 5) {
                    if isNewPersonalBest {
                        ApexStatusPill("PB", tint: ApexPalette.pbGold, icon: "trophy.fill")
                    }
                    ApexStatusPill(
                        record.isSlopeValid ? "VALID" : ApexL10n.t("坡度偏斜", "SLOPE", lang: lang),
                        tint: validTint
                    )
                }
                .layoutPriority(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(String(format: "%.2f", record.elapsedSeconds))
                    .font(.system(size: 58, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(validTint)
                Text("sec")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(Self.dateFormatter.string(from: record.createdAt))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            // 带精密网格与终点标的高清速度曲线
            Canvas { context, size in
                for frac in [0.25, 0.5, 0.75] {
                    let y = size.height * CGFloat(frac)
                    var hLine = Path()
                    hLine.move(to: CGPoint(x: 0, y: y))
                    hLine.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(hLine, with: .color(Color.white.opacity(0.06)), style: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
                }

                let pts = record.speedCurve
                guard pts.count >= 2 else { return }
                let maxT = max(0.5, pts.map(\.timeSeconds).max() ?? 1.0)
                let maxV = max(60.0, pts.map(\.speedKMH).max() ?? 100.0)
                var line = Path()
                var fill = Path()
                for (i, pt) in pts.enumerated() {
                    let x = CGFloat(pt.timeSeconds / maxT) * size.width
                    let y = size.height - CGFloat(pt.speedKMH / maxV) * (size.height * 0.85) - 4
                    if i == 0 {
                        line.move(to: CGPoint(x: x, y: y))
                        fill.move(to: CGPoint(x: x, y: size.height))
                        fill.addLine(to: CGPoint(x: x, y: y))
                    } else {
                        line.addLine(to: CGPoint(x: x, y: y))
                        fill.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                if let last = pts.last {
                    let endX = CGFloat(last.timeSeconds / maxT) * size.width
                    let endY = size.height - CGFloat(last.speedKMH / maxV) * (size.height * 0.85) - 4
                    fill.addLine(to: CGPoint(x: endX, y: size.height))
                    fill.closeSubpath()
                    context.fill(fill, with: .linearGradient(Gradient(colors: [validTint.opacity(0.32), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                    context.stroke(line, with: .color(validTint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    context.fill(Path(ellipseIn: CGRect(x: endX - 4, y: endY - 4, width: 8, height: 8)), with: .color(validTint))
                }
            }
            .frame(height: 88)
            .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 8) {
                if let split = record.split0To60Seconds {
                    metricTile("0–60", String(format: "%.2fs", split))
                }
                metricTile(ApexL10n.t("峰值 G", "PEAK G", lang: lang), String(format: "%.2fg", record.peakG))
                metricTile(ApexL10n.t("距离", "DIST", lang: lang), ApexFormatter.distance(record.distanceMeters))
                metricTile(ApexL10n.t("坡度", "SLOPE", lang: lang), ApexFormatter.grade(record.slopePercent))
            }

            HStack {
                Text(ApexL10n.t("GPS 多普勒 + 30Hz IMU 融合实测 · 离线零轨迹", "GPS Doppler + 30Hz IMU Fusion · Offline Zero-Track", lang: lang))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [ApexPalette.cardFillTop, ApexPalette.cardFillBottom],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(validTint.opacity(0.42), lineWidth: 1.0)
        )
    }

    private var modeHeaderText: String {
        let title = ApexL10n.dragModeTitle(record.mode, lang: lang)
        if record.mode == .zeroTo60MPH {
            return title
        }
        return "\(title) \(record.mode.unitBadge)"
    }

    private func metricTile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func exportCardImage(accent: Color) {
        let renderer = ImageRenderer(
            content: cardContent(accent: accent)
                .frame(width: 390)
                .padding(14)
                .background(ApexPalette.oledBlack)
                .environment(\.colorScheme, .dark)
        )
        renderer.scale = 3.0
        if let uiImage = renderer.uiImage {
            shareImageItem = ShareImagePayload(image: uiImage)
        }
    }
}

private struct ShareImagePayload: Identifiable {
    let id = UUID()
    let image: UIImage
}

private struct ActivityShareController: UIViewControllerRepresentable {
    let image: UIImage

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [image], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
