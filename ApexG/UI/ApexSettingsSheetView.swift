import SwiftUI

/// 设置、G值阈值提醒、CarPlay 联动自动化指南与历史成绩管理 Sheet
public struct ApexSettingsSheetView: View {
    @ObservedObject public var settings: ApexSettings
    @ObservedObject public var coordinator: ApexTelemetryCoordinator
    public let onSelectShareRecord: (ApexDragRunRecord) -> Void
    @Environment(\.dismiss) private var dismiss

    public init(
        settings: ApexSettings,
        coordinator: ApexTelemetryCoordinator,
        onSelectShareRecord: @escaping (ApexDragRunRecord) -> Void
    ) {
        self.settings = settings
        self.coordinator = coordinator
        self.onSelectShareRecord = onSelectShareRecord
    }

    public var body: some View {
        let lang = settings.resolvedLanguage
        let accent = ApexPalette.accent(for: settings.theme)

        NavigationStack {
            List {
                Section(ApexL10n.t("赛道仪表面色", "Cockpit Theme", lang: lang)) {
                    ForEach(ApexColorTheme.allCases) { theme in
                        let themeColor = ApexPalette.accent(for: theme)
                        Button {
                            settings.theme = theme
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(themeColor)
                                        .frame(width: 16, height: 16)
                                    Circle()
                                        .stroke(themeColor.opacity(0.45), lineWidth: 2)
                                        .frame(width: 22, height: 22)
                                }
                                Text(ApexL10n.themeTitle(theme, lang: lang))
                                    .foregroundStyle(.primary)
                                Spacer()
                                if settings.theme == theme {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(themeColor)
                                }
                            }
                        }
                    }
                }

                Section(ApexL10n.t("驾驶舱与遥测阈值", "Cockpit & Telemetry", lang: lang)) {
                    Picker(ApexL10n.t("速度单位", "Speed Unit", lang: lang), selection: $settings.speedUnit) {
                        ForEach(ApexSpeedUnit.allCases) { unit in
                            Text(unit.unitLabel).tag(unit)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(ApexL10n.t("G 值过载脉冲提醒", "G-Load Alert Threshold", lang: lang))
                            Spacer()
                            Text(String(format: "%.2f g", settings.gAlertThreshold))
                                .font(.system(size: 13, weight: .bold).monospacedDigit())
                                .foregroundStyle(accent)
                        }
                        Slider(value: $settings.gAlertThreshold, in: 0.40...1.50, step: 0.05)
                            .tint(accent)
                    }

                    Toggle(ApexL10n.t("CarPlay 副屏常亮（禁止休眠）", "Keep Screen Awake (CarPlay Sub-Screen)", lang: lang), isOn: $settings.keepScreenAwake)
                    Toggle(ApexL10n.t("OLED 防烧屏像素微移", "OLED Anti Burn-In Shift", lang: lang), isOn: $settings.enableBurnInShift)
                    Toggle(ApexL10n.t("测速完成自动语音播报", "Voice Announce Results", lang: lang), isOn: $settings.enableVoiceAnnouncer)

                    Picker(ApexL10n.t("界面语言", "Language", lang: lang), selection: $settings.languagePreference) {
                        Text(ApexL10n.t("跟随系统", "System", lang: lang)).tag(ApexLanguagePreference.system)
                        Text("简体中文").tag(ApexLanguagePreference.zhHans)
                        Text("English").tag(ApexLanguagePreference.en)
                    }
                }

                Section(ApexL10n.t("CarPlay 上车自动亮屏副屏设置", "Auto-Launch with CarPlay", lang: lang)) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(
                            ApexL10n.t(
                                "1. 打开 iPhone 系统「快捷指令」App → 底部「自动化」→ 右上角「+」\n2. 选择「CarPlay 车载」→ 选择「已连接」并勾选「立即运行」\n3. 添加操作「打开 App → ApexG」\n完成后每次上车连上 CarPlay，支架上的手机都会自动变身副屏驾驶舱，且语音播报会自动闪避音乐而不打断播放。",
                                "1. Open Apple Shortcuts → Automation → Tap +\n2. Choose CarPlay → When Connected → Run Immediately\n3. Add Action: Open App → ApexG\nYour mounted iPhone will automatically launch as a secondary cockpit alongside CarPlay.",
                                lang: lang
                            )
                        )
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 4)
                }

                Section(ApexL10n.t("零轨迹隐私承诺", "Zero-Track Privacy", lang: lang)) {
                    Text(
                        ApexL10n.t(
                            "ApexG 完全离线运行：零联网权限、零广告追踪、不保存任何经纬度路线历史，所有坐标与速度均仅在内存中实时计算。",
                            "ApexG runs 100% offline with zero network calls, zero ads, and zero coordinate history saved to disk.",
                            lang: lang
                        )
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }

                Section {
                    if settings.runRecords.isEmpty {
                        Text(ApexL10n.t("暂无本机实测成绩记录", "No recorded runs yet", lang: lang))
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(settings.runRecords) { record in
                            Button {
                                onSelectShareRecord(record)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(ApexL10n.dragModeTitle(record.mode, lang: lang))
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(.primary)
                                            if !record.isSlopeValid {
                                                Text(ApexL10n.t("坡度偏斜", "SLOPE", lang: lang))
                                                    .font(.system(size: 9, weight: .bold))
                                                    .foregroundStyle(ApexPalette.warning)
                                            }
                                        }
                                        Text("\(ApexFormatter.gValue(record.peakG)) · \(ApexFormatter.grade(record.slopePercent))")
                                            .font(.system(size: 10.5).monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(String(format: "%.2f s", record.elapsedSeconds))
                                        .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                                        .foregroundStyle(record.isSlopeValid ? accent : ApexPalette.warning)
                                }
                            }
                        }
                        .onDelete { offsets in
                            let ids = Set(offsets.compactMap { settings.runRecords.indices.contains($0) ? settings.runRecords[$0].id : nil })
                            settings.deleteRunRecords(ids: ids)
                        }

                        Button(role: .destructive) {
                            settings.clearRunRecords()
                        } label: {
                            Text(ApexL10n.t("清空所有测速记录", "Clear All Records", lang: lang))
                        }
                    }
                } header: {
                    Text(ApexL10n.t("本机测速历史（零位置保存）", "Local Run History (Zero Location Stored)", lang: lang))
                }
            }
            .navigationTitle(ApexL10n.t("驾驶舱偏好与 CarPlay", "Cockpit & CarPlay", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ApexL10n.t("完成", "Done", lang: lang)) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
