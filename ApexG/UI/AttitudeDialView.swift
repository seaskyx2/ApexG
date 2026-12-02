import SwiftUI

/// 航空级双轴车身姿态仪（俯仰 Pitch & 侧倾 Roll 弧形刻度表盘 + 本趟极值记录）
public struct AttitudeDialView: View {
    @ObservedObject public var motionStream: ApexMotionStream
    public let accent: Color
    public let lang: ApexResolvedLanguage
    public let onCalibrateZero: () -> Void
    public let onResetPeaks: () -> Void

    public init(
        motionStream: ApexMotionStream,
        accent: Color,
        lang: ApexResolvedLanguage,
        onCalibrateZero: @escaping () -> Void,
        onResetPeaks: @escaping () -> Void = {}
    ) {
        self.motionStream = motionStream
        self.accent = accent
        self.lang = lang
        self.onCalibrateZero = onCalibrateZero
        self.onResetPeaks = onResetPeaks
    }

    public var body: some View {
        let m = motionStream.snapshot

        VStack(spacing: 12) {
            ApexCardHeader(
                icon: "angle",
                title: ApexL10n.t("双轴车身姿态仪", "AIRCRAFT ATTITUDE", lang: lang),
                accent: accent
            ) {
                HStack(spacing: 6) {
                    Button(action: onCalibrateZero) {
                        ApexStatusPill(
                            m.isCalibrated ? ApexL10n.t("已归零", "ZEROED", lang: lang) : ApexL10n.t("点此归零", "TAP ZERO", lang: lang),
                            tint: m.isCalibrated ? accent : ApexPalette.warning,
                            dotColor: m.isCalibrated ? accent : nil
                        )
                    }
                    .buttonStyle(.plain)

                    Button(action: onResetPeaks) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ApexL10n.t("清空姿态峰值", "Reset Attitude Peaks", lang: lang))
                }
            }

            if m.isAvailable {
                HStack(spacing: 12) {
                    attitudeGauge(
                        title: ApexL10n.t("俯仰 PITCH", "PITCH", lang: lang),
                        subtitle: m.pitchDegrees >= 0
                            ? ApexL10n.t("车头上仰", "Nose Up", lang: lang)
                            : ApexL10n.t("车头下俯", "Nose Down", lang: lang),
                        degrees: m.pitchDegrees,
                        peakA: ("↑", m.peakPitchUpDeg),
                        peakB: ("↓", m.peakPitchDownDeg),
                        icon: "car.side.fill"
                    )

                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 0.6, height: 155)

                    attitudeGauge(
                        title: ApexL10n.t("侧倾 ROLL", "ROLL", lang: lang),
                        subtitle: m.rollDegrees >= 0
                            ? ApexL10n.t("向右倾斜", "Tilt Right", lang: lang)
                            : ApexL10n.t("向左倾斜", "Tilt Left", lang: lang),
                        degrees: m.rollDegrees,
                        peakA: ("L", m.peakRollLeftDeg),
                        peakB: ("R", m.peakRollRightDeg),
                        icon: "car.rear.fill"
                    )
                }
                .frame(maxWidth: .infinity, minHeight: 185)

                Text(
                    ApexL10n.t(
                        "平路停车点右上角「归零」后，可实时读取地库陡坡、山路过弯或越野路况下的车身俯仰/侧倾角与极值。",
                        "Tap Zero when parked level to monitor live pitch & roll angles and session peaks on steep hills and mountain bends.",
                        lang: lang
                    )
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            } else {
                Text(ApexL10n.t("模拟器无硬件陀螺仪，请在真机查看车身姿态仪。", "Requires real device IMU.", lang: lang))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 170)
            }
        }
        .apexCard()
    }

    private func attitudeGauge(
        title: String,
        subtitle: String,
        degrees: Double,
        peakA: (String, Double),
        peakB: (String, Double),
        icon: String
    ) -> some View {
        let absDeg = abs(degrees)
        let color: Color = absDeg >= 22 ? ApexPalette.danger : (absDeg >= 12 ? ApexPalette.warning : accent)

        return VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.secondary)

            ZStack {
                // 弧形刻度尺 (-35°..+35°)
                Canvas { context, size in
                    let c = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                    let r = min(size.width, size.height) * 0.45

                    // 外圆基准圈
                    context.stroke(
                        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                        with: .color(Color.white.opacity(0.11)),
                        lineWidth: 0.9
                    )

                    // 左右两侧对称刻度弧（每 5° 一格，±15° 琥珀、±25° 危险红）
                    for side in [-1.0, 1.0] {
                        for deg in stride(from: -30.0, through: 30.0, by: 5.0) {
                            let baseAngle = side > 0 ? 0.0 : .pi
                            let rad = baseAngle + (side * deg) * .pi / 180.0
                            let isZero = deg == 0
                            let isMajor = Int(deg) % 15 == 0
                            let rOut = r
                            let rIn = rOut - (isZero ? 8 : (isMajor ? 6 : 3.5))
                            var p = Path()
                            p.move(to: CGPoint(x: c.x + CGFloat(cos(rad)) * rIn, y: c.y + CGFloat(sin(rad)) * rIn))
                            p.addLine(to: CGPoint(x: c.x + CGFloat(cos(rad)) * rOut, y: c.y + CGFloat(sin(rad)) * rOut))
                            let tickCol: Color = abs(deg) >= 25 ? ApexPalette.danger : (abs(deg) >= 15 ? ApexPalette.warning : (isZero ? accent : Color.white.opacity(0.35)))
                            context.stroke(p, with: .color(tickCol), lineWidth: isZero ? 1.4 : 0.9)
                        }
                    }
                }
                .frame(width: 106, height: 106)

                // 水平基准线
                Rectangle()
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 82, height: 0.7)

                // 动态偏转车身图标 + 基准地平杠
                VStack(spacing: 4) {
                    Image(systemName: icon)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(color)
                    Rectangle()
                        .fill(color.opacity(0.9))
                        .frame(width: 52, height: 2.2)
                }
                .rotationEffect(.degrees(max(-35, min(35, degrees))))
                .animation(.easeOut(duration: 0.08), value: degrees)
            }

            VStack(spacing: 2) {
                Text(String(format: "%+.1f°", degrees))
                    .font(.system(size: 22, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(color)
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Text("\(peakA.0) \(String(format: "%.0f°", peakA.1))")
                Text("·").foregroundStyle(.tertiary)
                Text("\(peakB.0) \(String(format: "%.0f°", peakB.1))")
            }
            .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
