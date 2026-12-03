import Foundation

/// 零外部依赖的 0–100 / 0–60 / 0–60 mph / 60–120 / 100–0 GPS + 30Hz IMU 融合自动加速测速状态机
public final class AccelerationRunEngine {
    public private(set) var mode: ApexDragMode = .zeroTo100
    public private(set) var phase: ApexDragPhase = .idle

    private var lastValidGPS: ApexGPSSnapshot?
    private var armedSinceUptime: TimeInterval?

    // 独立存储上一次可信 GPS 采样，用于 60–120 / 100–0 门槛精确过线时间插值，避免被 IMU 或低精度帧污染
    private var lastGPSSpeedMPS: Double = 0
    private var lastGPSTime: TimeInterval?

    // 运行态计时状态
    private var runStartUptime: TimeInterval = 0
    private var startAltitudeMeters: Double?
    private var distanceMeters: Double = 0
    private var estimatedSpeedMPS: Double = 0
    private var lastIMUUptime: TimeInterval?
    private var lastFusedSpeedMPS: Double = 0
    private var lastFusedTime: TimeInterval = 0
    private var highestAcceptedTimestamp: TimeInterval = 0
    private var split0To60Seconds: Double?
    private var peakG: Double = 0
    private var consecutiveLaunchFrames: Int = 0
    private var curvePoints: [ApexSpeedPoint] = []
    private var lastCurveRecordTime: TimeInterval = -1
    private var gpsConfirmedLaunch = false

    private let sixtyKMHInMPS = 60.0 / 3.6
    private let standStillThresholdMPS = 1.0 / 3.6 // < 1.0 km/h
    private let launchGPSThresholdMPS = 2.8 / 3.6  // 2.8 km/h 用于核实真起步
    private let maxCurvePoints = 400

    public init(mode: ApexDragMode = .zeroTo100) {
        self.mode = mode
    }

    public func setMode(_ newMode: ApexDragMode) {
        guard mode != newMode else { return }
        mode = newMode
        reset()
    }

    public func reset() {
        phase = .idle
        armedSinceUptime = nil
        clearRunBuffers()
    }

    private func clearRunBuffers() {
        runStartUptime = 0
        startAltitudeMeters = nil
        distanceMeters = 0
        estimatedSpeedMPS = 0
        lastIMUUptime = nil
        lastFusedSpeedMPS = 0
        lastFusedTime = 0
        highestAcceptedTimestamp = 0
        split0To60Seconds = nil
        peakG = 0
        consecutiveLaunchFrames = 0
        curvePoints = []
        lastCurveRecordTime = -1
        gpsConfirmedLaunch = false
    }

    /// 30Hz IMU 帧注入：在 ready 态零延迟捉起步，在 running 态做帧间速度融合插值与峰值 G 捕捉
    @discardableResult
    public func ingestIMU(longitudinalG: Double, timestampUptime: TimeInterval) -> ApexDragPhase {
        guard longitudinalG.isFinite, timestampUptime.isFinite else { return phase }

        switch phase {
        case .ready:
            if mode.isStandstillStart {
                if longitudinalG >= 0.12 {
                    consecutiveLaunchFrames += 1
                    if consecutiveLaunchFrames >= 2 {
                        let startAlt = (lastValidGPS?.hasValidAltitude == true) ? lastValidGPS?.altitudeMeters : nil
                        beginRun(
                            at: max(0, timestampUptime - 0.033),
                            initialSpeedMPS: 0,
                            altitudeMeters: startAlt,
                            peakInitG: longitudinalG
                        )
                    }
                } else {
                    consecutiveLaunchFrames = 0
                }
            }
            return phase

        case .running:
            // 强制时间戳单调不减，防止跨队列调度轻微倒序破坏插值
            let monoTime = max(timestampUptime, highestAcceptedTimestamp)
            highestAcceptedTimestamp = monoTime

            let gMag = mode.isAcceleration ? max(0, longitudinalG) : max(0, -longitudinalG)
            if gMag > peakG {
                peakG = gMag
            }

            if let prevT = lastIMUUptime {
                let dt = max(0, min(0.15, monoTime - prevT))
                let deltaV = longitudinalG * 9.80665 * dt
                let clampedNewSpeed = max(0, estimatedSpeedMPS + deltaV)
                distanceMeters += max(0, ((estimatedSpeedMPS + clampedNewSpeed) * 0.5) * dt)
                estimatedSpeedMPS = clampedNewSpeed
            }
            lastIMUUptime = monoTime

            let elapsed = max(0, monoTime - runStartUptime)

            // 误碰拦截：静止起步 2.5 秒后仍无 GPS 真实移动，自动回退 Ready
            if !gpsConfirmedLaunch && mode.isStandstillStart && elapsed >= 2.5 {
                let gpsSpeed = lastValidGPS?.speedMPS ?? 0
                if gpsSpeed < launchGPSThresholdMPS {
                    clearRunBuffers()
                    phase = .ready
                    return phase
                }
            }

            // 45 秒超时保护
            if elapsed >= 45.0 {
                reset()
                return phase
            }

            if evaluateTargets(at: monoTime, newSpeedMPS: estimatedSpeedMPS) {
                return phase
            }

            appendLiveCurvePointIfNeeded(elapsed: elapsed, speedMPS: estimatedSpeedMPS)
            phase = .running(
                elapsedSeconds: elapsed,
                currentSpeedMPS: estimatedSpeedMPS,
                peakG: peakG,
                liveCurve: curvePoints
            )
            return phase

        default:
            return phase
        }
    }

