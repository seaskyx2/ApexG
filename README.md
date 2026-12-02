# ApexG

> **CarPlay Secondary Cockpit & GPS+IMU Drag Telemetry**
> Pure Offline · Zero Tracking · OLED Precision Instrumentation

[English](#english) · [简体中文](#简体中文)

---

## 简体中文

开车时车载中控屏运行 **CarPlay 导航与音乐**，支架上的 iPhone 即可摇身一变成为**永不息屏的赛车性能副屏**，补齐 CarPlay 原生界面从不显示的核心驾驶与赛道遥测数据。

### 核心功能

- **GPS 真实车速 & 道路坡度 / 海拔**：66–82pt 超大等宽真实多普勒车速（点击单位胶囊一键切换 `km/h` / `mph`）、16 段赛车渐进 LED 车速光条、道路实时坡度（%）与海拔 / 卫星精度指示。
- **Porsche Sport Chrono 风格 G-Force 性能球**：72 格精密机械外圈刻度、30Hz 纵/横向实时加速度光球与 20 帧动态光弧尾迹、四向峰值菱形包络；支持竖屏支架、横屏支架与中控台平躺模式**一键任意角度归零**（基于刚性设备坐标系锁定，车辆转弯 90°/180°/360° 绝不漂移），支持自定义 `0.40g–1.50g` 过载脉冲提醒。
- **GPS + 30Hz IMU 融合自动测速仪**：
  - 5 种专业模式：`0–100 km/h`、`0–60 km/h`、`0–60 mph`、`60–120 km/h` 滚动加速、`100–0 km/h` 制动距离与刹停计时；
  - 5 枚 F1 风格起步信号灯条，静止 1 秒自动五灯齐亮进入 `READY`，起步 30Hz 零延迟捉表；
  - 严格垂直精度校验的 Dragy 标准坡度判定（`VALID` / 坡度偏斜提示）、实时生长速度曲线、**Personal Best 性能榜单**与 3x 高清战报图片一键导出。
- **航空级双轴车身姿态仪**：扣除支架安装角后的实时车体俯仰（Pitch）与侧倾（Roll）角、±15°/±25° 警戒刻度与当趟极值记录。
- **夜间暗屏巡航（Stealth） & 前挡风 HUD 镜像**：
  - **Stealth**：极低眩光 OLED 纯黑巡航界面 + 动态合 G 圆环；
  - **HUD**：116pt 超清前挡风投影（单击切换镜像/正像，双击退出），同步投影 `READY` 与计时读秒；
  - **低打扰语音播报**：利用 `AVAudioSession` `.duckOthers` 柔和闪避音乐而不中断 CarPlay 导航与播放。
- **零追踪隐私承诺**：零联网、零广告、不保存任何经纬度轨迹；启动默认零定位弹窗，仅手动开启 GPS 副屏时按需请求授权。

### 连上 CarPlay 自动变身副屏

1. 打开 iPhone 系统 **快捷指令** App → 底部 **自动化** → 右上角 `+`
2. 选择 **CarPlay 车载** → **已连接** → **立即运行**
3. 添加操作：**打开 App → ApexG**

---

## English

While your car's head unit runs **CarPlay navigation and music**, mount your iPhone on the dashboard and turn it into an **always-on OLED performance telemetry cockpit** displaying real-time driving data CarPlay never shows.

### Key Highlights

- **True Doppler GPS Speed, Grade & Altitude**: Large monospaced speedometer (`km/h` / `mph` quick-toggle), 16-segment progressive shift-style LED speed bar, live road grade (%), altitude, and horizontal accuracy.
- **Sport Chrono-Inspired G-Force Telemetry**: 72-tick machined bezel dial, 30Hz longitudinal/lateral G-ball with 20-frame luminous arc trail, and 4-way peak envelope. Features **one-tap bracket zeroing** locked to rigid device axes (completely invariant under 90°/180°/360° vehicle turns) and configurable `0.40g–1.50g` overload pulse alerts.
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
├── ApexG/
│   ├── Core/        # Pure Swift physics math, run state machine, models, settings
│   ├── Sensors/     # 30Hz CoreMotion, on-demand CoreLocation, audio ducking, coordinator
│   ├── UI/          # OLED cockpit, G-Force dial, Drag timer, Attitude, HUD, Stealth, Leaderboard
│   ├── Assets.xcassets
│   ├── Info.plist
│   └── PrivacyInfo.xcprivacy
├── Tests/           # Host pure-Swift unit suite & XCTest suite
└── scripts/         # Reproducible xcassets & Xcode project generator
```

## Build & Test

```bash
# 1. Regenerate Xcode project & validate manifests
python3 scripts/generate_xcodeproj.py
plutil -lint ApexG/Info.plist ApexG/PrivacyInfo.xcprivacy

# 2. Run pure-Swift host physics & state-machine unit tests
swiftc -parse-as-library ApexG/Core/*.swift Tests/run_host_tests.swift -o /tmp/apexg_host_tests
/tmp/apexg_host_tests

# 3. Build iOS Simulator & test target (Swift 6 strict concurrency)
xcodebuild -project ApexG.xcodeproj -scheme ApexG -destination 'generic/platform=iOS Simulator' build-for-testing
```

> **Safety Notice**: Perform acceleration and braking tests strictly on closed tracks or legally permitted roadways. Keep your eyes on the road and rely on auto-arming and voice telemetry callouts.
