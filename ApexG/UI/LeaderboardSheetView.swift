import SwiftUI

/// 独立 PB 性能榜单与历史战绩视图（按测速模式筛选 + 置顶 Personal Best + 一键战报分享）
public struct LeaderboardSheetView: View {
    @ObservedObject public var settings: ApexSettings
    public let onSelectShareRecord: (ApexDragRunRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedMode: ApexDragMode

    public init(
        settings: ApexSettings,
        onSelectShareRecord: @escaping (ApexDragRunRecord) -> Void
    ) {
        self.settings = settings
        self.onSelectShareRecord = onSelectShareRecord
        _selectedMode = State(initialValue: settings.preferredDragMode)
    }

    public var body: some View {
        let lang = settings.resolvedLanguage
        let accent = ApexPalette.accent(for: settings.theme)
        let filtered = settings.runRecords.filter { $0.mode == selectedMode }
        let pb = settings.personalBest(for: selectedMode)

        NavigationStack {
            ZStack {
                ApexPalette.oledBlack.ignoresSafeArea()

                VStack(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(ApexDragMode.allCases) { mode in
                                let isSel = mode == selectedMode
                                Button {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        selectedMode = mode
                                    }
                                } label: {
                                    Text(ApexL10n.dragModeTitle(mode, lang: lang))
                                        .font(.system(size: 12, weight: isSel ? .bold : .medium))
                                        .foregroundStyle(isSel ? Color.black : Color.secondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(isSel ? accent : Color.white.opacity(0.08), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.top, 8)

                    if let pb {
                        personalBestHeroCard(pb: pb, accent: accent, lang: lang)
                            .padding(.horizontal, 16)
                    }

                    if filtered.isEmpty {
                        Spacer()
                        VStack(spacing: 8) {
                            Image(systemName: "flag.checkered")
                                .font(.system(size: 32, weight: .semibold))
                                .foregroundStyle(.secondary.opacity(0.6))
                            Text(ApexL10n.t("该模式暂无实测成绩", "No recorded runs for this mode yet", lang: lang))
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    } else {
                        List {
                            ForEach(filtered) { record in
                                Button {
                                    onSelectShareRecord(record)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(Self.dateFormatter.string(from: record.createdAt))
                                                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                                    .foregroundStyle(.primary)
                                                if pb?.id == record.id {
                                                    ApexStatusPill("PB", tint: ApexPalette.pbGold)
                                                }
                                                if !record.isSlopeValid {
                                                    ApexStatusPill(ApexL10n.t("坡度偏斜", "SLOPE", lang: lang), tint: ApexPalette.warning)
                                                }
                                            }
                                            Text("\(ApexFormatter.gValue(record.peakG)) · \(ApexFormatter.distance(record.distanceMeters)) · \(ApexFormatter.grade(record.slopePercent))")
                                                .font(.system(size: 10.5).monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(String(format: "%.2f s", record.elapsedSeconds))
                                            .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                                            .foregroundStyle(record.isSlopeValid ? accent : ApexPalette.warning)
                                    }
                                    .padding(.vertical, 4)
                                }
                                .listRowBackground(ApexPalette.cardFillTop)
                            }
                            .onDelete { offsets in
                                let ids = Set(offsets.compactMap { filtered.indices.contains($0) ? filtered[$0].id : nil })
                                settings.deleteRunRecords(ids: ids)
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .navigationTitle(ApexL10n.t("PB 性能榜单", "Personal Best Leaderboard", lang: lang))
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

    private func personalBestHeroCard(pb: ApexDragRunRecord, accent: Color, lang: ApexResolvedLanguage) -> some View {
        Button {
            onSelectShareRecord(pb)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    ApexStatusPill("PERSONAL BEST", tint: ApexPalette.pbGold, icon: "trophy.fill")
                    Spacer()
                    Text(Self.dateFormatter.string(from: pb.createdAt))
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(String(format: "%.2f", pb.elapsedSeconds))
                        .font(.system(size: 42, weight: .black, design: .rounded).monospacedDigit())
                        .foregroundStyle(ApexPalette.pbGold)
                    Text("sec")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Label(ApexL10n.t("生成战报", "Share", lang: lang), systemImage: "square.and.arrow.up")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(accent, in: Capsule())
                }
            }
        }
        .buttonStyle(.plain)
        .apexCard(highlightBorder: ApexPalette.pbGold)
    }

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm"
        return df
    }()
}