    /// 1Hz GPS 帧注入：自动待命判断、锚定真实多普勒速度、坡度计算与收尾校验
    @discardableResult
    public func ingestGPS(_ gps: ApexGPSSnapshot) -> ApexDragPhase {
        guard gps.isRunning, gps.hasFix else {
            if case .running = phase {
                // 运行期间短暂丢星时保留最后有效 GPS 海拔参考，仅检查超时
                let elapsed = max(0, gps.timestampUptime - runStartUptime)
                if gps.timestampUptime.isFinite && elapsed >= 45.0 {
                    reset()
                }
                return phase
            }
            if gps.isRunning, case .finished = phase {
                // 完赛展示期间的瞬时丢星不得抹除已完成的成绩与曲线
                return phase
            }
            lastValidGPS = nil
            phase = .idle
            armedSinceUptime = nil
            return phase
        }

        lastValidGPS = gps

        // 兼容部分机型上报 speedAccuracyMPS == -1 的情况：当 horizontalAccuracy 足够高时允许参与判断
        let isSpeedTrustworthy = (gps.speedAccuracyMPS >= 0 && gps.speedAccuracyMPS <= 3.5)
            || (gps.speedAccuracyMPS < 0 && gps.horizontalAccuracyMeters >= 0 && gps.horizontalAccuracyMeters <= 15.0)
        let speed = max(0, gps.speedMPS)
        let rawNow = gps.timestampUptime
        let startAlt = gps.hasValidAltitude ? gps.altitudeMeters : nil

        switch phase {
        case .idle, .arming:
            switch mode {
            case .zeroTo100, .zeroTo60, .zeroTo60MPH:
                if speed < standStillThresholdMPS && isSpeedTrustworthy {
                    if let armedSince = armedSinceUptime {
                        if (rawNow - armedSince) >= 1.0 {
                            consecutiveLaunchFrames = 0
                            phase = .ready
                        } else {
                            phase = .arming
                        }
                    } else {
                        armedSinceUptime = rawNow
                        phase = .arming
                    }
                } else {
                    armedSinceUptime = nil
                    phase = .idle
                }

            case .sixtyTo120:
                if speed < (58.0 / 3.6) && isSpeedTrustworthy {
                    phase = .ready
                } else {
                    phase = .idle
                }

            case .brake100To0:
                if speed >= (103.0 / 3.6) && isSpeedTrustworthy {
                    phase = .ready
                } else {
                    phase = .idle
                }
            }

        case .ready:
            switch mode {
            case .zeroTo100, .zeroTo60, .zeroTo60MPH:
                if speed >= launchGPSThresholdMPS && isSpeedTrustworthy {
                    beginRun(at: rawNow, initialSpeedMPS: speed, altitudeMeters: startAlt, peakInitG: 0)
                    gpsConfirmedLaunch = true
                }
            case .sixtyTo120:
                if speed >= mode.startSpeedMPS && isSpeedTrustworthy {
                    let prevT = validPreviousGPSTime(now: rawNow)
                    let prevV = min(speed, lastGPSSpeedMPS > 0 ? lastGPSSpeedMPS : mode.startSpeedMPS)
                    let tStart = ApexKinematicsMath.interpolateCrossingTime(
                        t0: prevT,
                        v0: prevV,
                        t1: rawNow,
                        v1: speed,
                        target: mode.startSpeedMPS
                    )
                    beginRun(at: tStart, initialSpeedMPS: mode.startSpeedMPS, altitudeMeters: startAlt, peakInitG: 0)
                    gpsConfirmedLaunch = true
                    advanceRollingStartState(to: rawNow, currentSpeed: speed)
                    if evaluateTargets(at: rawNow, newSpeedMPS: speed) {
                        recordTrustworthyGPS(speed: speed, time: rawNow)
                        return phase
                    }
                    let elapsed = max(0, rawNow - runStartUptime)
                    appendLiveCurvePointIfNeeded(elapsed: elapsed, speedMPS: speed)
                    phase = .running(elapsedSeconds: elapsed, currentSpeedMPS: speed, peakG: peakG, liveCurve: curvePoints)
                }
            case .brake100To0:
                if speed <= mode.startSpeedMPS && isSpeedTrustworthy {
                    let prevT = validPreviousGPSTime(now: rawNow)
                    let prevV = max(speed, lastGPSSpeedMPS > mode.startSpeedMPS ? lastGPSSpeedMPS : mode.startSpeedMPS)
                    let tStart = ApexKinematicsMath.interpolateCrossingTime(
                        t0: prevT,
                        v0: prevV,
                        t1: rawNow,
                        v1: speed,
                        target: mode.startSpeedMPS
                    )
                    beginRun(at: tStart, initialSpeedMPS: mode.startSpeedMPS, altitudeMeters: startAlt, peakInitG: 0)
                    gpsConfirmedLaunch = true
                    advanceRollingStartState(to: rawNow, currentSpeed: speed)
                    if evaluateTargets(at: rawNow, newSpeedMPS: speed) {
                        recordTrustworthyGPS(speed: speed, time: rawNow)
                        return phase
                    }
                    let elapsed = max(0, rawNow - runStartUptime)
                    appendLiveCurvePointIfNeeded(elapsed: elapsed, speedMPS: speed)
                    phase = .running(elapsedSeconds: elapsed, currentSpeedMPS: speed, peakG: peakG, liveCurve: curvePoints)
                }
            }

        case .running:
            let monoNow = max(rawNow, highestAcceptedTimestamp)
            highestAcceptedTimestamp = monoNow
            let elapsedCheck = max(0, monoNow - runStartUptime)
            if elapsedCheck >= 45.0 {
                reset()
                return phase
            }

            if isSpeedTrustworthy {
                if speed >= launchGPSThresholdMPS {
                    gpsConfirmedLaunch = true
                }
                let imuStale = lastIMUUptime.map { (monoNow - $0) > 0.25 } ?? true
                if imuStale, let prevGPS = lastGPSTime {
                    let dt = max(0, min(3.0, monoNow - prevGPS))
                    distanceMeters += max(0, ((lastGPSSpeedMPS + speed) * 0.5) * dt)
                }

                // 刹停模式当 GPS 真实速度已低于终点门槛时立即收紧，消除 0.35^n 滞后拖尾
                if !mode.isAcceleration && speed <= mode.targetSpeedMPS {
                    estimatedSpeedMPS = min(estimatedSpeedMPS, speed)
                } else {
                    estimatedSpeedMPS = estimatedSpeedMPS * 0.35 + speed * 0.65
                }

                if evaluateTargets(at: monoNow, newSpeedMPS: estimatedSpeedMPS) {
                    recordTrustworthyGPS(speed: speed, time: monoNow)
                    return phase
                }
                let elapsed = max(0, monoNow - runStartUptime)
                appendLiveCurvePointIfNeeded(elapsed: elapsed, speedMPS: estimatedSpeedMPS)
                phase = .running(
                    elapsedSeconds: elapsed,
                    currentSpeedMPS: estimatedSpeedMPS,
                    peakG: peakG,
                    liveCurve: curvePoints
                )
            }

        case .finished:
            break
        }

        if isSpeedTrustworthy {
            recordTrustworthyGPS(speed: speed, time: rawNow)
        }
        return phase
    }

