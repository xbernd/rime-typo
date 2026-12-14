import Foundation

/// 颜色解析自检。

/// 做法是**两套独立实现互相对照**，而不是自己跟自己对：
///   基准实现：本文件里的 referenceCanonical，按 BGR 手动拆字节，不复用 RimeColor
///   被测实现：RimeColor.canonical（App 实际用的那套）
///
/// 基准数据从 squirrel.yaml 现场读取并计算，不依赖任何外部文件。
/// 历史教训：早期版本把基准存在 /tmp/golden_colors.json，/tmp 一清就测试失效。

func runColorSelfTest() -> Int32 {
    let squirrelPath = NSHomeDirectory() + "/Library/Rime/squirrel.yaml"

    guard let text = try? String(contentsOfFile: squirrelPath, encoding: .utf8) else {
        print("SKIP: 读不到 squirrel.yaml（未安装鼠须管？）")
        print("      颜色自检需要 ~/Library/Rime/squirrel.yaml")
        return 0   // 未安装环境不算失败
    }

    // ── 解析 squirrel.yaml 中的 preset_color_schemes ──
    var schemes: [String: [String: String]] = [:]
    var current: String? = nil
    var inPresets = false
    for raw in text.components(separatedBy: "\n") {
        if raw.hasPrefix("preset_color_schemes:") { inPresets = true; continue }
        guard inPresets else { continue }
        if !raw.hasPrefix(" ") && !raw.isEmpty && !raw.hasPrefix("#") { break }
        if raw.hasPrefix("  ") && !raw.hasPrefix("    ") {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.hasSuffix(":") && !t.hasPrefix("#") {
                current = String(t.dropLast())
                schemes[current!] = [:]
            }
            continue
        }
        guard let cur = current, raw.hasPrefix("    ") else { continue }
        let t = raw.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("#") { continue }
        guard let colon = t.firstIndex(of: ":") else { continue }
        let key = String(t[..<colon])
        var val = String(t[t.index(after: colon)...])
        if let hash = val.firstIndex(of: "#") { val = String(val[..<hash]) }
        val = val.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\"", with: "")
        if val.lowercased().hasPrefix("0x") { schemes[cur]![key] = val }
    }

    guard !schemes.isEmpty else {
        print("FAIL: 没解析到任何配色方案")
        return 1
    }

    // ── 基准实现：独立按 BGR 拆字节，不调用 RimeColor ──
    // 24 位 0xBBGGRR；32 位 0xAABBGGRR
    func referenceCanonical(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespaces)
        if s.lowercased().hasPrefix("0x") { s = String(s.dropFirst(2)) }
        guard s.count >= 6, s.count <= 8, let v = UInt32(s, radix: 16) else { return nil }
        // 位数看字符串长度，不看数值（0x00000000 是透明，不是黑）
        let is32 = s.count > 6
        let rr: UInt32, gg: UInt32, bb: UInt32
        let aa: UInt32
        if is32 {
            aa = (v >> 24) & 0xFF
            bb = (v >> 16) & 0xFF
            gg = (v >> 8) & 0xFF
            rr = v & 0xFF
        } else {
            aa = 255
            bb = (v >> 16) & 0xFF
            gg = (v >> 8) & 0xFF
            rr = v & 0xFF
        }
        if aa == 255 {
            return String(format: "#%02x%02x%02x", rr, gg, bb)
        }
        return String(format: "rgba(%d,%d,%d,%.2f)", rr, gg, bb, Double(aa) / 255.0)
    }

    // ── 逐条比对 ──
    var total = 0, pass = 0
    var failures: [String] = []
    for (name, colors) in schemes.sorted(by: { $0.key < $1.key }) {
        for (key, raw) in colors.sorted(by: { $0.key < $1.key }) {
            total += 1
            guard let expected = referenceCanonical(raw) else {
                failures.append("\(name).\(key): 基准解析失败 raw=\(raw)")
                continue
            }
            guard let got = RimeColor.canonical(raw) else {
                failures.append("\(name).\(key): RimeColor 解析失败 raw=\(raw)")
                continue
            }
            if got == expected { pass += 1 }
            else { failures.append("\(name).\(key): 期望 \(expected) 实得 \(got) raw=\(raw)") }
        }
    }

    print("颜色自检: \(pass)/\(total) 通过（\(schemes.count) 个皮肤）")
    if !failures.isEmpty {
        print("失败项（前 15 条）:")
        for f in failures.prefix(15) { print("  " + f) }
        return 1
    }
    print("PASS: 两套独立实现的颜色解析完全一致")

    // ── BGR 顺序的定点校验（防止有人「修正」成 RGB）──
    // mojave_dark 的 hilited_candidate_back_color = 0xcb5d00
    // 实测候选窗高亮块像素为 rgb(38,92,196) 蓝色；按 BGR 解得 #005dcb
    if let c = RimeColor.canonical("0xcb5d00") {
        if c == "#005dcb" {
            print("PASS: BGR 顺序定点校验（0xcb5d00 -> #005dcb 蓝）")
        } else {
            print("FAIL: BGR 顺序被破坏，0xcb5d00 得到 \(c)，应为 #005dcb")
            return 1
        }
    }

    // ── 透明色的定点校验（0x00000000 不能当成纯黑）──
    if let c = RimeColor.canonical("0x00000000") {
        if c.hasPrefix("rgba") {
            print("PASS: 32 位透明识别（0x00000000 -> \(c)）")
        } else {
            print("FAIL: 0x00000000 被当成不透明色，得到 \(c)")
            return 1
        }
    }

    return 0
}