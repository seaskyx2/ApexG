import SwiftUI

/// 夜间前挡风玻璃全屏水平镜像 HUD 模式（支持同步投影测速 READY/读秒，单击切换镜像/正像，双击退出）
public struct HUDMirrorView: View {
    @ObservedObject public var coordinator: ApexTelemetryCoordinator
    @ObservedObject public var motionStream: ApexMotionStream
    @ObservedObject public var settings: ApexSettings
    public let onExit: () -> Void

    @State private var showHint = true
    @State private var isMirrored = true

    public init(
        coordinator: ApexTelemetryCoordinator,
        motionStream: ApexMotionStream,
        settings: ApexSettings,
        onExit: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.motionStream = motionStream
        self.settings = settings
        self.onExit = onExit
    }

    public var body: some View {
        let lang = settings.resolvedLanguage
        let accent = ApexPalette.accent(for: settings.theme)
        let gps = coordinator.gpsSnapshot
        let motion = motionStream.snapshot

        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 16) {
                if showHint {
                    Text(
                        ApexL10n.t(
                            "前挡风 HUD · 单击切换镜像/正像 · 双击任意处退出",
                            "Windshield HUD · Tap to flip mirror · Double-tap to exit",
                            lang: lang
                        )
                    )
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
                }

                // 同步测速状态胶囊（不低头即可看 READY / 秒表）
                if gps.isRunning && gps.hasFix {
                    hudDragBanner(accent: accent, lang: lang)
                }

                VStack(spacing: 4) {
                    Text((gps.isRunning && gps.hasFix) ? ApexFormatter.speedInteger(gps.speedMPS, unit: settings.speedUnit) : "--")
                        .font(.system(size: 116, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle((gps.isRunning && gps.hasFix) ? accent : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)

                    Text(settings.speedUnit.unitLabel.uppercased())
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.secondary)
                        .tracking(4)
                }

                // 双向纵向 G 动态条
                hudLongitudinalBar(lonG: motion.longitudinalG, accent: accent)
                    .frame(maxWidth: 280)

                HStack(spacing: 28) {
                    hudMetric(
                        title: ApexL10n.t("纵向 G", "LON G", lang: lang),
                        value: String(format: "%+.2f", motion.longitudinalG),
                        color: motion.longitudinalG < -0.15 ? ApexPalette.brakeRed : accent
                    )
                    hudMetric(
                        title: ApexL10n.t("横向 G", "LAT G", lang: lang),
                        value: String(format: "%+.2f", motion.lateralG),
                        color: ApexPalette.lateralBlue
                    )
                    if gps.isRunning && gps.hasFix {
                        hudMetric(
                            title: ApexL10n.t("坡度", "SLOPE", lang: lang),
                            value: ApexFormatter.grade(gps.gradePercent),
                            color: .primary
                        )
                    }
                }
            }
            .padding(.horizontal, 20)
            .scaleEffect(x: isMirrored ? -1 : 1, y: 1)
            .offset(coordinator.burnInOffset)
        }
        .contentShape(Rectangle())
        .gesture(
            TapGesture(count: 2)
                .onEnded {
                    onExit()
                }
                .exclusively(
                    before: TapGesture(count: 1).onEnded {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            isMirrored.toggle()
                        }
                    }
                )
        )
        .task {
            try? await Task.sleep(for: .seconds(4.0))
            withAnimation(.easeOut(duration: 0.6)) {
                showHint = false
            }
        }
    }

    @ViewBuilder
    private func hudDragBanner(accent: Color, lang: ApexResolvedLanguage) -> some View {
        switch coordinator.dragPhase {
        case .ready:
            ApexStatusPill("READY · \(settings.preferredDragMode.displayTitle)", tint: accent, dotColor: accent)
        case .running(let elapsed, _, _, _):
            ApexStatusPill(String(format: "%.2f s", elapsed), tint: ApexPalette.warning, dotColor: ApexPalette.warning)
        case .finished(let rec):
            ApexStatusPill(
                "\(rec.mode.displayTitle) \(String(format: "%.2f s", rec.elapsedSeconds))",
                tint: rec.isSlopeValid ? accent : ApexPalette.warning
            )
        default:
            EmptyView()
        }
    }

    private func hudLongitudinalBar(lonG: Double, accent: Color) -> some View {
        GeometryReader { geo in
            let mid = geo.size.width * 0.5
            let ratio = CGFloat(min(1.0, abs(lonG) / 1.2))
            let barW = max(4, mid * ratio)
            let color = lonG < -0.15 ? ApexPalette.brakeRed : accent

            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule()
                    .fill(color)
                    .frame(width: barW)
                    .offset(x: lonG >= 0 ? mid : (mid - barW))
                Rectangle()
                    .fill(Color.white.opacity(0.4))
                    .frame(width: 1.5, height: 10)
                    .offset(x: mid - 0.75)
            }
        }
        .frame(height: 6)
    }

    private func hudMetric(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
        }
    }
}