    private func recordTrustworthyGPS(speed: Double, time: TimeInterval) {
        lastGPSSpeedMPS = speed
        lastGPSTime = time
    }

    private func advanceRollingStartState(to now: TimeInterval, currentSpeed: Double) {
        let dt = max(0, now - runStartUptime)
        distanceMeters += max(0, ((mode.startSpeedMPS + currentSpeed) * 0.5) * dt)
        estimatedSpeedMPS = currentSpeed
        lastIMUUptime = now
        highestAcceptedTimestamp = max(highestAcceptedTimestamp, now)
    }

    private func validPreviousGPSTime(now: TimeInterval) -> TimeInterval {
        if let prev = lastGPSTime, (now - prev) >= 0.05, (now - prev) <= 5.0 {
            return prev
        }
        return max(0, now - 1.0)
    }

    private func beginRun(at startTime: TimeInterval, initialSpeedMPS: Double, altitudeMeters: Double?, peakInitG: Double) {
        clearRunBuffers()
        runStartUptime = startTime
        startAltitudeMeters = altitudeMeters
        estimatedSpeedMPS = initialSpeedMPS
        lastFusedSpeedMPS = initialSpeedMPS
        lastFusedTime = startTime
        lastIMUUptime = startTime
        highestAcceptedTimestamp = startTime
        peakG = max(0, peakInitG)
        lastCurveRecordTime = 0
        curvePoints = [ApexSpeedPoint(timeSeconds: 0, speedKMH: initialSpeedMPS * 3.6)]
        phase = .running(
            elapsedSeconds: 0,
            currentSpeedMPS: initialSpeedMPS,
            peakG: peakG,
            liveCurve: curvePoints
        )
    }

