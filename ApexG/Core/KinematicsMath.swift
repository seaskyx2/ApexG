import Foundation

/// 3D 向量（零外部框架依赖，支持全平台宿主机单测）
public struct ApexVec3: Sendable, Equatable {
    public var x: Double
    public var y: Double
    public var z: Double

    public static let zero = ApexVec3(x: 0, y: 0, z: 0)

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public func dot(_ other: ApexVec3) -> Double {
        x * other.x + y * other.y + z * other.z
    }

    public func cross(_ other: ApexVec3) -> ApexVec3 {
        ApexVec3(
            x: y * other.z - z * other.y,
            y: z * other.x - x * other.z,
            z: x * other.y - y * other.x
        )
    }

    public var length: Double {
        sqrt(x * x + y * y + z * z)
    }

    public func normalized() -> ApexVec3 {
        let len = length
        guard len > 1e-9 else { return ApexVec3(x: 0, y: 0, z: 1) }
        return ApexVec3(x: x / len, y: y / len, z: z / len)
    }

    public static func - (lhs: ApexVec3, rhs: ApexVec3) -> ApexVec3 {
        ApexVec3(x: lhs.x - rhs.x, y: lhs.y - rhs.y, z: lhs.z - rhs.z)
    }

    public static func * (lhs: ApexVec3, scalar: Double) -> ApexVec3 {
        ApexVec3(x: lhs.x * scalar, y: lhs.y * scalar, z: lhs.z * scalar)
    }
}

/// 3x3 旋转矩阵（与 CMRotationMatrix 内存/语义完全对应：设备坐标 -> 世界参考系）
public struct ApexMat3: Sendable, Equatable {
    public var m11, m12, m13: Double
    public var m21, m22, m23: Double
    public var m31, m32, m33: Double

    public static let identity = ApexMat3(
        m11: 1, m12: 0, m13: 0,
        m21: 0, m22: 1, m23: 0,
        m31: 0, m32: 0, m33: 1
    )

    public init(
        m11: Double, m12: Double, m13: Double,
        m21: Double, m22: Double, m23: Double,
        m31: Double, m32: Double, m33: Double
    ) {
        self.m11 = m11; self.m12 = m12; self.m13 = m13
        self.m21 = m21; self.m22 = m22; self.m23 = m23
        self.m31 = m31; self.m32 = m32; self.m33 = m33
    }

    /// 设备本地向量变换到世界参考系（CMRotationMatrix 行主序约定）
    public func transformDeviceToWorld(_ v: ApexVec3) -> ApexVec3 {
        ApexVec3(
            x: m11 * v.x + m12 * v.y + m13 * v.z,
            y: m21 * v.x + m22 * v.y + m23 * v.z,
            z: m31 * v.x + m32 * v.y + m33 * v.z
        )
    }

    /// 逆矩阵（正交矩阵转置）：世界参考系向量变换到设备本地系
    public func transformWorldToDevice(_ v: ApexVec3) -> ApexVec3 {
        ApexVec3(
            x: m11 * v.x + m21 * v.y + m31 * v.z,
            y: m12 * v.x + m22 * v.y + m32 * v.z,
            z: m13 * v.x + m23 * v.y + m33 * v.z
        )
    }

    /// 设备背面方向 (-Z_dev) 在世界系的方向向量
    public var backNormalInWorld: ApexVec3 {
        transformDeviceToWorld(ApexVec3(x: 0, y: 0, z: -1)).normalized()
    }

    /// 设备顶部方向 (+Y_dev) 在世界系的方向向量
    public var topAxisInWorld: ApexVec3 {
        transformDeviceToWorld(ApexVec3(x: 0, y: 1, z: 0)).normalized()
    }
}

/// 车载支架 3D 校准器：将车体正前/右侧/垂直正交轴锁定在设备局部坐标系中，确保车辆任意转向后 G 值投影零漂移
public struct ApexBracketCalibrator: Sendable, Equatable {
    public let isCalibrated: Bool
    public let isFlatMount: Bool
    /// 设备局部坐标系下的车头正前方单位向量
    public let forwardInDevice: ApexVec3
    /// 设备局部坐标系下的车体右侧单位向量
    public let rightInDevice: ApexVec3
    /// 设备局部坐标系下的垂直天向单位向量
    public let upInDevice: ApexVec3

    public static let uncalibrated = ApexBracketCalibrator(
        isCalibrated: false,
        isFlatMount: false,
        forwardInDevice: ApexVec3(x: 0, y: 0, z: -1),
        rightInDevice: ApexVec3(x: 1, y: 0, z: 0),
        upInDevice: ApexVec3(x: 0, y: 1, z: 0)
    )

