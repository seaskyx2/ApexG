import CoreMotion
import Foundation

private final class MotionHardwareBox: @unchecked Sendable {
    let manager = CMMotionManager()
    let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.apexg.motion.imu"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInteractive
        return q
    }()
}

/// 零权限 30Hz 车身运动传感采集器（实时分解纵向/横向 G 值、四向峰值、姿态峰值与支架相对 Pitch/Roll 角）
public final class ApexMotionCollector: @unchecked Sendable {
    private let box = MotionHardwareBox()
    private let lock = NSLock()
    private let controlQueue = DispatchQueue(label: "com.apexg.motion.control")

    private var calibrator: ApexBracketCalibrator = .uncalibrated
    private var lastRawRotation: ApexMat3?
    private var lastRawGravity: ApexVec3?

    private var peakAccelG: Double = 0
    private var peakBrakeG: Double = 0
    private var peakLeftG: Double = 0
    private var peakRightG: Double = 0
    private var peakPitchUpDeg: Double = 0
    private var peakPitchDownDeg: Double = 0
    private var peakRollLeftDeg: Double = 0
    private var peakRollRightDeg: Double = 0
    private var smoothedLonG: Double?
    private var smoothedLatG: Double?

    private var isRunning = false
    private var latestSnapshot: ApexMotionSnapshot = .empty
    private var updateHandler: (@Sendable (ApexMotionSnapshot, TimeInterval) -> Void)?

    public init() {}

    deinit {
        let hardwareBox = box
        controlQueue.async {
            if hardwareBox.manager.isDeviceMotionActive {
                hardwareBox.manager.stopDeviceMotionUpdates()
            }
            hardwareBox.queue.cancelAllOperations()
        }
    }

    public var isHardwareAvailable: Bool {
        box.manager.isDeviceMotionAvailable
    }

    public func setUpdateHandler(_ handler: (@Sendable (ApexMotionSnapshot, TimeInterval) -> Void)?) {
        lock.lock()
        updateHandler = handler
        lock.unlock()
    }

    public func start() {
        controlQueue.async { [weak self] in
            self?.startSynchronized()
        }
    }

    public func stop() {
        controlQueue.async { [weak self] in
            self?.stopSynchronized()
        }
    }