    private func appendLiveCurvePointIfNeeded(elapsed: TimeInterval, speedMPS: Double) {
        guard curvePoints.count < maxCurvePoints else { return }
        if (elapsed - lastCurveRecordTime) >= 0.12 {
            lastCurveRecordTime = elapsed
            curvePoints.append(ApexSpeedPoint(timeSeconds: elapsed, speedKMH: speedMPS * 3.6))
        }
    }

    private func evaluateTargets(at now: TimeInterval, newSpeedMPS: Double) -> Bool {
        let prevTime = lastFusedTime > 0 ? lastFusedTime : runStartUptime
        let prevV = lastFusedSpeedMPS

        if mode == .zeroTo100 && split0To60Seconds == nil && newSpeedMPS >= sixtyKMHInMPS {
            let crossT = ApexKinematicsMath.interpolateCrossingTime(
                t0: prevTime,
                v0: prevV,
                t1: now,
                v1: newSpeedMPS,
                target: sixtyKMHInMPS
            )
            split0To60Seconds = max(0.1, crossT - runStartUptime)
        }

        let reachedTarget: Bool = mode.isAcceleration
            ? (newSpeedMPS >= mode.targetSpeedMPS)
            : (newSpeedMPS <= mode.targetSpeedMPS)

        // 静止起步模式在 GPS 尚未确认车辆真实移动前，不允许仅凭 IMU 积分提前判定完赛（防止跌落/拿取手机在 <2.5s 伪造 PB）
        let canFinish: Bool = !mode.isStandstillStart
            || gpsConfirmedLaunch
            || ((lastValidGPS?.speedMPS ?? 0) >= launchGPSThresholdMPS)

        if reachedTarget && canFinish {
            let crossT = ApexKinematicsMath.interpolateCrossingTime(
                t0: prevTime,
                v0: prevV,
                t1: now,
                v1: newSpeedMPS,
                target: mode.targetSpeedMPS
            )
            let elapsed = max(0.1, crossT - runStartUptime)
            let targetDisplayKMH = mode.isAcceleration ? mode.targetSpeedMPS * 3.6 : 0.0
            curvePoints.append(ApexSpeedPoint(timeSeconds: elapsed, speedKMH: targetDisplayKMH))

            // 仅当起终点海拔精度均可靠时才计算坡度；否则记为 0% 避免虚假坡度误判
            let slope: Double
            if let startAlt = startAltitudeMeters,
               let validGPS = lastValidGPS,
               validGPS.hasValidAltitude {
                slope = ApexKinematicsMath.gradePercent(
                    altitudeDeltaMeters: validGPS.altitudeMeters - startAlt,
                    horizontalDistanceMeters: distanceMeters
                )
            } else {
                slope = 0
            }

            let valid = mode.isAcceleration ? (slope >= -1.0) : (slope <= 1.0)

            let record = ApexDragRunRecord(
                mode: mode,
                elapsedSeconds: elapsed,
                split0To60Seconds: split0To60Seconds,
                distanceMeters: max(0, distanceMeters),
                peakG: peakG,
                slopePercent: slope,
                isSlopeValid: valid,
                speedCurve: curvePoints
            )
            phase = .finished(record)
            return true
        }

        lastFusedSpeedMPS = newSpeedMPS
        lastFusedTime = now
        return false
    }
}
