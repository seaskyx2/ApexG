import Foundation

public enum ApexResolvedLanguage: String, Sendable, Equatable {
    case zhHans = "zh-Hans"
    case en = "en"
}

public enum ApexLanguagePreference: String, CaseIterable, Codable, Identifiable, Sendable {
    case system
    case zhHans
    case en

    public var id: String { rawValue }
}

public enum ApexColorTheme: String, CaseIterable, Codable, Identifiable, Sendable {
    case trackGreen
    case bmwAmber
    case crimson
    case iceWhite

    public var id: String { rawValue }
}

public enum ApexInstrumentMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case gForce
    case dragTimer
    case attitude

    public var id: String { rawValue }
}

public enum ApexDragMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case zeroTo100
    case zeroTo60
    case zeroTo60MPH
    case sixtyTo120
    case brake100To0

    public var id: String { rawValue }

    public var isAcceleration: Bool {
        self != .brake100To0
    }

    public var isStandstillStart: Bool {
        switch self {
        case .zeroTo100, .zeroTo60, .zeroTo60MPH:
            return true
        case .sixtyTo120, .brake100To0:
            return false
        }
    }

    public var startSpeedMPS: Double {
        switch self {
        case .zeroTo100, .zeroTo60, .zeroTo60MPH: return 0
        case .sixtyTo120: return 60.0 / 3.6
        case .brake100To0: return 100.0 / 3.6
        }
    }

    public var targetSpeedMPS: Double {
        switch self {
        case .zeroTo100: return 100.0 / 3.6
        case .zeroTo60: return 60.0 / 3.6
        case .zeroTo60MPH: return 60.0 * 0.44704 // 26.8224 m/s (96.56 km/h)
        case .sixtyTo120: return 120.0 / 3.6
        case .brake100To0: return 0.5 // ~1.8 km/h 视为刹停终点（避免 GPS 低速漂移挂起）
        }
    }

    public var unitBadge: String {
        switch self {
        case .zeroTo60MPH: return "mph"
        case .zeroTo100, .zeroTo60, .sixtyTo120, .brake100To0: return "km/h"
        }
    }

    public var displayTitle: String {
        switch self {
        case .zeroTo100: return "0–100"
        case .zeroTo60: return "0–60"
        case .zeroTo60MPH: return "0–60 mph"
        case .sixtyTo120: return "60–120"
        case .brake100To0: return "100–0"
        }
    }
}

public enum ApexSpeedUnit: String, CaseIterable, Codable, Identifiable, Sendable {
    case kmh
    case mph

    public var id: String { rawValue }

    public var unitLabel: String {
        switch self {
        case .kmh: return "km/h"
        case .mph: return "mph"
        }
    }

    public func convert(speedMPS: Double) -> Double {
        let clamped = max(0, speedMPS.isFinite ? speedMPS : 0)
        switch self {
        case .kmh: return clamped * 3.6
        case .mph: return clamped * 2.2369362920544
        }
    }
}

public enum ApexLocationAuthState: String, Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

public struct ApexMotionSnapshot: Sendable, Equatable {
    public var isAvailable: Bool
    public var isCalibrated: Bool
    public var isFlatMount: Bool
    public var longitudinalG: Double // + 加速 / - 刹车
    public var lateralG: Double      // + 右拐 / - 左拐
    public var verticalG: Double
    public var peakAccelG: Double
    public var peakBrakeG: Double    // 正值储存最大制动 G
    public var peakLeftG: Double     // 正值储存最大左转 G
    public var peakRightG: Double    // 正值储存最大右转 G
    public var pitchDegrees: Double  // 抬头 + / 低头 -
    public var rollDegrees: Double   // 右倾 + / 左倾 -
    public var peakPitchUpDeg: Double
    public var peakPitchDownDeg: Double // 正值储存最大俯冲角
    public var peakRollLeftDeg: Double  // 正值储存最大左倾角
    public var peakRollRightDeg: Double // 正值储存最大右倾角

    public var combinedG: Double {
        let g = hypot(longitudinalG, lateralG)
        return g.isFinite ? g : 0
    }

    public static let empty = ApexMotionSnapshot(
        isAvailable: false,
        isCalibrated: false,
        isFlatMount: false,
        longitudinalG: 0,
        lateralG: 0,
        verticalG: 0,
        peakAccelG: 0,
        peakBrakeG: 0,
        peakLeftG: 0,
        peakRightG: 0,
        pitchDegrees: 0,
        rollDegrees: 0,
        peakPitchUpDeg: 0,
        peakPitchDownDeg: 0,
        peakRollLeftDeg: 0,
        peakRollRightDeg: 0
    )

