import CoreLocation
import Foundation

private struct ApexLocationSample: Sendable {
    let latitude: Double
    let longitude: Double
    let altitude: Double
    let horizontalAccuracy: Double
    let verticalAccuracy: Double
    let speed: Double
    let speedAccuracy: Double
    let timestamp: Date
}

/// 纯按需车载 GPS 采集器：绝不在启动或授权变更时擅自开启定位；仅在内存中计算速度/坡度/行程，绝不记录轨迹
@MainActor
public final class ApexLocationCollector: NSObject, CLLocationManagerDelegate {
    private let manager: CLLocationManager
    private var isRunning = false
    private var shouldStartWhenAuthorized = false

    // 线程安全会话代数锁：在 delegate 回调投递 Task 时同步捕获，彻底隔离 resetTrip/切后台 造成的跨会话旧批次污染
    private let epochLock = NSLock()
    private nonisolated(unsafe) var lockedEpoch: UInt64 = 0

    private var tripStartUptime: TimeInterval?
    private var accumulatedPausedSeconds: TimeInterval = 0
    private var tripDistanceMeters: Double = 0
    private var tripMaxSpeedMPS: Double = 0
    private var tripElevationGainMeters: Double = 0

    private var previousSample: ApexLocationSample?
    private var gradeAnchorSample: ApexLocationSample?
    private var smoothedGradePercent: Double = 0
    private var lastFixUptime: TimeInterval?
    private var lastSnapshot: ApexGPSSnapshot = .empty

    public var onUpdate: ((ApexGPSSnapshot, ApexTripSummary) -> Void)?
    /// 仅刷新行程走表与信号超时提示，不向测速状态机重复注入陈旧速度
    public var onTripClockTick: ((ApexTripSummary, Bool) -> Void)?

    public override init() {
        self.manager = CLLocationManager()
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
    }

    public var authState: ApexLocationAuthState {
        Self.mapAuth(manager.authorizationStatus)
    }

    @discardableResult
    private nonisolated func bumpEpoch() -> UInt64 {
        epochLock.lock()
        lockedEpoch &+= 1
        let val = lockedEpoch
        epochLock.unlock()
        return val
    }

    private nonisolated func currentEpoch() -> UInt64 {
        epochLock.lock()
        let val = lockedEpoch
        epochLock.unlock()
        return val
    }

