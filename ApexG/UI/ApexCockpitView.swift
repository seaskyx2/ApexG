import SwiftUI

/// ApexG 主驾驶舱视图（iPad 三位一体宽屏 + iPhone 横屏双表盘 + 竖屏紧凑副屏 + 夜间暗屏 + 全屏 HUD 镜像）
public struct ApexCockpitView: View {
    @ObservedObject public var coordinator: ApexTelemetryCoordinator
    @ObservedObject public var settings: ApexSettings

    @State private var showSettings = false
    @State private var showLeaderboard = false
    @State private var pendingShareRecord: ApexDragRunRecord?
    @State private var sharingRecord: ApexDragRunRecord?

    public init(coordinator: ApexTelemetryCoordinator, settings: ApexSettings) {
        self.coordinator = coordinator
        self.settings = settings
    }

    public var body: some View {
        let lang = settings.resolvedLanguage
        let accent = ApexPalette.accent(for: settings.theme)

        ZStack {
            ApexPalette.oledBlack.ignoresSafeArea()

            if coordinator.isHUDMode {
                HUDMirrorView(coordinator: coordinator, motionStream: coordinator.motionStream, settings: settings) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        coordinator.setHUDMode(false)
                    }
                }
            } else if coordinator.isStealthMode {
                StealthCruiseView(coordinator: coordinator, motionStream: coordinator.motionStream, settings: settings) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        coordinator.setStealthMode(false)
                    }
                }
            } else {
                GeometryReader { geo in
                    let isLandscape = geo.size.width > geo.size.height * 1.1
                    let isWideTriptych = isLandscape && geo.size.width >= 900

                    VStack(spacing: ApexLayout.gridGap) {
                        topControlBar(lang: lang, accent: accent)

                        if isWideTriptych {
                            wideTriptychCockpit(lang: lang, accent: accent)
                        } else if isLandscape {
                            landscapeDualCockpit(lang: lang, accent: accent)
                        } else {
                            portraitCockpit(lang: lang, accent: accent)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .offset(coordinator.burnInOffset)
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings, onDismiss: presentPendingShareIfAny) {
            ApexSettingsSheetView(
                settings: settings,
                coordinator: coordinator,
                onSelectShareRecord: { rec in
                    pendingShareRecord = rec
                    showSettings = false
                }
            )
        }
        .sheet(isPresented: $showLeaderboard, onDismiss: presentPendingShareIfAny) {
            LeaderboardSheetView(
                settings: settings,
                onSelectShareRecord: { rec in
                    pendingShareRecord = rec
                    showLeaderboard = false
                }
            )
        }
        .sheet(item: $sharingRecord) { record in
            let isPB = settings.personalBest(for: record.mode)?.id == record.id
            RunResultShareSheet(
                record: record,
                theme: settings.theme,
                lang: lang,
                isNewPersonalBest: isPB
            )
        }
    }

    private func presentPendingShareIfAny() {
        if let pending = pendingShareRecord {
            pendingShareRecord = nil
            sharingRecord = pending
        }
    }

    // MARK: - Top Control Bar

    private func topControlBar(lang: ApexResolvedLanguage, accent: Color) -> some View {
        let gps = coordinator.gpsSnapshot

        return HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(gps.isRunning ? (gps.hasFix ? accent : ApexPalette.warning) : Color.secondary.opacity(0.45))
                    .frame(width: 7, height: 7)
                    .shadow(color: gps.isRunning && gps.hasFix ? accent.opacity(0.6) : .clear, radius: 4)
                Text("ApexG")
                    .font(.system(size: 16.5, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                if gps.isRunning {
                    Text(gps.hasFix ? ApexL10n.t("GPS 在线", "GPS LOCK", lang: lang) : ApexL10n.t("搜星中", "SEARCH", lang: lang))
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(gps.hasFix ? accent : ApexPalette.warning)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background((gps.hasFix ? accent : ApexPalette.warning).opacity(0.14), in: Capsule())
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 5.5) {
                // 按需 GPS 副屏开关
                Button {
                    if gps.isRunning {
                        coordinator.disableGPSSubDisplay()
                    } else {
                        coordinator.enableGPSSubDisplay()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: gps.isRunning ? "location.fill" : "location.slash")
                            .font(.system(size: 10.5, weight: .bold))
                        Text(gps.isRunning ? "GPS" : ApexL10n.t("开启 GPS", "GPS OFF", lang: lang))
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(gps.isRunning ? .black : .primary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(gps.isRunning ? accent : Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)

                // 夜间暗屏巡航
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        coordinator.setStealthMode(true)
                    }
                } label: {
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 29, height: 29)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ApexL10n.t("夜间暗屏巡航", "Stealth Cruise", lang: lang))

                // 挡风玻璃 HUD 镜像按钮
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        coordinator.setHUDMode(true)
                    }
                } label: {
                    Text("HUD")
                        .font(.system(size: 9.5, weight: .black))
                        .foregroundStyle(.primary)
                        .frame(height: 29)
                        .padding(.horizontal, 7.5)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)

                // PB 性能榜单
                Button {
                    showLeaderboard = true
                } label: {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(settings.runRecords.isEmpty ? Color.secondary : ApexPalette.pbGold)
                        .frame(width: 29, height: 29)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ApexL10n.t("PB 性能榜单", "Leaderboard", lang: lang))

                // 设置
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 29, height: 29)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ApexL10n.t("设置", "Settings", lang: lang))
            }
        }
    }

    // MARK: - Responsive Layouts

    private func wideTriptychCockpit(lang: ApexResolvedLanguage, accent: Color) -> some View {
        HStack(alignment: .top, spacing: ApexLayout.gridGap) {
            VStack(spacing: ApexLayout.gridGap) {
                speedHeroCard(lang: lang, accent: accent, heroFontSize: 82)
                tripBarCard(lang: lang, accent: accent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            GForceDialView(
                motionStream: coordinator.motionStream,
                accent: accent,
                lang: lang,
                isOverloadActive: coordinator.isGOverloadActive,
                onCalibrateZero: { coordinator.calibrateBracketZero() },
                onResetPeaks: { coordinator.resetGForcePeaks() }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            VStack(spacing: 10) {
                ApexSegmentedControl(
                    items: [ApexInstrumentMode.dragTimer, ApexInstrumentMode.attitude],
                    selection: Binding(
                        get: { settings.preferredInstrumentMode == .attitude ? .attitude : .dragTimer },
                        set: { settings.preferredInstrumentMode = $0 }
                    ),
                    accent: accent,
                    titleProvider: { ApexL10n.instrumentTitle($0, lang: lang) }
                )
                if settings.preferredInstrumentMode == .attitude {
                    AttitudeDialView(
                        motionStream: coordinator.motionStream,
                        accent: accent,
                        lang: lang,
                        onCalibrateZero: { coordinator.calibrateBracketZero() },
                        onResetPeaks: { coordinator.resetGForcePeaks() }
                    )
                } else {
                    DragTimerPanelView(
                        coordinator: coordinator,
                        settings: settings,
                        accent: accent,
                        lang: lang,
                        onShareRecord: { rec in sharingRecord = rec }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func landscapeDualCockpit(lang: ApexResolvedLanguage, accent: Color) -> some View {
        HStack(alignment: .top, spacing: ApexLayout.gridGap) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: ApexLayout.gridGap) {
                    speedHeroCard(lang: lang, accent: accent, heroFontSize: 74)
                    tripBarCard(lang: lang, accent: accent)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    ApexSegmentedControl(
                        items: ApexInstrumentMode.allCases,
                        selection: $settings.preferredInstrumentMode,
                        accent: accent,
                        titleProvider: { ApexL10n.instrumentTitle($0, lang: lang) }
                    )

                    activeInstrumentView(lang: lang, accent: accent)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func portraitCockpit(lang: ApexResolvedLanguage, accent: Color) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: ApexLayout.gridGap) {
                speedHeroCard(lang: lang, accent: accent, heroFontSize: 66)

                ApexSegmentedControl(
                    items: ApexInstrumentMode.allCases,
                    selection: $settings.preferredInstrumentMode,
                    accent: accent,
                    titleProvider: { ApexL10n.instrumentTitle($0, lang: lang) }
                )

                activeInstrumentView(lang: lang, accent: accent)

                tripBarCard(lang: lang, accent: accent)
            }
            .padding(.bottom, 12)
        }
    }

    @ViewBuilder
    private func activeInstrumentView(lang: ApexResolvedLanguage, accent: Color) -> some View {
        switch settings.preferredInstrumentMode {
        case .gForce:
            GForceDialView(
                motionStream: coordinator.motionStream,
                accent: accent,
                lang: lang,
                isOverloadActive: coordinator.isGOverloadActive,
                onCalibrateZero: { coordinator.calibrateBracketZero() },
                onResetPeaks: { coordinator.resetGForcePeaks() }
            )
        case .dragTimer:
            DragTimerPanelView(
                coordinator: coordinator,
                settings: settings,
                accent: accent,
                lang: lang,
                onShareRecord: { rec in
                    sharingRecord = rec
                }
            )
        case .attitude:
            AttitudeDialView(
                motionStream: coordinator.motionStream,
                accent: accent,
                lang: lang,
                onCalibrateZero: { coordinator.calibrateBracketZero() },
                onResetPeaks: { coordinator.resetGForcePeaks() }
            )
        }
    }

    // MARK: - Speedometer & Trip Cards

    private func speedHeroCard(lang: ApexResolvedLanguage, accent: Color, heroFontSize: CGFloat) -> some View {
        let gps = coordinator.gpsSnapshot
        let gradeColor: Color = abs(gps.gradePercent) >= 6.0 ? ApexPalette.warning : .primary
        let speedKMH = gps.isRunning ? (gps.speedMPS * 3.6) : 0
        let ledProgress = min(1.0, max(0.0, speedKMH / 160.0))

        return VStack(spacing: 8) {
            ApexCardHeader(
                icon: "speedometer",
                title: ApexL10n.t("GPS 真实车速", "TRUE GPS SPEED", lang: lang),
                accent: accent
            ) {
                HStack(spacing: 6) {
                    if gps.isRunning && gps.hasFix && gps.horizontalAccuracyMeters > 0 {
                        Text(String(format: "±%.0fm", gps.horizontalAccuracyMeters))
                            .font(.system(size: 10, weight: .bold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        settings.speedUnit = settings.speedUnit == .kmh ? .mph : .kmh
                    } label: {
                        Text(settings.speedUnit.unitLabel.uppercased())
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            // 顶部赛车 LED 渐进速度光条（16 段）
            HStack(spacing: 3) {
                ForEach(0..<16, id: \.self) { idx in
                    let frac = Double(idx + 1) / 16.0
                    let lit = gps.isRunning && gps.hasFix && ledProgress >= frac - 0.03
                    let segColor: Color = idx >= 13 ? ApexPalette.danger : (idx >= 10 ? ApexPalette.warning : accent)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(lit ? segColor : Color.white.opacity(0.06))
                        .frame(height: 3.5)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text((gps.isRunning && gps.hasFix) ? ApexFormatter.speedInteger(gps.speedMPS, unit: settings.speedUnit) : "--")
                    .font(.system(size: heroFontSize, weight: .black, design: .rounded).monospacedDigit())
                    .foregroundStyle((gps.isRunning && gps.hasFix) ? accent : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)

                Text(settings.speedUnit.unitLabel)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.secondary)

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 4) {
                        Image(systemName: gps.gradePercent >= 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(gps.isRunning && gps.hasFix ? gradeColor : .secondary)
                        Text(gps.isRunning && gps.hasFix ? ApexFormatter.grade(gps.gradePercent) : "--%")
                            .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(gps.isRunning && gps.hasFix ? gradeColor : .secondary)
                    }
                    HStack(spacing: 4) {
                        Image(systemName: "mountain.2.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text(gps.isRunning && gps.hasFix ? ApexFormatter.altitude(gps.altitudeMeters) : "-- m")
                            .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .apexCard()
    }

    private func tripBarCard(lang: ApexResolvedLanguage, accent: Color) -> some View {
        let trip = coordinator.tripSummary

        return VStack(spacing: 8) {
            ApexCardHeader(
                icon: "road.lanes",
                title: ApexL10n.t("当次驾驶行程（零轨迹隐私）", "CURRENT TRIP (ZERO TRACK)", lang: lang),
                accent: accent
            ) {
                Button {
                    coordinator.resetTrip()
                } label: {
                    Text(ApexL10n.t("清零", "Reset", lang: lang))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                tripCell(ApexL10n.t("时长", "TIME", lang: lang), ApexFormatter.duration(trip.durationSeconds))
                tripCell(ApexL10n.t("里程", "DIST", lang: lang), ApexFormatter.distance(trip.distanceMeters))
                tripCell(ApexL10n.t("极速", "MAX", lang: lang), ApexFormatter.speedInteger(trip.maxSpeedMPS, unit: settings.speedUnit))
                tripCell(ApexL10n.t("爬升", "CLIMB", lang: lang), "\(Int(trip.elevationGainMeters.rounded()))m")
            }
        }
        .apexCard()
    }

    private func tripCell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
