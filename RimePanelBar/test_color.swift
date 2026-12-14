import Foundation

func runColorSelfTest() -> Int32 {
    let goldenPath = "/tmp/golden_colors.json"
    let squirrelPath = NSHomeDirectory() + "/Library/Rime/squirrel.yaml"

    guard let data = FileManager.default.contents(atPath: goldenPath),
          let golden = (try? JSONSerialization.jsonObject(with: data)) as? [String: [String: String]] else {
        print("FAIL: 读不到基准文件 \(goldenPath)")
        return 1
    }
    guard let text = try? String(contentsOfFile: squirrelPath, encoding: .utf8) else {
        print("FAIL: 读不到 squirrel.yaml")
        return 1
    }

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

    var total = 0, pass = 0
    var failures: [String] = []
    for (name, colors) in golden {
        guard let src = schemes[name] else {
            failures.append("\(name): 没解析到该皮肤")
            continue
        }
        for (key, expected) in colors {
            total += 1
            guard let raw = src[key], let got = RimeColor.canonical(raw) else {
                failures.append("\(name).\(key): 解析失败 raw=\(src[key] ?? "nil")")
                continue
            }
            if got == expected { pass += 1 }
            else { failures.append("\(name).\(key): 期望 \(expected) 实得 \(got) raw=\(raw)") }
        }
    }

    print("颜色自检: \(pass)/\(total) 通过")
    if !failures.isEmpty {
        print("失败项（前 15 条）:")
        for f in failures.prefix(15) { print("  " + f) }
        return 1
    }
    print("PASS: Swift 颜色解析与 Python 基准完全一致")
    return 0
}
