import Foundation

public enum ApexL10n {
    public static func t(_ zh: String, _ en: String, lang: ApexResolvedLanguage) -> String {
        lang == .zhHans ? zh : en
    }

    public static func themeTitle(_ theme: ApexColorTheme, lang: ApexResolvedLanguage) -> String {
        switch theme {
        case .trackGreen: return t("保时捷赛道绿", "GT3 Track Green", lang: lang)
        case .bmwAmber: return t("经典琥珀橙", "Motorsport Amber", lang: lang)
        case .crimson: return t("赛道竞速红", "RS Crimson Red", lang: lang)
        case .iceWhite: return t("极简冰白", "Alpine Ice White", lang: lang)
        }
    }

    public static func instrumentTitle(_ mode: ApexInstrumentMode, lang: ApexResolvedLanguage) -> String {
        switch mode {
        case .gForce: return t("G值球", "G-Force", lang: lang)
        case .dragTimer: return t("测速仪", "Drag Timer", lang: lang)
        case .attitude: return t("姿态仪", "Attitude", lang: lang)
        }
    }

    public static func dragModeTitle(_ mode: ApexDragMode, lang: ApexResolvedLanguage) -> String {
        switch mode {
        case .zeroTo100: return "0–100"
        case .zeroTo60: return "0–60"
        case .zeroTo60MPH: return "0–60 mph"
        case .sixtyTo120: return "60–120"
        case .brake100To0: return t("100–0 刹停", "100–0 Brake", lang: lang)
        }
    }
}

public enum ApexFormatter {
    public static func speedInteger(_ speedMPS: Double, unit: ApexSpeedUnit) -> String {
        let converted = unit.convert(speedMPS: speedMPS)
        let rounded = Int(converted.rounded())
        return "\(max(0, rounded))"
    }

    public static func duration(_ seconds: TimeInterval) -> String {
        let safe = max(0, Int(seconds.isFinite ? seconds : 0))
        let h = safe / 3600
        let m = (safe % 3600) / 60
        let s = safe % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    public static func distance(_ meters: Double) -> String {
        let safe = max(0, meters.isFinite ? meters : 0)
        if safe >= 1000 {
            return String(format: "%.1f km", safe / 1000.0)
        }
        return "\(Int(safe.rounded())) m"
    }

    public static func altitude(_ meters: Double) -> String {
        guard meters.isFinite else { return "-- m" }
        return "\(Int(meters.rounded())) m"
    }

    public static func grade(_ percent: Double) -> String {
        guard percent.isFinite else { return "0.0%" }
        return String(format: "%+.1f%%", percent)
    }

    public static func gValue(_ g: Double) -> String {
        guard g.isFinite else { return "0.00g" }
        return String(format: "%.2fg", g)
    }
}
