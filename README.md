<div align="center">
  <img src="ApexG/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="128" height="128" alt="ApexG Icon" style="border-radius: 28px;" />
  <h1>ApexG</h1>
  <p><strong>CarPlay Secondary Cockpit &amp; GPS+IMU Drag Telemetry</strong></p>
  <p>Pure Offline · Zero Tracking · OLED Precision Instrumentation</p>

  <p>
    <img src="https://img.shields.io/badge/iOS-17.0%2B-black?style=flat-square&logo=apple" alt="iOS 17.0+" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
    <img src="https://img.shields.io/badge/Privacy-Pure%20Offline%20%7C%20Zero%20Track-1EE88A?style=flat-square" alt="Pure Offline" />
    <img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="MIT License" />
  </p>

  <p>
    <a href="#简体中文">简体中文</a> · <a href="#english">English</a>
  </p>
</div>

---

## 简体中文

开车时车载中控屏运行 **CarPlay 导航与音乐**，支架上的 iPhone 即可摇身一变成为**永不息屏的赛车性能副屏**，补齐 CarPlay 原生界面从不显示的核心驾驶与赛道遥测数据。

### CarPlay 原生痛点 vs ApexG 副屏价值

| 模块 | CarPlay 原生痛点 | ApexG 副屏核心能力 |
| :--- | :--- | :--- |
| **真实车速 & 坡度海拔** | 导航角标极小、原车表盘普遍虚高，缺少道路坡度与海拔 | `66–82pt` 超大等宽多普勒 GPS 车速（点击切换 `km/h`/`mph`）+ 16 段 LED 速度光条 + 实时坡度（%）与海拔 |
| **G-Force 四向性能球** | CarPlay 完全不提供惯性G值显示 | 72 格机械表圈刻度 + 30Hz 实时纵/横向 G 球与 20 帧光弧尾迹；支持任意倾角支架与平躺 HUD **一键归零**（刚性设备坐标锁轴，转弯 90°/180° 零漂移） |
| **自动加速与制动测速** | 无测速计时功能 | 融合 1Hz GPS 与 30Hz IMU 起步捉表：支持 `0–100`、`0–60`、`0–60 mph`、`60–120`、`100–0` 刹停；F1 五灯信号条 + Dragy 坡度校验 + PB 榜单 + 3x 高清战报卡片 |
| **双轴车身姿态仪** | 仅极少数硬派越野车自带 | 扣除支架倾角后的实时车身俯仰（Pitch）与侧倾（Roll）角，配备 ±15°/±25° 警戒弧与当趟极值记录 |
| **夜间巡航 & 挡风 HUD** | 夜间高亮度刺眼且无法投影挡风玻璃 | **Stealth** 极暗巡航模式 + **HUD** 116pt 水平镜像投影（同步投射 READY 与秒表）；`.duckOthers` 语音播报不打断 CarPlay 音乐与导航 |
| **零轨迹离线隐私** | — | 零联网框架、零广告追踪、不落盘保存任何经纬度；默认零弹窗启动，仅主动开启 GPS 副屏时按需授权 |

### 4 套 OLED 赛道仪表面色

- **GT3 赛道绿** (`#1EE88A`) · **经典琥珀橙** (`#FF9500`) · **RS 竞速红** (`#FF3B30`) · **极简冰白** (`#E6F0FF`)

### 系统架构

```mermaid
flowchart LR
    subgraph Sensors [On-Demand Sensors]
        IMU["30Hz CoreMotion<br/>(Permission-Free)"]
        GPS["1Hz CoreLocation<br/>(In-Memory Only)"]
    end

    subgraph Core [Pure Swift Physics & Engine]
        Cal["ApexBracketCalibrator<br/>(Rigid Device-Axis Projection)"]
        Drag["AccelerationRunEngine<br/>(5-Mode Sensor Fusion)"]
    end

    subgraph Cockpit [SwiftUI OLED Cockpit]
        Main["Responsive Cockpit<br/>(iPhone Portrait/Landscape & iPad Triptych)"]
        HUD["Windshield HUD & Stealth Cruise"]
        Voice["AVAudioSession .duckOthers Voice"]
    end

    IMU --> Cal --> Drag
    GPS --> Drag
    Cal --> Main
    Drag --> Main
    Drag --> HUD
    Drag --> Voice
```