    /// 以当前支架静止安装姿态一键归零（仅在已有有效传感器样本时生效并返回最新快照）
    @discardableResult
    public func calibrateZero() -> ApexMotionSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        guard let rot = lastRawRotation, let grav = lastRawGravity else {
            return nil
        }
        calibrator = ApexBracketCalibrator.calibrate(from: rot, gravityDevice: grav)
        smoothedLonG = 0
        smoothedLatG = 0
        peakPitchUpDeg = 0
        peakPitchDownDeg = 0
        peakRollLeftDeg = 0
        peakRollRightDeg = 0
        latestSnapshot.isCalibrated = true
        latestSnapshot.isFlatMount = calibrator.isFlatMount
        latestSnapshot.longitudinalG = 0
        latestSnapshot.lateralG = 0
        latestSnapshot.pitchDegrees = 0
        latestSnapshot.rollDegrees = 0
        latestSnapshot.peakPitchUpDeg = 0
        latestSnapshot.peakPitchDownDeg = 0
        latestSnapshot.peakRollLeftDeg = 0
        latestSnapshot.peakRollRightDeg = 0
        return latestSnapshot
    }

    @discardableResult
    public func resetPeaks() -> ApexMotionSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        peakAccelG = 0
        peakBrakeG = 0
        peakLeftG = 0
        peakRightG = 0
        peakPitchUpDeg = 0
        peakPitchDownDeg = 0
        peakRollLeftDeg = 0
        peakRollRightDeg = 0
        latestSnapshot.peakAccelG = 0
        latestSnapshot.peakBrakeG = 0
        latestSnapshot.peakLeftG = 0
        latestSnapshot.peakRightG = 0
        latestSnapshot.peakPitchUpDeg = 0
        latestSnapshot.peakPitchDownDeg = 0
        latestSnapshot.peakRollLeftDeg = 0
        latestSnapshot.peakRollRightDeg = 0
        return latestSnapshot.isAvailable ? latestSnapshot : nil
    }

    private func startSynchronized() {
        lock.lock()
        guard !isRunning else {
            lock.unlock()
            return
        }
        guard box.manager.isDeviceMotionAvailable else {
            latestSnapshot = .empty
            lock.unlock()
            return
        }
        isRunning = true
        smoothedLonG = nil
        smoothedLatG = nil
        lock.unlock()

        box.manager.deviceMotionUpdateInterval = 1.0 / 30.0
        box.manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: box.queue) { [weak self] motion, _ in
            guard let self, let motion else { return }

            let rm = motion.attitude.rotationMatrix
            let rot = ApexMat3(
                m11: rm.m11, m12: rm.m12, m13: rm.m13,
                m21: rm.m21, m22: rm.m22, m23: rm.m23,
                m31: rm.m31, m32: rm.m32, m33: rm.m33
            )
            let ua = ApexVec3(x: motion.userAcceleration.x, y: motion.userAcceleration.y, z: motion.userAcceleration.z)
            let grav = ApexVec3(x: motion.gravity.x, y: motion.gravity.y, z: motion.gravity.z)
            let nowUptime = ProcessInfo.processInfo.systemUptime

            self.lock.lock()
            guard self.isRunning else {
                self.lock.unlock()
                return
            }
            self.lastRawRotation = rot
            self.lastRawGravity = grav

            let decomposed = self.calibrator.decompose(
                rotation: rot,
                userAccelerationG: ua,
                gravityDevice: grav
            )

            let alpha = 0.45
            let lon = self.smoothedLonG.map { $0 + alpha * (decomposed.longitudinalG - $0) } ?? decomposed.longitudinalG
            let lat = self.smoothedLatG.map { $0 + alpha * (decomposed.lateralG - $0) } ?? decomposed.lateralG
            self.smoothedLonG = lon
            self.smoothedLatG = lat

            if lon > self.peakAccelG { self.peakAccelG = lon }
            if -lon > self.peakBrakeG { self.peakBrakeG = -lon }
            if -lat > self.peakLeftG { self.peakLeftG = -lat }
            if lat > self.peakRightG { self.peakRightG = lat }

            if decomposed.pitchDegrees > self.peakPitchUpDeg { self.peakPitchUpDeg = decomposed.pitchDegrees }
            if -decomposed.pitchDegrees > self.peakPitchDownDeg { self.peakPitchDownDeg = -decomposed.pitchDegrees }
            if -decomposed.rollDegrees > self.peakRollLeftDeg { self.peakRollLeftDeg = -decomposed.rollDegrees }
            if decomposed.rollDegrees > self.peakRollRightDeg { self.peakRollRightDeg = decomposed.rollDegrees }

            let snap = ApexMotionSnapshot(
                isAvailable: true,
                isCalibrated: self.calibrator.isCalibrated,
                isFlatMount: self.calibrator.isFlatMount,
                longitudinalG: lon,
                lateralG: lat,
                verticalG: decomposed.verticalG,
                peakAccelG: self.peakAccelG,
                peakBrakeG: self.peakBrakeG,
                peakLeftG: self.peakLeftG,
                peakRightG: self.peakRightG,
                pitchDegrees: decomposed.pitchDegrees,
                rollDegrees: decomposed.rollDegrees,
                peakPitchUpDeg: self.peakPitchUpDeg,
                peakPitchDownDeg: self.peakPitchDownDeg,
                peakRollLeftDeg: self.peakRollLeftDeg,
                peakRollRightDeg: self.peakRollRightDeg
            )
            self.latestSnapshot = snap
            let handler = self.updateHandler
            self.lock.unlock()

            handler?(snap, nowUptime)
        }
    }

    private func stopSynchronized() {
        lock.lock()
        let wasRunning = isRunning
        isRunning = false
        smoothedLonG = nil
        smoothedLatG = nil
        latestSnapshot = .empty
        lock.unlock()

        guard wasRunning else { return }
        if box.manager.isDeviceMotionActive {
            box.manager.stopDeviceMotionUpdates()
        }
        box.queue.cancelAllOperations()
    }
}