    public func startIfAuthorizedOrRequest(forceRequest: Bool) {
        shouldStartWhenAuthorized = true
        let status = manager.authorizationStatus
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            beginLocationUpdates()
        case .notDetermined:
            if forceRequest {
                manager.requestWhenInUseAuthorization()
            } else {
                emitStatusOnly()
            }
        case .denied, .restricted:
            stop()
        @unknown default:
            emitStatusOnly()
        }
    }

    public func stop() {
        shouldStartWhenAuthorized = false
        bumpEpoch()
        if isRunning {
            manager.stopUpdatingLocation()
            isRunning = false
        }
        if let start = tripStartUptime {
            accumulatedPausedSeconds += max(0, ProcessInfo.processInfo.systemUptime - start)
            tripStartUptime = nil
        }
        previousSample = nil
        gradeAnchorSample = nil
        smoothedGradePercent = 0
        lastFixUptime = nil
        emitStatusOnly()
    }

    /// 切入后台暂停定位，保留当次行程累计数据并显式通知 UI / 状态机置为非运行态
    public func pauseForBackground() {
        shouldStartWhenAuthorized = false
        bumpEpoch()
        if isRunning {
            manager.stopUpdatingLocation()
            isRunning = false
        }
        if let start = tripStartUptime {
            accumulatedPausedSeconds += max(0, ProcessInfo.processInfo.systemUptime - start)
            tripStartUptime = nil
        }
        previousSample = nil
        gradeAnchorSample = nil
        smoothedGradePercent = 0
        lastFixUptime = nil
        emitStatusOnly()
    }

    public func resetTrip() {
        bumpEpoch()
        accumulatedPausedSeconds = 0
        tripStartUptime = isRunning ? ProcessInfo.processInfo.systemUptime : nil
        tripDistanceMeters = 0
        tripMaxSpeedMPS = 0
        tripElevationGainMeters = 0
        previousSample = nil
        gradeAnchorSample = nil
        smoothedGradePercent = 0

        if isRunning {
            onTripClockTick?(buildTripSummary(), false)
        } else {
            emitStatusOnly()
        }
    }

    /// 供协调器 1Hz 定时刷新行程时间（绝不将旧 GPS 速度重发给测速引擎）
    public func refreshTripClock() {
        guard isRunning else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let signalTimedOut: Bool
        if let fixAt = lastFixUptime, (now - fixAt) > 6.0 {
            lastSnapshot.hasFix = false
            lastSnapshot.speedMPS = 0
            signalTimedOut = true
        } else {
            signalTimedOut = false
        }
        onTripClockTick?(buildTripSummary(), signalTimedOut)
    }

    private func beginLocationUpdates() {
        guard !isRunning else { return }
        bumpEpoch()
        isRunning = true
        if tripStartUptime == nil {
            tripStartUptime = ProcessInfo.processInfo.systemUptime
        }
        manager.startUpdatingLocation()
        emitStatusOnly()
    }

    private func emitStatusOnly() {
        let snap = ApexGPSSnapshot(
            authState: authState,
            isRunning: isRunning,
            hasFix: false,
            speedMPS: 0,
            speedAccuracyMPS: -1,
            altitudeMeters: previousSample?.altitude ?? 0,
            horizontalAccuracyMeters: previousSample?.horizontalAccuracy ?? -1,
            verticalAccuracyMeters: previousSample?.verticalAccuracy ?? -1,
            gradePercent: smoothedGradePercent,
            timestampUptime: ProcessInfo.processInfo.systemUptime
        )
        lastSnapshot = snap
        onUpdate?(snap, buildTripSummary())
    }

    private func buildTripSummary() -> ApexTripSummary {
        let activeSegment: TimeInterval = {
            guard let start = tripStartUptime else { return 0 }
            return max(0, ProcessInfo.processInfo.systemUptime - start)
        }()
        let elapsed = accumulatedPausedSeconds + activeSegment
        let avgSpeed = elapsed > 1.0 ? (tripDistanceMeters / elapsed) : 0
        return ApexTripSummary(
            durationSeconds: elapsed,
            distanceMeters: tripDistanceMeters,
            maxSpeedMPS: tripMaxSpeedMPS,
            averageSpeedMPS: avgSpeed,
            elevationGainMeters: tripElevationGainMeters
        )
    }

    private static func mapAuth(_ status: CLAuthorizationStatus) -> ApexLocationAuthState {
        switch status {
        case .authorizedWhenInUse, .authorizedAlways: return .authorized
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .denied
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                if self.shouldStartWhenAuthorized {
                    self.beginLocationUpdates()
                } else {
                    self.emitStatusOnly()
                }
            case .denied, .restricted:
                self.stop()
            default:
                self.emitStatusOnly()
            }
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard !locations.isEmpty else { return }
        let capturedEpoch = currentEpoch()
        let samples = locations.map { loc in
            ApexLocationSample(
                latitude: loc.coordinate.latitude,
                longitude: loc.coordinate.longitude,
                altitude: loc.altitude,
                horizontalAccuracy: loc.horizontalAccuracy,
                verticalAccuracy: loc.verticalAccuracy,
                speed: loc.speed,
                speedAccuracy: loc.speedAccuracy,
                timestamp: loc.timestamp
            )
        }
        Task { @MainActor [weak self] in
            self?.processLocationSamples(samples, expectedEpoch: capturedEpoch)
        }
    }

    private func processLocationSamples(_ samples: [ApexLocationSample], expectedEpoch: UInt64) {
        guard isRunning, expectedEpoch == currentEpoch(), let latest = samples.last else { return }
        let nowUptime = ProcessInfo.processInfo.systemUptime

        for sample in samples {
            guard expectedEpoch == currentEpoch() else { return }
            let hAcc = sample.horizontalAccuracy
            let hasValidFix = hAcc >= 0 && hAcc <= 50.0
            guard hasValidFix else { continue }

            let cleanSpeed = sample.speed >= 0 ? sample.speed : 0
            let sAcc = sample.speedAccuracy
            if cleanSpeed > tripMaxSpeedMPS && (sAcc < 0 || sAcc <= 4.0) {
                tripMaxSpeedMPS = cleanSpeed
            }

            if let prev = previousSample {
                let dt = sample.timestamp.timeIntervalSince(prev.timestamp)
                let dist = Self.haversineDistanceMeters(
                    lat1: prev.latitude, lon1: prev.longitude,
                    lat2: sample.latitude, lon2: sample.longitude
                )
                if dt > 0 && dt < 15.0 && dist >= 0 && dist < 350.0 {
                    tripDistanceMeters += dist
                }
                let altDelta = sample.altitude - prev.altitude
                if altDelta > 0.3 && altDelta < 50.0
                    && prev.verticalAccuracy >= 0 && prev.verticalAccuracy <= 25.0
                    && sample.verticalAccuracy >= 0 && sample.verticalAccuracy <= 25.0 {
                    tripElevationGainMeters += altDelta
                }
            }
            previousSample = sample

            if let anchor = gradeAnchorSample {
                let horizDist = Self.haversineDistanceMeters(
                    lat1: anchor.latitude, lon1: anchor.longitude,
                    lat2: sample.latitude, lon2: sample.longitude
                )
                if horizDist >= 25.0 {
                    if anchor.verticalAccuracy >= 0 && anchor.verticalAccuracy <= 25.0
                        && sample.verticalAccuracy >= 0 && sample.verticalAccuracy <= 25.0 {
                        let grade = ApexKinematicsMath.gradePercent(
                            altitudeDeltaMeters: sample.altitude - anchor.altitude,
                            horizontalDistanceMeters: horizDist
                        )
                        smoothedGradePercent = smoothedGradePercent * 0.4 + grade * 0.6
                    }
                    gradeAnchorSample = sample
                }
            } else {
                gradeAnchorSample = sample
            }
        }

        let hAcc = latest.horizontalAccuracy
        let hasValidFix = hAcc >= 0 && hAcc <= 50.0
        let cleanSpeed = (latest.speed >= 0 && hasValidFix) ? latest.speed : 0
        if hasValidFix {
            lastFixUptime = nowUptime
        }

        let snap = ApexGPSSnapshot(
            authState: authState,
            isRunning: isRunning,
            hasFix: hasValidFix,
            speedMPS: cleanSpeed,
            speedAccuracyMPS: latest.speedAccuracy,
            altitudeMeters: latest.altitude,
            horizontalAccuracyMeters: hAcc,
            verticalAccuracyMeters: latest.verticalAccuracy,
            gradePercent: smoothedGradePercent,
            timestampUptime: nowUptime
        )
        lastSnapshot = snap
        onUpdate?(snap, buildTripSummary())
    }

    private static func haversineDistanceMeters(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 6_371_000.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a = sin(dLat * 0.5) * sin(dLat * 0.5)
            + cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * sin(dLon * 0.5) * sin(dLon * 0.5)
        let c = 2.0 * atan2(sqrt(a), sqrt(max(0, 1.0 - a)))
        return r * c
    }
}
