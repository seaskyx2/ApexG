import SwiftUI

/// 保时捷 Sport Chrono × 瑞士精密陀螺仪 G-Force 性能球（72格机械刻度 + 20帧动态光弧 + 4向峰值包络 + 过载脉冲）
public struct GForceDialView: View {
    @ObservedObject public var motionStream: ApexMotionStream
    public let accent: Color
    public let lang: ApexResolvedLanguage
    public let isOverloadActive: Bool
    public let onCalibrateZero: () -> Void
    public let onResetPeaks: () -> Void

    @State private var zeroPulse = false
    private let maxDialG: Double = 1.5

    public init(
        motionStream: ApexMotionStream,
        accent: Color,
        lang: ApexResolvedLanguage,
        isOverloadActive: Bool = false,
        onCalibrateZero: @escaping () -> Void,
        onResetPeaks: @escaping () -> Void
    ) {
        self.motionStream = motionStream
        self.accent = accent
        self.lang = lang
        self.isOverloadActive = isOverloadActive
        self.onCalibrateZero = onCalibrateZero
        self.onResetPeaks = onResetPeaks
    }

    public var body: some View {
        let m = motionStream.snapshot

        VStack(spacing: 10) {
            ApexCardHeader(
                icon: "scope",
                title: ApexL10n.t("G-FORCE 性能球", "G-FORCE TELEMETRY", lang: lang),
                accent: accent
            ) {
                HStack(spacing: 6) {
                    if m.isCalibrated {
                        ApexStatusPill(
                            m.isFlatMount ? "HUD" : ApexL10n.t("已归零", "ZEROED", lang: lang),
                            tint: accent,
                            dotColor: accent
                        )
                    } else {
                        ApexStatusPill(ApexL10n.t("未标定", "UNZEROED", lang: lang), tint: ApexPalette.warning)
                    }

                    Button(action: onResetPeaks) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ApexL10n.t("清空峰值", "Reset Peaks", lang: lang))
                }
            }

            if m.isAvailable {
                GeometryReader { geo in
                    let side = min(geo.size.width, geo.size.height)
                    ZStack {
                        dialCanvas(snapshot: m, trail: motionStream.trailPoints)
                            .frame(width: side, height: side)

                        VStack {
                            peakBadge(
                                label: ApexL10n.t("加速", "ACCEL", lang: lang),
                                value: m.peakAccelG,
                                color: accent
                            )
                            Spacer()
                            peakBadge(
                                label: ApexL10n.t("制动", "BRAKE", lang: lang),
                                value: m.peakBrakeG,
                                color: ApexPalette.brakeRed
                            )
                        }
                        .padding(.vertical, 2)

                        HStack {
                            peakBadge(
                                label: ApexL10n.t("左", "L", lang: lang),
                                value: m.peakLeftG,
                                color: ApexPalette.lateralBlue
                            )
                            Spacer()
                            peakBadge(
                                label: ApexL10n.t("右", "R", lang: lang),
                                value: m.peakRightG,
                                color: ApexPalette.lateralBlue
                            )
                        }
                        .padding(.horizontal, 2)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(minHeight: 190, maxHeight: 250)

                // 底部精密数字区：合成总 G + 纵/横分离读数 + 校准按钮
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ApexL10n.t("合 G", "TOTAL", lang: lang))
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.2fg", m.combinedG))
                            .font(.system(size: 20, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(isOverloadActive ? ApexPalette.danger : .primary)
                    }

                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 0.6, height: 26)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(ApexL10n.t("纵 / 横", "LON / LAT", lang: lang))
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            Text(String(format: "%+.2f", m.longitudinalG))
                                .foregroundStyle(m.longitudinalG < -0.10 ? ApexPalette.brakeRed : accent)
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text(String(format: "%+.2f", m.lateralG))
                                .foregroundStyle(ApexPalette.lateralBlue)
                        }
                        .font(.system(size: 14.5, weight: .bold, design: .rounded).monospacedDigit())
                    }

                    Spacer(minLength: 4)

                    Button {
                        zeroPulse = true
                        onCalibrateZero()
                        Task {
                            try? await Task.sleep(for: .milliseconds(320))
                            zeroPulse = false
                        }
                    } label: {
                        Label(ApexL10n.t("归零", "Zero", lang: lang), systemImage: "viewfinder")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(accent, in: Capsule())
                            .scaleEffect(zeroPulse ? 0.94 : 1.0)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text(
                    ApexL10n.t(
                        "模拟器不包含物理 IMU 陀螺仪，请在真机上体验 30Hz 性能球与任意支架归零。",
                        "Hardware IMU is unavailable on Simulator. Run on a real iPhone for 30Hz G-Force telemetry.",
                        lang: lang
                    )
                )
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 170, alignment: .center)
                .multilineTextAlignment(.center)
            }
        }
        .apexCard(highlightBorder: isOverloadActive ? ApexPalette.danger : nil)
    }

    private func peakBadge(label: String, value: Double, color: Color) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(.secondary)
            Text(String(format: "%.2fg", value))
                .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(value > 0.05 ? color : .secondary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(value > 0.05 ? color.opacity(0.28) : Color.white.opacity(0.08), lineWidth: 0.5)
        )
    }

    private func dialCanvas(snapshot: ApexMotionSnapshot, trail: [CGPoint]) -> some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let outerBezelR = min(size.width, size.height) * 0.44
            let dialR = outerBezelR * 0.88

            // 1. 精密外圈机械环与 72 格刻度（每 5° 一格）
            let bezelRect = CGRect(x: center.x - outerBezelR, y: center.y - outerBezelR, width: outerBezelR * 2, height: outerBezelR * 2)
            context.fill(Path(ellipseIn: bezelRect), with: .color(Color.white.opacity(0.02)))
            context.stroke(
                Path(ellipseIn: bezelRect),
                with: .color(isOverloadActive ? ApexPalette.danger.opacity(0.55) : Color.white.opacity(0.14)),
                lineWidth: isOverloadActive ? 1.5 : 0.9
            )

            for i in 0..<72 {
                let angle = (Double(i) / 72.0) * .pi * 2.0
                let isCardinal = (i % 18 == 0)
                let isMajor = (i % 6 == 0)
                let r1 = outerBezelR - 1
                let r0 = r1 - (isCardinal ? 7.5 : (isMajor ? 5.0 : 2.6))
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + CGFloat(cos(angle)) * r0, y: center.y + CGFloat(sin(angle)) * r0))
                tick.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * r1, y: center.y + CGFloat(sin(angle)) * r1))
                context.stroke(
                    tick,
                    with: .color(isCardinal ? accent.opacity(0.65) : Color.white.opacity(isMajor ? 0.28 : 0.12)),
                    lineWidth: isCardinal ? 1.4 : (isMajor ? 0.9 : 0.6)
                )
            }

            // 2. 同心 G 值刻度圈 (0.5G / 1.0G / 1.5G) 与微缩字标
            for ringG in [0.5, 1.0, 1.5] {
                let r = dialR * CGFloat(ringG / maxDialG)
                let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                let isMid = ringG == 1.0
                context.stroke(
                    Path(ellipseIn: rect),
                    with: .color(Color.white.opacity(isMid ? 0.26 : 0.12)),
                    style: StrokeStyle(lineWidth: isMid ? 1.05 : 0.7, dash: isMid ? [] : [2.5, 3])
                )
                let label = Text(String(format: "%.1f", ringG))
                    .font(.system(size: 8, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundColor(Color.white.opacity(0.32))
                context.draw(label, at: CGPoint(x: center.x + r * 0.707 + 2, y: center.y - r * 0.707 - 2))
            }

            // 3. 精细十字准星 + 中心陀螺原点环
            var cross = Path()
            cross.move(to: CGPoint(x: center.x - dialR, y: center.y))
            cross.addLine(to: CGPoint(x: center.x + dialR, y: center.y))
            cross.move(to: CGPoint(x: center.x, y: center.y - dialR))
            cross.addLine(to: CGPoint(x: center.x, y: center.y + dialR))
            context.stroke(cross, with: .color(Color.white.opacity(0.13)), lineWidth: 0.7)
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)),
                with: .color(Color.white.opacity(0.28)),
                lineWidth: 0.8
            )

            func mapPoint(latG: Double, lonG: Double) -> CGPoint {
                let nx = latG / maxDialG
                let ny = -lonG / maxDialG
                let mag = hypot(nx, ny)
                let scale = mag > 1.0 ? (1.0 / mag) : 1.0
                return CGPoint(
                    x: center.x + CGFloat(nx * scale) * dialR,
                    y: center.y + CGFloat(ny * scale) * dialR
                )
            }

            // 4. 四向峰值包络菱形
            let pTop = mapPoint(latG: 0, lonG: snapshot.peakAccelG)
            let pBottom = mapPoint(latG: 0, lonG: -snapshot.peakBrakeG)
            let pLeft = mapPoint(latG: -snapshot.peakLeftG, lonG: 0)
            let pRight = mapPoint(latG: snapshot.peakRightG, lonG: 0)
            if max(snapshot.peakAccelG, snapshot.peakBrakeG, snapshot.peakLeftG, snapshot.peakRightG) > 0.05 {
                var envelope = Path()
                envelope.move(to: pTop)
                envelope.addLine(to: pRight)
                envelope.addLine(to: pBottom)
                envelope.addLine(to: pLeft)
                envelope.closeSubpath()
                context.fill(envelope, with: .color(accent.opacity(0.09)))
                context.stroke(envelope, with: .color(accent.opacity(0.36)), lineWidth: 0.9)
            }

            // 5. 渐变尾迹连线与光点
            let mappedTrail = trail.map { mapPoint(latG: $0.x, lonG: $0.y) }
            if mappedTrail.count >= 2 {
                for i in 1..<mappedTrail.count {
                    let progress = Double(i) / Double(mappedTrail.count)
                    var seg = Path()
                    seg.move(to: mappedTrail[i - 1])
                    seg.addLine(to: mappedTrail[i])
                    context.stroke(
                        seg,
                        with: .color(accent.opacity(0.08 + 0.42 * progress)),
                        style: StrokeStyle(lineWidth: CGFloat(1.5 + 3.5 * progress), lineCap: .round)
                    )
                }
            }

            // 6. 双层光学 G 球（制动超 -0.20g 转制动红）
            let currentPt = mapPoint(latG: snapshot.lateralG, lonG: snapshot.longitudinalG)
            let ballColor = snapshot.longitudinalG < -0.20 ? ApexPalette.brakeRed : accent

            let outerHaloR: CGFloat = 17
            context.fill(
                Path(ellipseIn: CGRect(x: currentPt.x - outerHaloR, y: currentPt.y - outerHaloR, width: outerHaloR * 2, height: outerHaloR * 2)),
                with: .radialGradient(
                    Gradient(colors: [ballColor.opacity(0.38), ballColor.opacity(0.0)]),
                    center: currentPt,
                    startRadius: 2,
                    endRadius: outerHaloR
                )
            )
            let ballR: CGFloat = 8.5
            let ballRect = CGRect(x: currentPt.x - ballR, y: currentPt.y - ballR, width: ballR * 2, height: ballR * 2)
            context.fill(Path(ellipseIn: ballRect), with: .color(ballColor))
            context.stroke(Path(ellipseIn: ballRect), with: .color(Color.white.opacity(0.95)), lineWidth: 1.5)

            // 球面高光亮点
            context.fill(
                Path(ellipseIn: CGRect(x: currentPt.x - 3.5, y: currentPt.y - 4.0, width: 3.2, height: 2.2)),
                with: .color(Color.white.opacity(0.75))
            )
        }
    }
}
