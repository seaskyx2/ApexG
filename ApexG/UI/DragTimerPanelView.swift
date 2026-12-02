import SwiftUI

/// F1 五灯起步信号 + 5 模式（0–100 / 0–60 / 0–60 mph / 60–120 / 100–0）融合测速台
public struct DragTimerPanelView: View {
    @ObservedObject public var coordinator: ApexTelemetryCoordinator
    @ObservedObject public var settings: ApexSettings
    public let accent: Color
    public let lang: ApexResolvedLanguage
    public let onShareRecord: (ApexDragRunRecord) -> Void

    public init(
        coordinator: ApexTelemetryCoordinator,
        settings: ApexSettings,
        accent: Color,
        lang: ApexResolvedLanguage,
        onShareRecord: @escaping (ApexDragRunRecord) -> Void
    ) {
        self.coordinator = coordinator
        self.settings = settings
        self.accent = accent
        self.lang = lang
        self.onShareRecord = onShareRecord
    }

    public var body: some View {
        let gps = coordinator.gpsSnapshot
        let phase = coordinator.dragPhase

        VStack(spacing: 10) {
            ApexCardHeader(
                icon: "stopwatch.fill",
                title: ApexL10n.t("GPS + IMU 测速仪", "GPS + IMU DRAG TIMER", lang: lang),
                accent: accent
            ) {
                HStack(spacing: 6) {
                    statusBadge(gps: gps, phase: phase)
                    Button {
                        coordinator.resetDragRun()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ApexL10n.t("重置测速", "Reset Run", lang: lang))
                }
            }

            // 5 枚 F1 / Drag 风格起步指示灯条
            f1StartLightsBar(gps: gps, phase: phase)

            // 紧凑 5 模式选择器（自适应横向滚动，确保 375pt iPhone SE 不挤压截断）
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ApexDragMode.allCases) { mode in
                        let isSel = settings.preferredDragMode == mode
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.snappy(duration: 0.2)) {
                                settings.preferredDragMode = mode
                            }
                        } label: {
                            Text(ApexL10n.dragModeTitle(mode, lang: lang))
                                .font(.system(size: 11, weight: isSel ? .bold : .medium))
                                .foregroundStyle(isSel ? Color.black : Color.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    isSel ? accent : Color.white.opacity(0.07),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }

            if !gps.isRunning {
                gpsOffState(gps: gps)
            } else {
                activeTimerBody(gps: gps, phase: phase)
            }
        }
        .apexCard(highlightBorder: readyOrRunningBorder(phase: phase))
    }

    private func f1StartLightsBar(gps: ApexGPSSnapshot, phase: ApexDragPhase) -> some View {
        let litCount: Int
        let lightColor: Color
        if !gps.isRunning || !gps.hasFix {
            litCount = 0
            lightColor = .secondary
        } else {
            switch phase {
            case .idle:
                litCount = 1
                lightColor = Color.white.opacity(0.35)
            case .arming:
                litCount = 3
                lightColor = ApexPalette.warning
            case .ready:
                litCount = 5
                lightColor = accent
            case .running:
                litCount = 5
                lightColor = ApexPalette.danger
            case .finished(let r):
                litCount = 5
                lightColor = r.isSlopeValid ? accent : ApexPalette.warning
            }
        }

        return HStack(spacing: 8) {
            ForEach(0..<5, id: \.self) { idx in
                let isLit = idx < litCount
                Capsule()
                    .fill(isLit ? lightColor : Color.white.opacity(0.08))
                    .frame(height: 5)
                    .shadow(color: isLit ? lightColor.opacity(0.55) : .clear, radius: 5)
                    .animation(.easeOut(duration: 0.18), value: litCount)
            }
        }
        .padding(.horizontal, 4)
    }

    private func readyOrRunningBorder(phase: ApexDragPhase) -> Color? {
        switch phase {
        case .ready: return accent
        case .running: return ApexPalette.warning
        case .finished(let r): return r.isSlopeValid ? accent : ApexPalette.warning
        default: return nil
        }
    }

    @ViewBuilder
    private func statusBadge(gps: ApexGPSSnapshot, phase: ApexDragPhase) -> some View {
        if !gps.isRunning {
            ApexStatusPill(ApexL10n.t("GPS 未开", "GPS OFF", lang: lang), tint: .secondary)
        } else if !gps.hasFix {
            ApexStatusPill(ApexL10n.t("搜星中", "SEARCHING", lang: lang), tint: ApexPalette.warning, dotColor: ApexPalette.warning)
        } else {
            switch phase {
            case .idle:
                ApexStatusPill(idleHintShort, tint: .secondary)
            case .arming:
                ApexStatusPill(ApexL10n.t("待命倒数", "ARMING", lang: lang), tint: ApexPalette.warning, dotColor: ApexPalette.warning)
            case .ready:
                ApexStatusPill("READY", tint: accent, dotColor: accent)
            case .running:
                ApexStatusPill(ApexL10n.t("测速中", "RUNNING", lang: lang), tint: ApexPalette.danger, dotColor: ApexPalette.danger)
            case .finished(let rec):
                ApexStatusPill(
                    rec.isSlopeValid ? "VALID" : ApexL10n.t("坡度偏斜", "SLOPE!", lang: lang),
                    tint: rec.isSlopeValid ? accent : ApexPalette.warning
                )
            }
        }
    }

    private var idleHintShort: String {
        switch settings.preferredDragMode {
        case .zeroTo100, .zeroTo60, .zeroTo60MPH:
            return ApexL10n.t("停稳待命", "STOP TO ARM", lang: lang)
        case .sixtyTo120:
            return ApexL10n.t("低于 58 就绪", "< 58 TO ARM", lang: lang)
        case .brake100To0:
            return ApexL10n.t("高于 103 就绪", "> 103 TO ARM", lang: lang)
        }
    }

    @ViewBuilder
    private func gpsOffState(gps: ApexGPSSnapshot) -> some View {
        VStack(spacing: 12) {
            Text(
                gps.authState == .denied || gps.authState == .restricted
                ? ApexL10n.t("定位权限被拒绝，请在「系统设置 → ApexG → 位置」改为使用期间允许。", "Location permission denied. Enable While Using App in iOS Settings.", lang: lang)
                : ApexL10n.t("融合 1Hz 多普勒车速与 30Hz 惯性起步捕获。静止 1 秒亮五灯即待命。", "Fuses 1Hz GPS Doppler speed with 30Hz IMU launch capture. Stop 1s to light up READY.", lang: lang)
            )
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)

            Button {
                coordinator.enableGPSSubDisplay()
            } label: {
                Label(ApexL10n.t("开启 GPS 测速与副屏", "Enable GPS Speed & Timer", lang: lang), systemImage: "location.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, minHeight: 165)
    }

    @ViewBuilder
    private func activeTimerBody(gps: ApexGPSSnapshot, phase: ApexDragPhase) -> some View {
        switch phase {
        case .finished(let record):
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(format: "%.2f", record.elapsedSeconds))
                        .font(.system(size: 46, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(record.isSlopeValid ? accent : ApexPalette.warning)
                    Text("s")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.secondary)

                    Spacer()

                    if coordinator.lastRunWasNewPB {
                        ApexStatusPill("NEW PB", tint: ApexPalette.pbGold, icon: "trophy.fill")
                    }
                }

                speedCurveCanvas(points: record.speedCurve, color: record.isSlopeValid ? accent : ApexPalette.warning)
                    .frame(height: 58)

                HStack(spacing: 8) {
                    if let split60 = record.split0To60Seconds {
                        miniStat("0–60", String(format: "%.2fs", split60))
                    } else {
                        miniStat(ApexL10n.t("距离", "DIST", lang: lang), ApexFormatter.distance(record.distanceMeters))
                    }
                    miniStat(ApexL10n.t("峰值G", "PEAK G", lang: lang), String(format: "%.2fg", record.peakG))
                    miniStat(ApexL10n.t("坡度", "SLOPE", lang: lang), ApexFormatter.grade(record.slopePercent))
                }

                HStack(spacing: 10) {
                    Button {
                        onShareRecord(record)
                    } label: {
                        Label(ApexL10n.t("战报分享", "Share Card", lang: lang), systemImage: "square.and.arrow.up")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8.5)
                            .background(accent, in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        coordinator.resetDragRun()
                    } label: {
                        Text(ApexL10n.t("下一趟", "Next Run", lang: lang))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8.5)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

        case .running(let elapsed, let currentSpeedMPS, let peakG, let liveCurve):
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(String(format: "%.2f", elapsed))
                        .font(.system(size: 46, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(ApexPalette.warning)
                    Text("s")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(ApexFormatter.speedInteger(currentSpeedMPS, unit: settings.speedUnit)) \(settings.speedUnit.unitLabel)")
                        .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary)
                }

                speedCurveCanvas(points: liveCurve, color: ApexPalette.warning)
                    .frame(height: 54)

                HStack(spacing: 10) {
                    miniStat(ApexL10n.t("峰值 G", "PEAK G", lang: lang), String(format: "%.2fg", peakG))
                    miniStat(ApexL10n.t("目标", "TARGET", lang: lang), settings.preferredDragMode.displayTitle)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 165)

        default:
            VStack(spacing: 10) {
                Text(phase == .ready ? "READY" : "0.00 s")
                    .font(.system(size: 38, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle(phase == .ready ? accent : .secondary)

                Text(statusDescription(gps: gps, phase: phase))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)

                if let best = settings.personalBest(for: settings.preferredDragMode) {
                    HStack(spacing: 6) {
                        Image(systemName: "trophy.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(ApexPalette.pbGold)
                        Text(ApexL10n.t(
                            "PB \(best.mode.displayTitle): \(String(format: "%.2f s", best.elapsedSeconds))",
                            "PB \(best.mode.displayTitle): \(String(format: "%.2f s", best.elapsedSeconds))",
                            lang: lang
                        ))
                        .font(.system(size: 11, weight: .bold).monospacedDigit())
                        .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(ApexPalette.pbGold.opacity(0.10), in: Capsule())
                    .overlay(Capsule().strokeBorder(ApexPalette.pbGold.opacity(0.28), lineWidth: 0.5))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 165)
        }
    }

    private func statusDescription(gps: ApexGPSSnapshot, phase: ApexDragPhase) -> String {
        if !gps.hasFix {
            return ApexL10n.t("正在等待室外 GPS 卫星锁定…", "Waiting for clear outdoor GPS lock…", lang: lang)
        }
        switch phase {
        case .ready:
            return settings.preferredDragMode.isAcceleration
                ? ApexL10n.t("五灯全亮！踩下油门起步即刻自动开表。", "5 Lights Ready! Accelerate to launch automatically.", lang: lang)
                : ApexL10n.t("制动待命！穿过 100 km/h 减速即自动计时。", "Ready! Brake through 100 km/h to capture.", lang: lang)
        case .arming:
            return ApexL10n.t("检测到平稳静止，保持 1 秒激活五灯就绪…", "Hold steady for 1 second to arm…", lang: lang)
        default:
            switch settings.preferredDragMode {
            case .sixtyTo120:
                return ApexL10n.t("车速降至 58 km/h 以下进入待命，随后加速穿过 60 即计时。", "Drop below 58 km/h to arm, then accelerate past 60.", lang: lang)
            case .brake100To0:
                return ApexL10n.t("加速至 103 km/h 以上进入待命，重刹穿过 100 即计时。", "Exceed 103 km/h to arm, then brake past 100 km/h.", lang: lang)
            default:
                return ApexL10n.t("停稳车辆（< 1 km/h）后将自动点亮五灯进入待命。", "Come to a complete stop (< 1 km/h) to auto-arm.", lang: lang)
            }
        }
    }

    private func miniStat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func speedCurveCanvas(points: [ApexSpeedPoint], color: Color) -> some View {
        Canvas { context, size in
            // 精密背景横线参考格
            for frac in [0.33, 0.66] {
                let y = size.height * CGFloat(frac)
                var grid = Path()
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(grid, with: .color(Color.white.opacity(0.07)), style: StrokeStyle(lineWidth: 0.6, dash: [3, 3]))
            }

            guard points.count >= 2 else { return }
            let maxT = max(0.5, points.map(\.timeSeconds).max() ?? 1.0)
            let maxV = max(40.0, points.map(\.speedKMH).max() ?? 100.0)

            var line = Path()
            var fill = Path()
            for (idx, pt) in points.enumerated() {
                let x = CGFloat(pt.timeSeconds / maxT) * size.width
                let y = size.height - CGFloat(pt.speedKMH / maxV) * (size.height * 0.88) - 2
                if idx == 0 {
                    line.move(to: CGPoint(x: x, y: y))
                    fill.move(to: CGPoint(x: x, y: size.height))
                    fill.addLine(to: CGPoint(x: x, y: y))
                } else {
                    line.addLine(to: CGPoint(x: x, y: y))
                    fill.addLine(to: CGPoint(x: x, y: y))
                }
            }
            if let last = points.last {
                let endX = CGFloat(last.timeSeconds / maxT) * size.width
                let endY = size.height - CGFloat(last.speedKMH / maxV) * (size.height * 0.88) - 2
                fill.addLine(to: CGPoint(x: endX, y: size.height))
                fill.closeSubpath()

                context.fill(
                    fill,
                    with: .linearGradient(
                        Gradient(colors: [color.opacity(0.30), color.opacity(0.01)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
                context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                context.fill(
                    Path(ellipseIn: CGRect(x: endX - 3.5, y: endY - 3.5, width: 7, height: 7)),
                    with: .color(color)
                )
            }
        }
        .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
