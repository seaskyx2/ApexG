import SwiftUI

/// 夜间长途防眩光暗屏巡航模式（极简低亮度 OLED 纯黑数字 + 极细 1.5pt G-Force 圆环，轻触退出）
public struct StealthCruiseView: View {
    @ObservedObject public var coordinator: ApexTelemetryCoordinator
    @ObservedObject public var motionStream: ApexMotionStream
    @ObservedObject public var settings: ApexSettings
    public let onExit: () -> Void

    @State private var showExitHint = true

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

            VStack(spacing: 24) {
                if showExitHint {
                    Text(ApexL10n.t("夜间暗屏巡航 · 轻触任意处返回驾驶舱", "Stealth Night Cruise · Tap anywhere to return", lang: lang))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.38))
                        .transition(.opacity)
                }

                ZStack {
                    // 极细 1.5pt 动态合成 G 外环
                    Circle()
                        .stroke(Color.white.opacity(0.08), lineWidth: 1.5)
                        .frame(width: 240, height: 240)

                    Circle()
                        .trim(from: 0, to: min(1.0, motion.combinedG / 1.2))
                        .stroke(
                            motion.longitudinalG < -0.20 ? ApexPalette.brakeRed.opacity(0.55) : accent.opacity(0.45),
                            style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 240, height: 240)
                        .animation(.easeOut(duration: 0.08), value: motion.combinedG)

                    VStack(spacing: 2) {
                        Text((gps.isRunning && gps.hasFix) ? ApexFormatter.speedInteger(gps.speedMPS, unit: settings.speedUnit) : "--")
                            .font(.system(size: 92, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(accent.opacity((gps.isRunning && gps.hasFix) ? 0.58 : 0.28))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)

                        Text(settings.speedUnit.unitLabel.uppercased())
                            .font(.system(size: 14, weight: .bold))
                            .tracking(3)
                            .foregroundStyle(Color.white.opacity(0.32))
                    }
                }

                HStack(spacing: 26) {
                    stealthMetric(
                        ApexL10n.t("合 G", "G-LOAD", lang: lang),
                        String(format: "%.2fg", motion.combinedG),
                        color: accent.opacity(0.5)
                    )
                    if gps.isRunning && gps.hasFix {
                        stealthMetric(
                            ApexL10n.t("坡度", "SLOPE", lang: lang),
                            ApexFormatter.grade(gps.gradePercent),
                            color: Color.white.opacity(0.42)
                        )
                        stealthMetric(
                            ApexL10n.t("海拔", "ALT", lang: lang),
                            ApexFormatter.altitude(gps.altitudeMeters),
                            color: Color.white.opacity(0.42)
                        )
                    }
                }
            }
            .offset(coordinator.burnInOffset)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onExit)
        .task {
            try? await Task.sleep(for: .seconds(3.5))
            withAnimation(.easeOut(duration: 0.6)) {
                showExitHint = false
            }
        }
    }

    private func stealthMetric(_ label: String, _ value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.28))
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
        }
    }
}