    private static func deriveVehicleAxesInDevice(from rotation: ApexMat3) -> (isFlat: Bool, forwardDev: ApexVec3, rightDev: ApexVec3, upDev: ApexVec3) {
        let upWorld = ApexVec3(x: 0, y: 0, z: 1)
        let backWorld = rotation.backNormalInWorld
        let isFlat = abs(backWorld.dot(upWorld)) > 0.85

        let rawForward = isFlat ? rotation.topAxisInWorld : backWorld
        let horizForward = ApexVec3(x: rawForward.x, y: rawForward.y, z: 0)
        let forwardWorld: ApexVec3
        if horizForward.length > 0.15 {
            forwardWorld = horizForward.normalized()
        } else {
            let alt = rotation.topAxisInWorld
            let altHoriz = ApexVec3(x: alt.x, y: alt.y, z: 0)
            forwardWorld = altHoriz.length > 0.1 ? altHoriz.normalized() : ApexVec3(x: 0, y: 1, z: 0)
        }

        // 右手系：若 Forward=(0,1,0)(北), Up=(0,0,1)(天), Forward × Up = (1,0,0)(东/右侧)
        let rightWorld = forwardWorld.cross(upWorld).normalized()

        let forwardDev = rotation.transformWorldToDevice(forwardWorld).normalized()
        let rightDev = rotation.transformWorldToDevice(rightWorld).normalized()
        let upDev = rotation.transformWorldToDevice(upWorld).normalized()
        return (isFlat, forwardDev, rightDev, upDev)
    }

    public static func calibrate(from rotation: ApexMat3, gravityDevice: ApexVec3) -> ApexBracketCalibrator {
        _ = gravityDevice
        let axes = deriveVehicleAxesInDevice(from: rotation)
        return ApexBracketCalibrator(
            isCalibrated: true,
            isFlatMount: axes.isFlat,
            forwardInDevice: axes.forwardDev,
            rightInDevice: axes.rightDev,
            upInDevice: axes.upDev
        )
    }

    /// 将当前设备瞬时姿态下的用户加速度 (G) 分解为车体纵/横向 G 及相对 Pitch/Roll 角
    public func decompose(
        rotation: ApexMat3,
        userAccelerationG: ApexVec3,
        gravityDevice: ApexVec3
    ) -> (longitudinalG: Double, lateralG: Double, verticalG: Double, pitchDegrees: Double, rollDegrees: Double) {
        _ = gravityDevice
        let activeForwardDev: ApexVec3
        let activeRightDev: ApexVec3
        let activeUpDev: ApexVec3

        if isCalibrated {
            activeForwardDev = forwardInDevice
            activeRightDev = rightInDevice
            activeUpDev = upInDevice
        } else {
            let liveAxes = Self.deriveVehicleAxesInDevice(from: rotation)
            activeForwardDev = liveAxes.forwardDev
            activeRightDev = liveAxes.rightDev
            activeUpDev = liveAxes.upDev
        }

        // 在刚性固定于支架的设备局部坐标系直接投影：无论车身绕航向角转过 90°/180°/360°，车体纵/横轴永不漂移
        let lonG = sanitizeFinite(userAccelerationG.dot(activeForwardDev))
        let latG = sanitizeFinite(userAccelerationG.dot(activeRightDev))
        let verG = sanitizeFinite(userAccelerationG.dot(activeUpDev))

        let pitchDeg: Double
        let rollDeg: Double
        if isCalibrated {
            // 将固定在支架上的车体前向与右向轴随当前姿态映射回世界水平面，测出相对车体俯仰与侧倾角
            let curForwardWorld = rotation.transformDeviceToWorld(activeForwardDev)
            let curRightWorld = rotation.transformDeviceToWorld(activeRightDev)
            pitchDeg = sanitizeFinite(asin(max(-1.0, min(1.0, curForwardWorld.z))) * 180.0 / .pi)
            rollDeg = sanitizeFinite(-asin(max(-1.0, min(1.0, curRightWorld.z))) * 180.0 / .pi)
        } else {
            let back = rotation.backNormalInWorld
            let right = rotation.transformDeviceToWorld(ApexVec3(x: 1, y: 0, z: 0))
            pitchDeg = sanitizeFinite(asin(max(-1.0, min(1.0, back.z))) * 180.0 / .pi)
            rollDeg = sanitizeFinite(-asin(max(-1.0, min(1.0, right.z))) * 180.0 / .pi)
        }

        return (lonG, latG, verG, pitchDeg, rollDeg)
    }

    private func sanitizeFinite(_ v: Double) -> Double {
        v.isFinite ? v : 0
    }
}

public enum ApexKinematicsMath {
    /// 线性插值精确过线时间：t0 时刻速度 v0，t1 时刻速度 v1，求到达 target 的精确时刻
    public static func interpolateCrossingTime(
        t0: Double,
        v0: Double,
        t1: Double,
        v1: Double,
        target: Double
    ) -> Double {
        let dv = v1 - v0
        guard abs(dv) > 1e-6, t1 >= t0 else { return t1 }
        let ratio = max(0.0, min(1.0, (target - v0) / dv))
        return t0 + (t1 - t0) * ratio
    }

    /// 根据海拔变化与行驶距离计算坡度百分比（%）
    public static func gradePercent(altitudeDeltaMeters: Double, horizontalDistanceMeters: Double) -> Double {
        guard horizontalDistanceMeters >= 15.0, altitudeDeltaMeters.isFinite else { return 0 }
        let pct = (altitudeDeltaMeters / horizontalDistanceMeters) * 100.0
        return max(-45.0, min(45.0, pct))
    }
}
