import Foundation

@main
struct ApexGHostTests {
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        if !condition() {
            fputs("TEST FAILED: \(message)\n", stderr)
            exit(1)
        }
    }

    static func zRotation(_ degrees: Double) -> ApexMat3 {
        let r = degrees * .pi / 180.0
        let c = cos(r)
        let s = sin(r)
        return ApexMat3(
            m11: c, m12: -s, m13: 0,
            m21: s, m22: c, m23: 0,
            m31: 0, m32: 0, m33: 1
        )
    }

    static func matMul(_ a: ApexMat3, _ b: ApexMat3) -> ApexMat3 {
        ApexMat3(
            m11: a.m11 * b.m11 + a.m12 * b.m21 + a.m13 * b.m31,
            m12: a.m11 * b.m12 + a.m12 * b.m22 + a.m13 * b.m32,
            m13: a.m11 * b.m13 + a.m12 * b.m23 + a.m13 * b.m33,
            m21: a.m21 * b.m11 + a.m22 * b.m21 + a.m23 * b.m31,
            m22: a.m21 * b.m12 + a.m22 * b.m22 + a.m23 * b.m32,
            m23: a.m21 * b.m13 + a.m22 * b.m23 + a.m23 * b.m33,
            m31: a.m31 * b.m11 + a.m32 * b.m21 + a.m33 * b.m31,
            m32: a.m31 * b.m12 + a.m32 * b.m22 + a.m33 * b.m32,
            m33: a.m31 * b.m13 + a.m32 * b.m23 + a.m33 * b.m33
        )
    }

    static func main() {
        // 1. 支架 3D 标定：平躺 HUD 与直立支架
        let flatCal = ApexBracketCalibrator.calibrate(from: .identity, gravityDevice: ApexVec3(x: 0, y: 0, z: -1))
        check(flatCal.isCalibrated && flatCal.isFlatMount, "Flat HUD calibration detected")
        let flatAccel = flatCal.decompose(
            rotation: .identity,
            userAccelerationG: ApexVec3(x: 0.4, y: 0.6, z: 0),
            gravityDevice: ApexVec3(x: 0, y: 0, z: -1)
        )
        check(abs(flatAccel.longitudinalG - 0.6) < 1e-6, "Flat lon G = 0.6")
        check(abs(flatAccel.lateralG - 0.4) < 1e-6, "Flat lat G = 0.4")

        // 直立支架（-Z_dev = 车头 +Y_world, +Y_dev = +Z_world, +X_dev = +X_world）
        let uprightRot = ApexMat3(
            m11: 1, m12: 0, m13: 0,
            m21: 0, m22: 0, m23: -1,
            m31: 0, m32: 1, m33: 0
        )
        let uprightCal = ApexBracketCalibrator.calibrate(from: uprightRot, gravityDevice: ApexVec3(x: 0, y: -1, z: 0))
        check(uprightCal.isCalibrated && !uprightCal.isFlatMount, "Upright bracket calibration detected")
        let uprightAccel = uprightCal.decompose(
            rotation: uprightRot,
            userAccelerationG: ApexVec3(x: -0.3, y: 0, z: -0.8),
            gravityDevice: ApexVec3(x: 0, y: -1, z: 0)
        )
        check(abs(uprightAccel.longitudinalG - 0.8) < 1e-6, "Upright lon G = 0.8")
        check(abs(uprightAccel.lateralG - (-0.3)) < 1e-6, "Upright left cornering = -0.3")

        // 1B. P0 转向解耦回归：车辆航向角分别转过 90° / 180° / 270° 后，G 值投影保持绝对零漂移
        for yaw in [90.0, 180.0, 270.0] {
            let turnedUpright = matMul(zRotation(yaw), uprightRot)
            let out = uprightCal.decompose(
                rotation: turnedUpright,
                userAccelerationG: ApexVec3(x: 0.45, y: 0, z: -0.75),
                gravityDevice: ApexVec3(x: 0, y: -1, z: 0)
            )
            check(abs(out.longitudinalG - 0.75) < 1e-5, "Yaw \(yaw) upright lon G invariant")
            check(abs(out.lateralG - 0.45) < 1e-5, "Yaw \(yaw) upright lat G invariant")

            let turnedFlat = matMul(zRotation(yaw), .identity)
            let flatOut = flatCal.decompose(
                rotation: turnedFlat,
                userAccelerationG: ApexVec3(x: 0.45, y: 0.75, z: 0),
                gravityDevice: ApexVec3(x: 0, y: 0, z: -1)
            )
            check(abs(flatOut.longitudinalG - 0.75) < 1e-5, "Yaw \(yaw) flat lon G invariant")
            check(abs(flatOut.lateralG - 0.45) < 1e-5, "Yaw \(yaw) flat lat G invariant")
        }

        // 2. 过线线性插值 & 坡度计算
        let tCross = ApexKinematicsMath.interpolateCrossingTime(t0: 5.0, v0: 27.0, t1: 6.0, v1: 29.0, target: 27.777777)
        check(abs(tCross - 5.38888) < 0.01, "Linear speed crossing interpolation accurate")
        check(abs(ApexKinematicsMath.gradePercent(altitudeDeltaMeters: -4.0, horizontalDistanceMeters: 200.0) - (-2.0)) < 0.01, "Slope -2.0%")

        // 3. 0-100 状态机全流程 + 假触发回退 + 幂等 finished
        let engine = AccelerationRunEngine(mode: .zeroTo100)
        var t: TimeInterval = 100.0
        _ = engine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.0, speedAccuracyMPS: 0.5, altitudeMeters: 50.0, horizontalAccuracyMeters: 5.0, gradePercent: 0, timestampUptime: t))
        check(engine.phase == .arming, "Arms on standstill")
        t += 1.2
        _ = engine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.1, speedAccuracyMPS: 0.5, altitudeMeters: 50.0, horizontalAccuracyMeters: 5.0, gradePercent: 0, timestampUptime: t))
        check(engine.phase == .ready, "Enters READY after 1s standstill")

        // 假触发测试
        t += 0.033
        _ = engine.ingestIMU(longitudinalG: 0.30, timestampUptime: t)
        t += 0.033
        _ = engine.ingestIMU(longitudinalG: 0.30, timestampUptime: t)
        if case .running = engine.phase {} else { check(false, "Should enter running on 2 launch IMU frames") }
        t += 2.6
        _ = engine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.0, speedAccuracyMPS: 0.5, altitudeMeters: 50.0, horizontalAccuracyMeters: 5.0, gradePercent: 0, timestampUptime: t))
        _ = engine.ingestIMU(longitudinalG: 0.01, timestampUptime: t + 0.02)
        check(engine.phase == .ready, "False launch without GPS movement reverts to READY")

        // 真实发车加速 0-100
        t += 1.0
        var v = 0.0
        var finishedRecord: ApexDragRunRecord?
        for step in 0..<220 {
            let dt = 0.033
            t += dt
            let g = 0.55
            v += g * 9.80665 * dt
            let phase = engine.ingestIMU(longitudinalG: g, timestampUptime: t)
            if case .finished(let rec) = phase {
                finishedRecord = rec
                break
            }
            if step % 30 == 29 {
                let gpsPhase = engine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: v, speedAccuracyMPS: 0.4, altitudeMeters: 50.0, horizontalAccuracyMeters: 5.0, gradePercent: 0, timestampUptime: t))
                if case .finished(let rec) = gpsPhase {
                    finishedRecord = rec
                    break
                }
            }
        }
        check(finishedRecord != nil, "0-100 acceleration run completes")
        if let rec = finishedRecord {
            check(rec.elapsedSeconds > 4.5 && rec.elapsedSeconds < 6.2, "0-100 elapsed realistic (\(rec.elapsedSeconds))")
            check(rec.split0To60Seconds != nil && (rec.split0To60Seconds ?? 0) < rec.elapsedSeconds, "0-60 split captured")
            check(rec.isSlopeValid, "Flat road marked valid")
            check(rec.peakG >= 0.5, "Peak G recorded")

            // 幂等重入检查：完赛后继续输入 IMU/GPS（包括瞬时丢星帧）不改写也不抹除结果
            let postPhase = engine.ingestIMU(longitudinalG: 0.9, timestampUptime: t + 0.033)
            check(postPhase == .finished(rec), "Finished state remains idempotent under subsequent IMU frames")
            let lostFixPhase = engine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: false, speedMPS: 0, speedAccuracyMPS: -1, altitudeMeters: 0, horizontalAccuracyMeters: -1, verticalAccuracyMeters: -1, gradePercent: 0, timestampUptime: t + 0.5))
            check(lostFixPhase == .finished(rec), "Transient GPS fix loss preserves finished run result")
        }

        // 3B. 静止起步 IMU 门控：未获 GPS 起步确认前，即使手机跌落产生 1.3g 假加速度 <2.5s 冲过 100 km/h 也不得提前完赛伪造 PB
        let dropEngine = AccelerationRunEngine(mode: .zeroTo100)
        var dtT: TimeInterval = 500.0
        _ = dropEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.0, speedAccuracyMPS: 0.4, altitudeMeters: 10, horizontalAccuracyMeters: 4, gradePercent: 0, timestampUptime: dtT))
        dtT += 1.1
        _ = dropEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.0, speedAccuracyMPS: 0.4, altitudeMeters: 10, horizontalAccuracyMeters: 4, gradePercent: 0, timestampUptime: dtT))
        check(dropEngine.phase == .ready, "Drop test armed")
        for _ in 0..<70 { // ~2.31s < 2.5s，若无 GPS 门控 1.35g 会冲破 30 m/s
            dtT += 0.033
            let p = dropEngine.ingestIMU(longitudinalG: 1.35, timestampUptime: dtT)
            if case .finished = p {
                check(false, "IMU-only drop without GPS launch confirmation must never finish run")
            }
        }
        // 超过 2.5s 仍无 GPS 速度应干净回退 .ready
        dtT += 0.30
        let reverted = dropEngine.ingestIMU(longitudinalG: 0.0, timestampUptime: dtT)
        check(reverted == .ready, "Fake high-G drop reverts to READY at 2.5s")

        // 3C. 高频 5Hz 外置 GPS（dt = 0.2s <= 0.25s）无 IMU 帧时仍正常积分距离
        let hfEngine = AccelerationRunEngine(mode: .zeroTo60)
        var ht: TimeInterval = 600.0
        _ = hfEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.0, speedAccuracyMPS: 0.4, altitudeMeters: 10, horizontalAccuracyMeters: 4, gradePercent: 0, timestampUptime: ht))
        ht += 1.2
        _ = hfEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.0, speedAccuracyMPS: 0.4, altitudeMeters: 10, horizontalAccuracyMeters: 4, gradePercent: 0, timestampUptime: ht))
        var hfRec: ApexDragRunRecord?
        for step in 1...15 {
            ht += 0.2 // 5Hz
            let sp = Double(step) * 1.4
            let p = hfEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: sp, speedAccuracyMPS: 0.4, altitudeMeters: 10, horizontalAccuracyMeters: 4, gradePercent: 0, timestampUptime: ht))
            if case .finished(let r) = p {
                hfRec = r
                break
            }
        }
        check(hfRec != nil && (hfRec?.distanceMeters ?? 0) > 15.0, "5Hz GPS-only run accumulates distance without self-locking")

        // 4. 0-60 mph + 无效垂直精度（vAcc = -1）不误判坡度 + GPS 距离兜底 + 45s 纯 GPS 超时
        let mphEngine = AccelerationRunEngine(mode: .zeroTo60MPH)
        var mt = 200.0
        _ = mphEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.0, speedAccuracyMPS: -1, altitudeMeters: 900.0, horizontalAccuracyMeters: 8.0, verticalAccuracyMeters: -1, gradePercent: 0, timestampUptime: mt))
        mt += 1.2
        _ = mphEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.0, speedAccuracyMPS: -1, altitudeMeters: 900.0, horizontalAccuracyMeters: 8.0, verticalAccuracyMeters: -1, gradePercent: 0, timestampUptime: mt))
        check(mphEngine.phase == .ready, "0-60 mph arms with speedAccuracy=-1 & hAcc=8m")
        var mphRecord: ApexDragRunRecord?
        for step in 1...8 {
            mt += 1.0
            let sp = Double(step) * 4.0
            let p = mphEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: sp, speedAccuracyMPS: 0.5, altitudeMeters: 10.0, horizontalAccuracyMeters: 5.0, verticalAccuracyMeters: -1, gradePercent: 0, timestampUptime: mt))
            if case .finished(let r) = p {
                mphRecord = r
                break
            }
        }
        check(mphRecord != nil, "0-60 mph run completes via GPS fallback")
        check((mphRecord?.distanceMeters ?? 0) > 40.0, "GPS-only fallback accumulates realistic distance")
        check(mphRecord?.isSlopeValid == true, "Invalid verticalAccuracy=-1 does not falsely invalidate run")

        // 5. 60-120 km/h 滚动跨线同步与完成
        let rollEngine = AccelerationRunEngine(mode: .sixtyTo120)
        var rt = 300.0
        _ = rollEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 55.0 / 3.6, speedAccuracyMPS: 0.4, altitudeMeters: 20, horizontalAccuracyMeters: 4, gradePercent: 0, timestampUptime: rt))
        check(rollEngine.phase == .ready, "60-120 arms below 58 km/h")
        rt += 1.0
        let crossPhase = rollEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 72.0 / 3.6, speedAccuracyMPS: 0.4, altitudeMeters: 20, horizontalAccuracyMeters: 4, gradePercent: 0, timestampUptime: rt))
        if case .running(_, let curSpeed, _, _) = crossPhase {
            check(abs(curSpeed - (72.0 / 3.6)) < 1e-5, "Rolling start advances estimatedSpeedMPS to current GPS speed")
        } else {
            check(false, "60-120 enters running after passing 60 km/h")
        }

        // 6. 100-0 刹停混合 GPS 滞后快速收尾 + 丢星帧不污染海拔
        let brakeEngine = AccelerationRunEngine(mode: .brake100To0)
        var bt = 400.0
        _ = brakeEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 29.0, speedAccuracyMPS: 0.4, altitudeMeters: 100, horizontalAccuracyMeters: 4, verticalAccuracyMeters: 3, gradePercent: 0, timestampUptime: bt))
        bt += 1.0
        _ = brakeEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 27.0, speedAccuracyMPS: 0.4, altitudeMeters: 100, horizontalAccuracyMeters: 4, verticalAccuracyMeters: 3, gradePercent: 0, timestampUptime: bt))
        // 丢星帧不应污染 lastValidGPS
        _ = brakeEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: false, speedMPS: 0, speedAccuracyMPS: -1, altitudeMeters: 0, horizontalAccuracyMeters: -1, verticalAccuracyMeters: -1, gradePercent: 0, timestampUptime: bt + 0.5))
        // 实车已刹停 GPS 报 0.0 m/s 应立即完成
        let brakeFinish = brakeEngine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 0.0, speedAccuracyMPS: 0.4, altitudeMeters: 100, horizontalAccuracyMeters: 4, verticalAccuracyMeters: 3, gradePercent: 0, timestampUptime: bt + 3.0))
        if case .finished(let br) = brakeFinish {
            check(br.isSlopeValid, "Dropped GPS fix frame does not corrupt end altitude / slope")
        } else {
            check(false, "Brake mode finishes immediately when GPS confirms 0 m/s")
        }

        // 7. Settings PB 保留机制（30+ 条记录不挤出其他模式 PB）& 批量删除
        let suite = "ApexGHostTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        MainActor.assumeIsolated {
            let settings = ApexSettings(defaults: defaults)
            settings.theme = .crimson
            settings.speedUnit = .mph
            settings.gAlertThreshold = 9.9
            check(abs(settings.gAlertThreshold - 1.50) < 1e-6, "gAlertThreshold clamped to 1.50")

            let pb0to100 = ApexDragRunRecord(
                mode: .zeroTo100,
                elapsedSeconds: 4.50,
                split0To60Seconds: 2.10,
                distanceMeters: 75,
                peakG: 0.72,
                slopePercent: 0.0,
                isSlopeValid: true,
                speedCurve: []
            )
            settings.appendRunRecord(pb0to100)
            // 追加 35 条 60-120 记录，检查 0-100 的 PB 是否依然被保留
            for i in 1...35 {
                settings.appendRunRecord(ApexDragRunRecord(
                    mode: .sixtyTo120,
                    elapsedSeconds: 5.0 + Double(i) * 0.1,
                    split0To60Seconds: nil,
                    distanceMeters: 120,
                    peakG: 0.45,
                    slopePercent: 0.0,
                    isSlopeValid: true,
                    speedCurve: []
                ))
            }
            check(settings.runRecords.count <= 30, "Record list bounded to 30")
            check(settings.personalBest(for: .zeroTo100)?.id == pb0to100.id, "0-100 PB preserved beyond 30 newer runs")

            let delIDs = Set(settings.runRecords.prefix(2).map(\.id))
            let beforeCount = settings.runRecords.count
            settings.deleteRunRecords(ids: delIDs)
            check(settings.runRecords.count == beforeCount - 2, "Batch deleteRunRecords removes exact count")
        }

        print("ALL APEXG HOST TEST SUITES PASSED!")
    }
}