    public init(
        isAvailable: Bool,
        isCalibrated: Bool,
        isFlatMount: Bool,
        longitudinalG: Double,
        lateralG: Double,
        verticalG: Double,
        peakAccelG: Double,
        peakBrakeG: Double,
        peakLeftG: Double,
        peakRightG: Double,
        pitchDegrees: Double,
        rollDegrees: Double,
        peakPitchUpDeg: Double = 0,
        peakPitchDownDeg: Double = 0,
        peakRollLeftDeg: Double = 0,
        peakRollRightDeg: Double = 0
    ) {
        self.isAvailable = isAvailable
        self.isCalibrated = isCalibrated
        self.isFlatMount = isFlatMount
        self.longitudinalG = longitudinalG
        self.lateralG = lateralG
        self.verticalG = verticalG
        self.peakAccelG = peakAccelG
        self.peakBrakeG = peakBrakeG
        self.peakLeftG = peakLeftG
        self.peakRightG = peakRightG
        self.pitchDegrees = pitchDegrees
        self.rollDegrees = rollDegrees
        self.peakPitchUpDeg = peakPitchUpDeg
        self.peakPitchDownDeg = peakPitchDownDeg
        self.peakRollLeftDeg = peakRollLeftDeg
        self.peakRollRightDeg = peakRollRightDeg
    }
}

public struct ApexGPSSnapshot: Sendable, Equatable {
    public var authState: ApexLocationAuthState
    public var isRunning: Bool
    public var hasFix: Bool
    public var speedMPS: Double
    public var speedAccuracyMPS: Double
    public var altitudeMeters: Double
    public var horizontalAccuracyMeters: Double
    public var verticalAccuracyMeters: Double
    public var gradePercent: Double
    public var timestampUptime: TimeInterval

    public var hasValidAltitude: Bool {
        verticalAccuracyMeters >= 0 && verticalAccuracyMeters <= 25.0 && altitudeMeters.isFinite
    }

    public static let empty = ApexGPSSnapshot(
        authState: .notDetermined,
        isRunning: false,
        hasFix: false,
        speedMPS: 0,
        speedAccuracyMPS: -1,
        altitudeMeters: 0,
        horizontalAccuracyMeters: -1,
        verticalAccuracyMeters: -1,
        gradePercent: 0,
        timestampUptime: 0
    )

    public init(
        authState: ApexLocationAuthState,
        isRunning: Bool,
        hasFix: Bool,
        speedMPS: Double,
        speedAccuracyMPS: Double,
        altitudeMeters: Double,
        horizontalAccuracyMeters: Double,
        verticalAccuracyMeters: Double = 5.0,
        gradePercent: Double,
        timestampUptime: TimeInterval
    ) {
        self.authState = authState
        self.isRunning = isRunning
        self.hasFix = hasFix
        self.speedMPS = speedMPS
        self.speedAccuracyMPS = speedAccuracyMPS
        self.altitudeMeters = altitudeMeters
        self.horizontalAccuracyMeters = horizontalAccuracyMeters
        self.verticalAccuracyMeters = verticalAccuracyMeters
        self.gradePercent = gradePercent
        self.timestampUptime = timestampUptime
    }
}

public struct ApexTripSummary: Sendable, Equatable {
    public var durationSeconds: TimeInterval
    public var distanceMeters: Double
    public var maxSpeedMPS: Double
    public var averageSpeedMPS: Double
    public var elevationGainMeters: Double

    public static let empty = ApexTripSummary(
        durationSeconds: 0,
        distanceMeters: 0,
        maxSpeedMPS: 0,
        averageSpeedMPS: 0,
        elevationGainMeters: 0
    )

    public init(
        durationSeconds: TimeInterval,
        distanceMeters: Double,
        maxSpeedMPS: Double,
        averageSpeedMPS: Double,
        elevationGainMeters: Double
    ) {
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.maxSpeedMPS = maxSpeedMPS
        self.averageSpeedMPS = averageSpeedMPS
        self.elevationGainMeters = elevationGainMeters
    }
}

public struct ApexSpeedPoint: Codable, Sendable, Equatable, Identifiable {
    public var id: Double { timeSeconds }
    public let timeSeconds: Double
    public let speedKMH: Double

    public init(timeSeconds: Double, speedKMH: Double) {
        self.timeSeconds = timeSeconds
        self.speedKMH = speedKMH
    }
}

public struct ApexDragRunRecord: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let createdAt: Date
    public let mode: ApexDragMode
    public let elapsedSeconds: Double
    public let split0To60Seconds: Double?
    public let distanceMeters: Double
    public let peakG: Double
    public let slopePercent: Double
    public let isSlopeValid: Bool
    public let speedCurve: [ApexSpeedPoint]

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        mode: ApexDragMode,
        elapsedSeconds: Double,
        split0To60Seconds: Double?,
        distanceMeters: Double,
        peakG: Double,
        slopePercent: Double,
        isSlopeValid: Bool,
        speedCurve: [ApexSpeedPoint]
    ) {
        self.id = id
        self.createdAt = createdAt
        self.mode = mode
        self.elapsedSeconds = elapsedSeconds
        self.split0To60Seconds = split0To60Seconds
        self.distanceMeters = distanceMeters
        self.peakG = peakG
        self.slopePercent = slopePercent
        self.isSlopeValid = isSlopeValid
        self.speedCurve = speedCurve
    }
}

public enum ApexDragPhase: Equatable, Sendable {
    case idle
    case arming
    case ready
    case running(elapsedSeconds: Double, currentSpeedMPS: Double, peakG: Double, liveCurve: [ApexSpeedPoint])
    case finished(ApexDragRunRecord)
}