### 连上 CarPlay 自动变身副屏

1. 打开 iPhone 系统 **快捷指令** App → 底部 **自动化** → 右上角 `+`
2. 选择 **CarPlay 车载** → **已连接** → 勾选 **立即运行**
3. 添加操作：**打开 App → ApexG**

---

## English

While your car's head unit runs **CarPlay navigation and music**, mount your iPhone on the dashboard and turn it into an **always-on OLED performance telemetry cockpit** displaying real-time driving data CarPlay never shows.

### Key Highlights

- **True Doppler GPS Speed, Grade & Altitude**: Large monospaced speedometer (`km/h` / `mph` quick-toggle), 16-segment progressive shift-style LED speed bar, live road grade (%), altitude, and horizontal accuracy.
- **Sport Chrono-Inspired G-Force Telemetry**: 72-tick machined bezel dial, 30Hz longitudinal/lateral G-ball with 20-frame luminous arc trail, and 4-way peak envelope. Features **one-tap bracket zeroing** locked to rigid device axes (invariant under 90°/180°/360° vehicle turns) and configurable `0.40g–1.50g` overload pulse alerts.
- **GPS + 30Hz IMU Drag Timer**:
  - 5 modes: `0–100 km/h`, `0–60 km/h`, `0–60 mph`, `60–120 km/h` roll, and `100–0 km/h` braking;
  - 5-light F1-style launch bar, automatic standstill arming, sub-frame IMU launch detection, Dragy-style slope validation gated on GPS vertical accuracy, live speed curve, **Personal Best Leaderboard**, and 3x Retina Telemetry Share Cards.
- **Dual-Axis Aircraft Attitude Gauge**: Real-time bracket-compensated vehicle Pitch & Roll with ±15°/±25° hazard arcs and session peak tracking.
- **Night Stealth Cruise & Windshield HUD Mirror**: Ultra-dim OLED night mode, 116pt HUD projection (single-tap mirror flip, double-tap exit), and non-intrusive `duckOthers` voice callouts that never interrupt CarPlay audio.
- **100% Offline & Zero-Track Privacy**: Zero network frameworks, zero analytics, and zero coordinate persistence. Launches permission-free in IMU mode and requests `WhenInUse` location strictly on demand.

---

## Project Structure

```text
ApexG/
├── .github/workflows/ci.yml   # macOS Swift 6 host tests + iOS Simulator CI
├── ApexG/
│   ├── Core/                  # Pure Swift physics math, run state machine, models, settings
│   ├── Sensors/               # 30Hz CoreMotion, on-demand CoreLocation, audio ducking, coordinator
│   ├── UI/                    # OLED cockpit, G-Force dial, Drag timer, Attitude, HUD, Stealth, Leaderboard
│   ├── Assets.xcassets
│   ├── Info.plist
│   └── PrivacyInfo.xcprivacy
├── Tests/                     # Host pure-Swift unit suite & XCTest suite
└── scripts/                   # Reproducible xcassets & Xcode project generator
```

## Build & Test

```bash
# 1. Regenerate Xcode project & validate manifests
python3 scripts/generate_xcodeproj.py
plutil -lint ApexG/Info.plist ApexG/PrivacyInfo.xcprivacy

# 2. Run pure-Swift host physics & state-machine unit tests
tmpdir=$(mktemp -d)
swiftc -swift-version 6 -parse-as-library ApexG/Core/*.swift Tests/run_host_tests.swift -o "$tmpdir/apexg_host_tests"
"$tmpdir/apexg_host_tests"

# 3. Build iOS Simulator & test target (Swift 6 strict concurrency)
xcodebuild -project ApexG.xcodeproj -scheme ApexG -destination 'generic/platform=iOS Simulator' build-for-testing
```

> **Safety Notice**: Perform acceleration and braking tests strictly on closed tracks or legally permitted roadways. Keep your eyes on the road and rely on auto-arming and voice telemetry callouts.
