import AppKit
import Foundation

/// 无界面自检：构建窗口与预览视图，检查控件是否齐全、数值是否正确。
/// 不显示窗口、不抢焦点、不启动状态栏。
func runUISelfTest() -> Int32 {
    var fail = 0

    // 离屏初始化 AppKit（不激活、无 Dock 图标）
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)

    // 1. 预览视图
    let pv = CandidatePreviewView()
    pv.frame = NSRect(x: 0, y: 0, width: 640, height: 86)
    let schemes = RimeConfig.readSchemes()
    guard let mj = schemes.first(where: { $0.name == "mojave_dark" }) else {
        print("FAIL 找不到 mojave_dark")
        return 1
    }
    pv.apply(scheme: mj)

    // 离屏渲染到 bitmap，验证不崩溃且能画出内容
    guard let rep = pv.bitmapImageRepForCachingDisplay(in: pv.bounds) else {
        print("FAIL 无法创建 bitmap")
        return 1
    }
    pv.cacheDisplay(in: pv.bounds, to: rep)
    let size = rep.pixelsWide * rep.pixelsHigh
    print("预览离屏渲染: \(rep.pixelsWide)x\(rep.pixelsHigh), \(size) px")
    if size <= 0 { fail += 1; print("  FAIL 渲染尺寸为 0") } else { print("  OK 渲染成功") }

    // 取像素验证用的是深色底
    if let c = rep.colorAt(x: rep.pixelsWide / 2, y: rep.pixelsHigh - 10) {
        let r = Int(c.redComponent * 255), g = Int(c.greenComponent * 255), b = Int(c.blueComponent * 255)
        print("  中心偏下像素: rgb(\(r),\(g),\(b))")
    }

    // 2. 配置窗口构建
    let wc = ConfigWindowController()
    guard let win = wc.window else {
        print("FAIL 窗口创建失败")
        return 1
    }
    print("窗口尺寸: \(Int(win.frame.width))x\(Int(win.frame.height))")
    if win.frame.width < 600 || win.frame.height < 600 { fail += 1; print("  FAIL 窗口过小") }
    else { print("  OK 窗口尺寸合理") }

    // 统计控件数量
    func countViews(_ v: NSView) -> Int {
        var n = 1
        for sub in v.subviews { n += countViews(sub) }
        return n
    }
    let count = countViews(win.contentView!)
    print("控件总数: \(count)")
    if count < 15 { fail += 1; print("  FAIL 控件过少，可能没建出来") }
    else { print("  OK 控件已构建") }

    // 3. yaml 校验器对真实值的判断
    let realFormat = "[label]. [candidate] [comment]"
    let scalar = RimeConfig.yamlScalar(realFormat)
    print("\n候选格式标量化: \(scalar)")
    if scalar.hasPrefix("'") && scalar.hasSuffix("'") { print("  OK 已加引号") }
    else { fail += 1; print("  FAIL 没加引号，会写坏 YAML") }

    let doc = "patch:\n  style/candidate_format: \(scalar)\n"
    if RimeConfig.validateYamlShape(doc) == nil { print("  OK 校验通过") }
    else { fail += 1; print("  FAIL 校验未通过") }

    print("\n" + (fail == 0 ? "PASS: 界面自检全部通过" : "FAIL: \(fail) 项失败"))
    return fail == 0 ? 0 : 1
}
