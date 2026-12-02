import argparse
import json
import os
import subprocess
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS_DIR = os.path.join(ROOT, "ApexG", "Assets.xcassets")
ICON_SET = os.path.join(ASSETS_DIR, "AppIcon.appiconset")
LAUNCH_COLOR_SET = os.path.join(ASSETS_DIR, "LaunchBackground.colorset")


def ensure_assets_metadata(icon_path: str):
    os.makedirs(ICON_SET, exist_ok=True)
    os.makedirs(LAUNCH_COLOR_SET, exist_ok=True)

    with open(os.path.join(ASSETS_DIR, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)

    with open(os.path.join(LAUNCH_COLOR_SET, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump(
            {
                "colors": [
                    {
                        "color": {
                            "color-space": "srgb",
                            "components": {"alpha": "1.000", "blue": "0.000", "green": "0.000", "red": "0.000"},
                        },
                        "idiom": "universal",
                    }
                ],
                "info": {"author": "xcode", "version": 1},
            },
            f,
            indent=2,
        )

    with open(os.path.join(ICON_SET, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump(
            {
                "images": [
                    {
                        "filename": os.path.basename(icon_path),
                        "idiom": "universal",
                        "platform": "ios",
                        "size": "1024x1024",
                    }
                ],
                "info": {"author": "xcode", "version": 1},
            },
            f,
            indent=2,
        )


def render_luxury_chronograph_icon(out_png: str):
    swift_code = r"""
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 2048x2048 2x 超采样渲染 -> Lanczos 下采样至 1024x1024 不透明 RGB PNG
let hiSize = 2048
let outSize = 1024

func makeBitmap(width: Int, height: Int) -> NSBitmapImageRep {
    return NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
}

let hiRep = makeBitmap(width: hiSize, height: hiSize)
NSGraphicsContext.saveGraphicsState()
let nsCtx = NSGraphicsContext(bitmapImageRep: hiRep)!
nsCtx.imageInterpolation = .high
NSGraphicsContext.current = nsCtx
let ctx = nsCtx.cgContext
let rgb = CGColorSpaceCreateDeviceRGB()

let W = CGFloat(hiSize)
let H = CGFloat(hiSize)
let center = CGPoint(x: W * 0.5, y: H * 0.5)

func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: rgb, components: [r, g, b, a])!
}

// 1. 纯黑微碳纤深邃底色（不透明基底，iOS 无白边无缝裁切）
ctx.setFillColor(col(0.014, 0.017, 0.024, 1.0))
ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

let bgGrad = CGGradient(
    colorsSpace: rgb,
    colors: [col(0.065, 0.080, 0.112), col(0.022, 0.027, 0.038), col(0.006, 0.008, 0.012)] as CFArray,
    locations: [0.0, 0.55, 1.0]
)!
ctx.drawRadialGradient(
    bgGrad,
    startCenter: CGPoint(x: W * 0.5, y: H * 0.62),
    startRadius: 20,
    endCenter: center,
    endRadius: W * 0.68,
    options: [.drawsAfterEndLocation]
)

// 极克制的锻造碳交叉暗纹（增加近看质感，不抢主视觉）
ctx.saveGState()
ctx.setStrokeColor(col(1, 1, 1, 0.016))
ctx.setLineWidth(2.0)
let step: CGFloat = 44
var offset: CGFloat = -W
while offset < W * 2 {
    ctx.move(to: CGPoint(x: offset, y: 0))
    ctx.addLine(to: CGPoint(x: offset + H, y: H))
    offset += step
}
ctx.strokePath()
ctx.restoreGState()

// 2. 精密深钛拉丝金属外圈表圈（Bezel）
let bezelOuterR: CGFloat = 780
let bezelInnerR: CGFloat = 678
let bezelMidR = (bezelOuterR + bezelInnerR) * 0.5
let bezelWidth = bezelOuterR - bezelInnerR

// 外圈暗影压槽
ctx.setStrokeColor(col(0, 0, 0, 0.85))
ctx.setLineWidth(bezelWidth + 24)
ctx.strokeEllipse(in: CGRect(x: center.x - bezelMidR, y: center.y - bezelMidR, width: bezelMidR * 2, height: bezelMidR * 2))

// 表圈金属环填充与顶部光照高光
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: center.x - bezelOuterR, y: center.y - bezelOuterR, width: bezelOuterR * 2, height: bezelOuterR * 2))
ctx.addEllipse(in: CGRect(x: center.x - bezelInnerR, y: center.y - bezelInnerR, width: bezelInnerR * 2, height: bezelInnerR * 2))
ctx.clip(using: .evenOdd)

let titaniumGrad = CGGradient(
    colorsSpace: rgb,
    colors: [col(0.24, 0.27, 0.32), col(0.11, 0.13, 0.16), col(0.055, 0.065, 0.085), col(0.16, 0.18, 0.22)] as CFArray,
    locations: [0.0, 0.35, 0.72, 1.0]
)!
ctx.drawLinearGradient(
    titaniumGrad,
    start: CGPoint(x: W * 0.25, y: H),
    end: CGPoint(x: W * 0.75, y: 0),
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
)

// 同心精密车削拉丝环纹
for rOff in stride(from: bezelInnerR + 4, to: bezelOuterR - 4, by: 6.0) {
    ctx.setStrokeColor(col(1, 1, 1, 0.03))
    ctx.setLineWidth(1.4)
    ctx.strokeEllipse(in: CGRect(x: center.x - rOff, y: center.y - rOff, width: rOff * 2, height: rOff * 2))
}
ctx.restoreGState()

// 表圈内外倒角精密金属高光丝线
ctx.setStrokeColor(col(1, 1, 1, 0.26))
ctx.setLineWidth(3.0)
ctx.strokeEllipse(in: CGRect(x: center.x - bezelOuterR, y: center.y - bezelOuterR, width: bezelOuterR * 2, height: bezelOuterR * 2))
ctx.setStrokeColor(col(1, 1, 1, 0.16))
ctx.setLineWidth(2.5)
ctx.strokeEllipse(in: CGRect(x: center.x - bezelInnerR, y: center.y - bezelInnerR, width: bezelInnerR * 2, height: bezelInnerR * 2))

// 3. 表盘深渊凹陷底面（Dial Cavity）
let dialGrad = CGGradient(
    colorsSpace: rgb,
    colors: [col(0.032, 0.042, 0.058), col(0.010, 0.014, 0.020), col(0.004, 0.006, 0.010)] as CFArray,
    locations: [0.0, 0.65, 1.0]
)!
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: center.x - bezelInnerR, y: center.y - bezelInnerR, width: bezelInnerR * 2, height: bezelInnerR * 2))
ctx.clip()
ctx.drawRadialGradient(dialGrad, startCenter: center, startRadius: 10, endCenter: center, endRadius: bezelInnerR, options: [])
ctx.restoreGState()

// 4. 60 格激光雕刻精密表圈刻度 + 12 点赛道翠绿夜光基准标
let emerald = col(0.118, 0.910, 0.541, 1.0)
let emeraldBright = col(0.45, 0.98, 0.74, 1.0)

for i in 0..<60 {
    let angle = (CGFloat(i) / 60.0) * .pi * 2.0
    let isQuarter = (i % 15 == 0)
    let isMajor = (i % 5 == 0)

    if i == 15 {
        // 12 点位置（CoreGraphics Y 向上，pi/2 是正上方）改为醒目的赛道发光基准梯形标
        continue
    }

    let rOut = bezelInnerR - 14
    let rIn = rOut - (isQuarter ? 54 : (isMajor ? 38 : 20))
    let lw: CGFloat = isQuarter ? 9.0 : (isMajor ? 6.0 : 3.0)
    let alpha: CGFloat = isQuarter ? 0.88 : (isMajor ? 0.52 : 0.24)

    ctx.setStrokeColor(col(0.90, 0.94, 0.99, alpha))
    ctx.setLineWidth(lw)
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: center.x + cos(angle) * rIn, y: center.y + sin(angle) * rIn))
    ctx.addLine(to: CGPoint(x: center.x + cos(angle) * rOut, y: center.y + sin(angle) * rOut))
    ctx.strokePath()
}

// 12 点正上方精密赛道绿双条基准标（类似 GT3 Sport Chrono 12点回正标）
let topMarkerOuter = bezelInnerR - 10
let topMarkerInner = bezelInnerR - 74
ctx.setFillColor(emerald)
let markerPath = CGMutablePath()
markerPath.move(to: CGPoint(x: center.x - 16, y: center.y + topMarkerOuter))
markerPath.addLine(to: CGPoint(x: center.x + 16, y: center.y + topMarkerOuter))
markerPath.addLine(to: CGPoint(x: center.x + 9, y: center.y + topMarkerInner))
markerPath.addLine(to: CGPoint(x: center.x - 9, y: center.y + topMarkerInner))
markerPath.closeSubpath()
ctx.addPath(markerPath)
ctx.fillPath()

// 5. 同心 G-Force 光学准星环（0.5G / 1.0G）+ 精细十字准星
let r10G: CGFloat = 450
let r05G: CGFloat = 225

ctx.setStrokeColor(col(0.88, 0.93, 1.0, 0.26))
ctx.setLineWidth(4.5)
ctx.strokeEllipse(in: CGRect(x: center.x - r10G, y: center.y - r10G, width: r10G * 2, height: r10G * 2))

ctx.saveGState()
ctx.setStrokeColor(col(0.88, 0.93, 1.0, 0.16))
ctx.setLineWidth(3.2)
ctx.setLineDash(phase: 0, lengths: [14, 14])
ctx.strokeEllipse(in: CGRect(x: center.x - r05G, y: center.y - r05G, width: r05G * 2, height: r05G * 2))
ctx.restoreGState()

// 精细十字线（避开中心小圆）
ctx.setStrokeColor(col(0.88, 0.94, 1.0, 0.18))
ctx.setLineWidth(3.0)
let crossExtent = bezelInnerR - 92
ctx.move(to: CGPoint(x: center.x - crossExtent, y: center.y))
ctx.addLine(to: CGPoint(x: center.x - 30, y: center.y))
ctx.move(to: CGPoint(x: center.x + 30, y: center.y))
ctx.addLine(to: CGPoint(x: center.x + crossExtent, y: center.y))
ctx.move(to: CGPoint(x: center.x, y: center.y - crossExtent))
ctx.addLine(to: CGPoint(x: center.x, y: center.y - 30))
ctx.move(to: CGPoint(x: center.x, y: center.y + 30))
ctx.addLine(to: CGPoint(x: center.x, y: center.y + crossExtent))
ctx.strokePath()

// 中心精密陀螺原点环
ctx.setStrokeColor(col(1, 1, 1, 0.35))
ctx.setLineWidth(3.5)
ctx.strokeEllipse(in: CGRect(x: center.x - 18, y: center.y - 18, width: 36, height: 36))

// 6. 核心英雄元素：从中心延展至右上 Apex 极限点（~40°）的发光动态 G-Force 尾迹弧与蓝宝石能源球
let apexPoint = CGPoint(x: center.x + 332, y: center.y + 298) // 距圆心约 446px，紧贴 1.0G 环
let ctrlPoint = CGPoint(x: center.x + 215, y: center.y + 42)

// 多层光学环境泛光尾迹（模拟 OLED 长曝光轨迹）
let arcPath = CGMutablePath()
arcPath.move(to: center)
arcPath.addQuadCurve(to: apexPoint, control: ctrlPoint)

let trailLayers: [(CGFloat, CGFloat)] = [
    (84, 0.07),
    (48, 0.14),
    (26, 0.35),
    (12, 0.92),
]
for (lw, alpha) in trailLayers {
    ctx.setStrokeColor(col(0.118, 0.910, 0.541, alpha))
    ctx.setLineWidth(lw)
    ctx.setLineCap(.round)
    ctx.addPath(arcPath)
    ctx.strokePath()
}

// 轨迹内核亮丝
ctx.setStrokeColor(emeraldBright)
ctx.setLineWidth(4.5)
ctx.setLineCap(.round)
ctx.addPath(arcPath)
ctx.strokePath()

// Apex 光球多层环境辉光
let haloGrad = CGGradient(
    colorsSpace: rgb,
    colors: [col(0.118, 0.910, 0.541, 0.52), col(0.118, 0.910, 0.541, 0.14), col(0.118, 0.910, 0.541, 0.0)] as CFArray,
    locations: [0.0, 0.45, 1.0]
)!
ctx.drawRadialGradient(haloGrad, startCenter: apexPoint, startRadius: 20, endCenter: apexPoint, endRadius: 260, options: [])

// 光球主体（径向立体宝石球面）
let orbR: CGFloat = 92
let orbGrad = CGGradient(
    colorsSpace: rgb,
    colors: [col(0.75, 1.0, 0.88), emerald, col(0.05, 0.58, 0.34)] as CFArray,
    locations: [0.0, 0.48, 1.0]
)!
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: apexPoint.x - orbR, y: apexPoint.y - orbR, width: orbR * 2, height: orbR * 2))
ctx.clip()
ctx.drawRadialGradient(
    orbGrad,
    startCenter: CGPoint(x: apexPoint.x - 26, y: apexPoint.y + 28),
    startRadius: 6,
    endCenter: apexPoint,
    endRadius: orbR,
    options: [.drawsAfterEndLocation]
)
ctx.restoreGState()

// 光球精密纯白外缘边环 + 顶部玻璃点状高光
ctx.setStrokeColor(col(1, 1, 1, 0.96))
ctx.setLineWidth(11.0)
ctx.strokeEllipse(in: CGRect(x: apexPoint.x - orbR, y: apexPoint.y - orbR, width: orbR * 2, height: orbR * 2))

ctx.setFillColor(col(1, 1, 1, 0.78))
ctx.fillEllipse(in: CGRect(x: apexPoint.x - 36, y: apexPoint.y + 26, width: 32, height: 20))

// 7. 极克制的蓝宝石表镜顶部曲面反光（增强顶级腕表/精密仪质感）
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: center.x - bezelOuterR + 12, y: center.y - bezelOuterR + 12, width: (bezelOuterR - 12) * 2, height: (bezelOuterR - 12) * 2))
ctx.clip()
let glassGrad = CGGradient(
    colorsSpace: rgb,
    colors: [col(1, 1, 1, 0.13), col(1, 1, 1, 0.03), col(1, 1, 1, 0.0)] as CFArray,
    locations: [0.0, 0.55, 1.0]
)!
ctx.drawLinearGradient(
    glassGrad,
    start: CGPoint(x: W * 0.5, y: center.y + bezelOuterR),
    end: CGPoint(x: W * 0.5, y: center.y + 60),
    options: []
)
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()

// Lanczos 下采样输出 1024x1024 不透明 RGB PNG
let hiCG = hiRep.cgImage!
let ciInput = CIImage(cgImage: hiCG)
let filter = CIFilter(name: "CILanczosScaleTransform")!
filter.setValue(ciInput, forKey: kCIInputImageKey)
filter.setValue(0.5, forKey: kCIInputScaleKey)
filter.setValue(1.0, forKey: kCIInputAspectRatioKey)
let ciOutput = filter.outputImage!
let ciContext = CIContext(options: [.useSoftwareRenderer: false])
let outCG = ciContext.createCGImage(ciOutput, from: CGRect(x: 0, y: 0, width: outSize, height: outSize))!

let opaqueCtx = CGContext(
    data: nil,
    width: outSize,
    height: outSize,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: rgb,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!
opaqueCtx.setFillColor(col(0.0, 0.0, 0.0, 1.0))
opaqueCtx.fill(CGRect(x: 0, y: 0, width: outSize, height: outSize))
opaqueCtx.draw(outCG, in: CGRect(x: 0, y: 0, width: outSize, height: outSize))
let opaqueCG = opaqueCtx.makeImage()!
let dst = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dst, opaqueCG, nil)
CGImageDestinationFinalize(dst)
"""

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp_swift = os.path.join(tmpdir, "render_icon.swift")
        clang_cache = os.path.join(tmpdir, "clang-cache")
        os.makedirs(clang_cache, exist_ok=True)
        with open(tmp_swift, "w", encoding="utf-8") as tf:
            tf.write(swift_code)
        env = dict(os.environ, TMPDIR=tmpdir, CLANG_MODULE_CACHE_PATH=clang_cache)
        subprocess.run(["swift", tmp_swift, out_png], check=True, env=env)


def main():
    parser = argparse.ArgumentParser(description="Maintain ApexG xcassets metadata and optionally render AppIcon.")
    parser.add_argument("--render", action="store_true", help="Render 2x supersampled luxury chronograph AppIcon.")
    args = parser.parse_args()

    icon_path = os.path.join(ICON_SET, "AppIcon-1024.png")
    os.makedirs(ICON_SET, exist_ok=True)
    if args.render or not os.path.exists(icon_path):
        render_luxury_chronograph_icon(icon_path)
    ensure_assets_metadata(icon_path)
    print(f"Prepared AppIcon & xcassets at {icon_path}")


if __name__ == "__main__":
    main()
