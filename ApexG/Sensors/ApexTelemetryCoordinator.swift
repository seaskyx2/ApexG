import Combine
import Foundation
import SwiftUI
import UIKit

/// 隔离 30Hz 高频惯性流与轨迹点（每次仅触发一次 objectWillChange 广播）
@MainActor
public final class ApexMotionStream: ObservableObject {
    public private(set) var snapshot: ApexMotionSnapshot = .empty
    public private(set) var trailPoints: [CGPoint] = []

    public init() {}

    public func push(_ snap: ApexMotionSnapshot) {
        objectWillChange.send()
        snapshot = snap
        if snap.isAvailable {
            trailPoints.append(CGPoint(x: snap.lateralG, y: snap.longitudinalG))
            if trailPoints.count > 20 {
                trailPoints.removeFirst(trailPoints.count - 20)
            }
        }
    }

    public func clearTrail() {
        objectWillChange.send()
        trailPoints.removeAll()
    }
}

private final class CoalescedMotionDelivery: @unchecked Sendable {
    private let lock = NSLock()
    private var latest: (snap: ApexMotionSnapshot, uptime: TimeInterval)?
    private var scheduled = false

    func enqueue(_ snap: ApexMotionSnapshot, uptime: TimeInterval) -> Bool {
        lock.lock()
        latest = (snap, uptime)
        let dispatch = !scheduled
        if dispatch { scheduled = true }
        lock.unlock()
        return dispatch
    }

    func drain() -> (snap: ApexMotionSnapshot, uptime: TimeInterval)? {
        lock.lock()
        let item = latest
        latest = nil
        scheduled = false
        lock.unlock()
        return item
    }
}

@MainActor
public final class ApexTelemetryCoordinator: ObservableObject {
    @Published public private(set) var gpsSnapshot: ApexGPSSnapshot = .empty
    @Published public private(set) var tripSummary: ApexTripSummary = .empty
    @Published public private(set) var dragPhase: ApexDragPhase = .idle
    @Published public private(set) var burnInOffset: CGSize = .zero
    @Published public private(set) var isHUDMode: Bool = false
    @Published public private(set) var isStealthMode: Bool = false
    @Published public private(set) var lastRunWasNewPB: Bool = false
    @Published public private(set) var isGOverloadActive: Bool = false

    public let settings: ApexSettings
    public let motionStream = ApexMotionStream()

    private let motionCollector = ApexMotionCollector()
    private let locationCollector = ApexLocationCollector()
    private let voiceAnnouncer = ApexVoiceAnnouncer()
    private let runEngine: AccelerationRunEngine
    private let coalescer = CoalescedMotionDelivery()

    private var isForegroundActive = true
    private var foregroundActivationUptime: TimeInterval = 0
    private var wantsGPSRunning = false
    private var lastGAlertUptime: TimeInterval = 0
    private var lastReadySpeechUptime: TimeInterval = -100
    private nonisolated(unsafe) var burnInTimer: Timer?
    private nonisolated(unsafe) var tripClockTimer: Timer?
    private var burnInStepIndex = 0
    private var cancellables: Set<AnyCancellable> = []

