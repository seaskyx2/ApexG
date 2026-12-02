import Combine
import Foundation

@MainActor
public final class ApexSettings: ObservableObject {
    private enum Keys {
        static let theme = "apex.theme"
        static let speedUnit = "apex.speedUnit"
        static let keepScreenAwake = "apex.keepScreenAwake"
        static let enableVoice = "apex.enableVoice"
        static let enableBurnInShift = "apex.enableBurnInShift"
        static let language = "apex.language"
        static let dragMode = "apex.dragMode"
        static let instrumentMode = "apex.instrumentMode"
        static let gAlertThreshold = "apex.gAlertThreshold"
        static let records = "apex.runRecords"
    }

    private let defaults: UserDefaults

    @Published public var theme: ApexColorTheme {
        didSet { defaults.set(theme.rawValue, forKey: Keys.theme) }
    }
    @Published public var speedUnit: ApexSpeedUnit {
        didSet { defaults.set(speedUnit.rawValue, forKey: Keys.speedUnit) }
    }
    @Published public var keepScreenAwake: Bool {
        didSet { defaults.set(keepScreenAwake, forKey: Keys.keepScreenAwake) }
    }
    @Published public var enableVoiceAnnouncer: Bool {
        didSet { defaults.set(enableVoiceAnnouncer, forKey: Keys.enableVoice) }
    }
    @Published public var enableBurnInShift: Bool {
        didSet { defaults.set(enableBurnInShift, forKey: Keys.enableBurnInShift) }
    }
    @Published public var languagePreference: ApexLanguagePreference {
        didSet { defaults.set(languagePreference.rawValue, forKey: Keys.language) }
    }
    @Published public var preferredDragMode: ApexDragMode {
        didSet { defaults.set(preferredDragMode.rawValue, forKey: Keys.dragMode) }
    }
    @Published public var preferredInstrumentMode: ApexInstrumentMode {
        didSet { defaults.set(preferredInstrumentMode.rawValue, forKey: Keys.instrumentMode) }
    }
    @Published public var gAlertThreshold: Double {
        didSet {
            let clamped = Self.clampAlertThreshold(gAlertThreshold)
            if clamped != gAlertThreshold {
                gAlertThreshold = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.gAlertThreshold)
        }
    }
    @Published public private(set) var runRecords: [ApexDragRunRecord]

    public var resolvedLanguage: ApexResolvedLanguage {
        switch languagePreference {
        case .zhHans: return .zhHans
        case .en: return .en
        case .system:
            let preferred = Locale.preferredLanguages.first ?? "zh"
            return preferred.hasPrefix("zh") ? .zhHans : .en
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.theme = ApexColorTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .trackGreen
        self.speedUnit = ApexSpeedUnit(rawValue: defaults.string(forKey: Keys.speedUnit) ?? "") ?? .kmh
        self.keepScreenAwake = defaults.object(forKey: Keys.keepScreenAwake) as? Bool ?? true
        self.enableVoiceAnnouncer = defaults.object(forKey: Keys.enableVoice) as? Bool ?? true
        self.enableBurnInShift = defaults.object(forKey: Keys.enableBurnInShift) as? Bool ?? true
        self.languagePreference = ApexLanguagePreference(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .system
        self.preferredDragMode = ApexDragMode(rawValue: defaults.string(forKey: Keys.dragMode) ?? "") ?? .zeroTo100
        self.preferredInstrumentMode = ApexInstrumentMode(rawValue: defaults.string(forKey: Keys.instrumentMode) ?? "") ?? .gForce
        let rawAlert = defaults.object(forKey: Keys.gAlertThreshold) as? Double ?? 0.85
        self.gAlertThreshold = Self.clampAlertThreshold(rawAlert)

        if let data = defaults.data(forKey: Keys.records),
           let decoded = try? JSONDecoder().decode([ApexDragRunRecord].self, from: data) {
            self.runRecords = decoded
        } else {
            self.runRecords = []
        }
    }

    public static func clampAlertThreshold(_ value: Double) -> Double {
        guard value.isFinite else { return 0.85 }
        return max(0.40, min(1.50, value))
    }

    public func personalBest(for mode: ApexDragMode) -> ApexDragRunRecord? {
        runRecords
            .filter { $0.mode == mode && $0.isSlopeValid && $0.elapsedSeconds.isFinite && $0.elapsedSeconds > 0 }
            .min(by: { $0.elapsedSeconds < $1.elapsedSeconds })
    }

    public func isNewPersonalBest(_ candidate: ApexDragRunRecord) -> Bool {
        guard candidate.isSlopeValid, candidate.elapsedSeconds.isFinite, candidate.elapsedSeconds > 0 else { return false }
        guard let existing = personalBest(for: candidate.mode) else { return true }
        return candidate.elapsedSeconds < existing.elapsedSeconds
    }

    public func appendRunRecord(_ record: ApexDragRunRecord) {
        var next = [record] + runRecords
        if next.count > 30 {
            // 截断超过 30 条时保留各模式当前 PB 不被淘汰
            var pbIDs = Set<UUID>()
            for mode in ApexDragMode.allCases {
                if let best = next
                    .filter({ $0.mode == mode && $0.isSlopeValid && $0.elapsedSeconds.isFinite && $0.elapsedSeconds > 0 })
                    .min(by: { $0.elapsedSeconds < $1.elapsedSeconds }) {
                    pbIDs.insert(best.id)
                }
            }
            var kept: [ApexDragRunRecord] = []
            for item in next {
                if kept.count < 30 || pbIDs.contains(item.id) {
                    kept.append(item)
                }
            }
            if kept.count > 30 {
                // 若附加 PB 后略超 30，剔除末尾非 PB 记录
                let overflow = kept.count - 30
                var removed = 0
                kept = kept.reversed().filter { item in
                    if removed < overflow && !pbIDs.contains(item.id) {
                        removed += 1
                        return false
                    }
                    return true
                }.reversed()
            }
            next = kept
        }
        runRecords = next
        persistRecords()
    }

    public func deleteRunRecord(id: UUID) {
        runRecords.removeAll { $0.id == id }
        persistRecords()
    }

    public func deleteRunRecords(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        runRecords.removeAll { ids.contains($0.id) }
        persistRecords()
    }

    public func clearRunRecords() {
        runRecords.removeAll()
        persistRecords()
    }

    private func persistRecords() {
        if let data = try? JSONEncoder().encode(runRecords) {
            defaults.set(data, forKey: Keys.records)
        }
    }
}
