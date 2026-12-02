import XCTest
@testable import ApexG

final class ApexGTests: XCTestCase {
    func testCalibrationAndYawInvariance() {
        let uprightRot = ApexMat3(
            m11: 1, m12: 0, m13: 0,
            m21: 0, m22: 0, m23: -1,
            m31: 0, m32: 1, m33: 0
        )
        let cal = ApexBracketCalibrator.calibrate(from: uprightRot, gravityDevice: ApexVec3(x: 0, y: -1, z: 0))
        XCTAssertTrue(cal.isCalibrated)
        XCTAssertFalse(cal.isFlatMount)

        // 模拟车身右转 90 度后的新旋转矩阵
        let yaw90 = ApexMat3(
            m11: 0, m12: -1, m13: 0,
            m21: 1, m22: 0, m23: 0,
            m31: 0, m32: 0, m33: 1
        )
        let rotated = ApexMat3(
            m11: yaw90.m11 * uprightRot.m11 + yaw90.m12 * uprightRot.m21 + yaw90.m13 * uprightRot.m31,
            m12: yaw90.m11 * uprightRot.m12 + yaw90.m12 * uprightRot.m22 + yaw90.m13 * uprightRot.m32,
            m13: yaw90.m11 * uprightRot.m13 + yaw90.m12 * uprightRot.m23 + yaw90.m13 * uprightRot.m33,
            m21: yaw90.m21 * uprightRot.m11 + yaw90.m22 * uprightRot.m21 + yaw90.m23 * uprightRot.m31,
            m22: yaw90.m21 * uprightRot.m12 + yaw90.m22 * uprightRot.m22 + yaw90.m23 * uprightRot.m32,
            m23: yaw90.m21 * uprightRot.m13 + yaw90.m22 * uprightRot.m23 + yaw90.m23 * uprightRot.m33,
            m31: yaw90.m31 * uprightRot.m11 + yaw90.m32 * uprightRot.m21 + yaw90.m33 * uprightRot.m31,
            m32: yaw90.m31 * uprightRot.m12 + yaw90.m32 * uprightRot.m22 + yaw90.m33 * uprightRot.m32,
            m33: yaw90.m31 * uprightRot.m13 + yaw90.m32 * uprightRot.m23 + yaw90.m33 * uprightRot.m33
        )

        let out = cal.decompose(rotation: rotated, userAccelerationG: ApexVec3(x: -0.5, y: 0, z: -0.7), gravityDevice: ApexVec3(x: 0, y: -1, z: 0))
        XCTAssertEqual(out.longitudinalG, 0.7, accuracy: 1e-5)
        XCTAssertEqual(out.lateralG, -0.5, accuracy: 1e-5)
    }

    func testBrake100To0RunEngine() {
        let engine = AccelerationRunEngine(mode: .brake100To0)
        var t = 10.0
        _ = engine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 29.0, speedAccuracyMPS: 0.4, altitudeMeters: 100.0, horizontalAccuracyMeters: 5.0, gradePercent: 0, timestampUptime: t))
        XCTAssertEqual(engine.phase, .ready)

        t += 1.0
        _ = engine.ingestGPS(ApexGPSSnapshot(authState: .authorized, isRunning: true, hasFix: true, speedMPS: 27.5, speedAccuracyMPS: 0.4, altitudeMeters: 100.0, horizontalAccuracyMeters: 5.0, gradePercent: 0, timestampUptime: t))
        if case .running = engine.phase {} else {
            XCTFail("Expected running after passing 100 km/h braking threshold")
        }

        var v = 27.5
        var record: ApexDragRunRecord?
        for _ in 0..<150 {
            t += 0.033
            v -= 0.9 * 9.80665 * 0.033
            let p = engine.ingestIMU(longitudinalG: -0.9, timestampUptime: t)
            if case .finished(let r) = p {
                record = r
                break
            }
        }
        XCTAssertNotNil(record)
        XCTAssertEqual(record?.isSlopeValid, true)
        XCTAssertGreaterThan(record?.peakG ?? 0, 0.8)
    }
}