    public init(settings: ApexSettings) {
        self.settings = settings
        self.runEngine = AccelerationRunEngine(mode: settings.preferredDragMode)

        let coalescerRef = self.coalescer
        motionCollector.setUpdateHandler { [weak self] snap, uptime in
            guard coalescerRef.enqueue(snap, uptime: uptime) else { return }
            Task { @MainActor [weak self] in
                guard let self, let item = coalescerRef.drain() else { return }
                self.handleMotionFrame(item.snap, uptime: item.uptime)
            }
        }

        locationCollector.onUpdate = { [weak self] gps, trip in
            guard let self else { return }
            self.gpsSnapshot = gps
            self.tripSummary = trip
            if !gps.isRunning && (gps.authState == .denied || gps.authState == .restricted) {
                self.wantsGPSRunning = false
                self.stopTripClockTimer()
            }
            let nextPhase = self.runEngine.ingestGPS(gps)
            self.handleDragPhaseTransition(nextPhase)
        }

        locationCollector.onTripClockTick = { [weak self] trip, signalTimedOut in
            guard let self else { return }
            self.tripSummary = trip
            if signalTimedOut {
                self.gpsSnapshot.hasFix = false
                self.gpsSnapshot.speedMPS = 0
                self.gpsSnapshot.timestampUptime = ProcessInfo.processInfo.systemUptime
                let nextPhase = self.runEngine.ingestGPS(self.gpsSnapshot)
                self.handleDragPhaseTransition(nextPhase)
            }
        }

        settings.$keepScreenAwake
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.syncIdleTimer()
                }
            }
            .store(in: &cancellables)

        settings.$preferredDragMode
            .sink { [weak self] newMode in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.runEngine.setMode(newMode)
                    self.lastRunWasNewPB = false
                    self.dragPhase = self.runEngine.phase
                    if self.gpsSnapshot.isRunning {
                        let next = self.runEngine.ingestGPS(self.gpsSnapshot)
                        self.handleDragPhaseTransition(next)
                    }
                }
            }
            .store(in: &cancellables)

        settings.$enableBurnInShift
            .sink { [weak self] enabled in
                Task { @MainActor [weak self] in
                    if !enabled {
                        self?.burnInOffset = .zero
                    }
                }
            }
            .store(in: &cancellables)
    }

    deinit {
        burnInTimer?.invalidate()
        tripClockTimer?.invalidate()
    }

    public func startMotionOnly() {
        motionCollector.start()
        syncIdleTimer()
        startBurnInTimerIfNeeded()
    }

    public func enableGPSSubDisplay() {
        wantsGPSRunning = true
        locationCollector.startIfAuthorizedOrRequest(forceRequest: true)
        startTripClockTimerIfNeeded()
    }

    public func disableGPSSubDisplay() {
        wantsGPSRunning = false
        stopTripClockTimer()
        locationCollector.stop()
        runEngine.reset()
        lastRunWasNewPB = false
        dragPhase = .idle
    }

    public func calibrateBracketZero() {
        _ = coalescer.drain()
        if let updated = motionCollector.calibrateZero() {
            motionStream.clearTrail()
            motionStream.push(updated)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }

    public func resetGForcePeaks() {
        _ = coalescer.drain()
        motionStream.clearTrail()
        if let updated = motionCollector.resetPeaks() {
            motionStream.push(updated)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    public func resetDragRun() {
        runEngine.reset()
        lastRunWasNewPB = false
        dragPhase = .idle
        if gpsSnapshot.isRunning {
            let next = runEngine.ingestGPS(gpsSnapshot)
            dragPhase = next
        }
    }

    public func resetTrip() {
        locationCollector.resetTrip()
    }

    public func setHUDMode(_ active: Bool) {
        if active { isStealthMode = false }
        isHUDMode = active
        syncIdleTimer()
    }

    public func setStealthMode(_ active: Bool) {
        if active { isHUDMode = false }
        isStealthMode = active
        syncIdleTimer()
    }

    public func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            isForegroundActive = true
            foregroundActivationUptime = ProcessInfo.processInfo.systemUptime
            _ = coalescer.drain()
            motionCollector.start()
            if wantsGPSRunning {
                locationCollector.startIfAuthorizedOrRequest(forceRequest: false)
                startTripClockTimerIfNeeded()
            }
            syncIdleTimer()
            startBurnInTimerIfNeeded()
        case .inactive:
            isForegroundActive = false
            syncIdleTimer()
        case .background:
            isForegroundActive = false
            voiceAnnouncer.stopSpeaking()
            motionCollector.stop()
            _ = coalescer.drain()
            locationCollector.pauseForBackground()
            runEngine.reset()
            lastRunWasNewPB = false
            dragPhase = .idle
            burnInTimer?.invalidate()
            burnInTimer = nil
            stopTripClockTimer()
            syncIdleTimer()
        @unknown default:
            isForegroundActive = false
            syncIdleTimer()
        }
    }

    private func handleMotionFrame(_ snap: ApexMotionSnapshot, uptime: TimeInterval) {
        guard isForegroundActive, uptime >= foregroundActivationUptime else { return }
        motionStream.push(snap)

        let overThreshold = snap.isCalibrated && snap.combinedG >= settings.gAlertThreshold
        if isGOverloadActive != overThreshold {
            isGOverloadActive = overThreshold
        }
        if overThreshold && (uptime - lastGAlertUptime) >= 1.5 {
            lastGAlertUptime = uptime
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        }

        guard gpsSnapshot.isRunning else { return }
        // 若正在进行跑表，允许短暂丢星期间继续 IMU 融合；其余未锁星状态禁止 IMU 幻影触发
        if case .running = dragPhase {
        } else {
            guard gpsSnapshot.hasFix else { return }
        }
        let nextPhase = runEngine.ingestIMU(longitudinalG: snap.longitudinalG, timestampUptime: uptime)
        handleDragPhaseTransition(nextPhase)
    }

    private func handleDragPhaseTransition(_ newPhase: ApexDragPhase) {
        let oldPhase = dragPhase
        dragPhase = newPhase

        switch (oldPhase, newPhase) {
        case (.arming, .ready), (.idle, .ready):
            let now = ProcessInfo.processInfo.systemUptime
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if settings.enableVoiceAnnouncer && (now - lastReadySpeechUptime) >= 6.0 {
                lastReadySpeechUptime = now
                let lang = settings.resolvedLanguage
                let readyMsg: String = runEngine.mode.isAcceleration
                    ? ApexL10n.t("测速已就绪，请发车", "Ready to launch", lang: lang)
                    : ApexL10n.t("百零制动已待命", "Braking timer ready", lang: lang)
                voiceAnnouncer.speak(readyMsg, language: lang)
            }

        case (_, .finished(let record)):
            // 严防 .finished 态被后续 30Hz IMU / 1Hz GPS 帧重复触发入库与循环播报
            if case .finished = oldPhase { break }
            let isPB = settings.isNewPersonalBest(record)
            lastRunWasNewPB = isPB
            settings.appendRunRecord(record)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if settings.enableVoiceAnnouncer {
                let lang = settings.resolvedLanguage
                let modeLabel = record.mode == .brake100To0
                    ? ApexL10n.t("百零制动", "One hundred to zero brake", lang: lang)
                    : ApexL10n.t("\(record.mode.displayTitle) 加速", "\(record.mode.displayTitle) run", lang: lang)
                let timeStr = String(format: "%.2f", record.elapsedSeconds)
                let slopeNote: String = record.isSlopeValid
                    ? ""
                    : (record.mode.isAcceleration
                        ? ApexL10n.t("，下坡辅助", ", slope assisted", lang: lang)
                        : ApexL10n.t("，上坡辅助", ", uphill assisted", lang: lang))
                let pbNote = isPB ? ApexL10n.t("，刷新最佳成绩", ", new personal best", lang: lang) : ""
                let msg = ApexL10n.t(
                    "\(modeLabel)，用时 \(timeStr) 秒\(slopeNote)\(pbNote)",
                    "\(modeLabel), \(timeStr) seconds\(slopeNote)\(pbNote)",
                    lang: lang
                )
                voiceAnnouncer.speak(msg, language: lang)
            }

        default:
            break
        }
    }

    private func syncIdleTimer() {
        let shouldStayAwake = isForegroundActive && (settings.keepScreenAwake || isHUDMode || isStealthMode)
        if UIApplication.shared.isIdleTimerDisabled != shouldStayAwake {
            UIApplication.shared.isIdleTimerDisabled = shouldStayAwake
        }
    }

    private func startTripClockTimerIfNeeded() {
        guard tripClockTimer == nil, isForegroundActive, wantsGPSRunning else { return }
        tripClockTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isForegroundActive, self.wantsGPSRunning else { return }
                self.locationCollector.refreshTripClock()
            }
        }
    }

    private func stopTripClockTimer() {
        tripClockTimer?.invalidate()
        tripClockTimer = nil
    }

    private func startBurnInTimerIfNeeded() {
        guard burnInTimer == nil else { return }
        burnInTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.settings.enableBurnInShift else {
                    self?.burnInOffset = .zero
                    return
                }
                let offsets: [CGSize] = [
                    CGSize(width: 1.5, height: 0),
                    CGSize(width: 1.5, height: 1.5),
                    CGSize(width: -1.5, height: 1.5),
                    CGSize(width: -1.5, height: -1.5),
                    CGSize(width: 0, height: -1.5),
                    .zero
                ]
                self.burnInStepIndex = (self.burnInStepIndex + 1) % offsets.count
                withAnimation(.linear(duration: 1.0)) {
                    self.burnInOffset = offsets[self.burnInStepIndex]
                }
            }
        }
    }
}
