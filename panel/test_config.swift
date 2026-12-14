import Foundation

func runConfigSelfTest() -> Int32 {
    var fail = 0

    // 1. 皮肤读取
    let schemes = RimeConfig.readSchemes()
    print("皮肤数: \(schemes.count)（预期 22）")
    if schemes.count != 22 { fail += 1; print("  FAIL 数量不符") }
    if let mj = schemes.first(where: { $0.name == "mojave_dark" }) {
        let c = mj.colors["hilited_candidate_back_color"] ?? "nil"
        print("mojave_dark 高亮底: \(c)")
        if let col = RimeColor.canonical(c), col == "#005dcb" { print("  OK 蓝色正确") }
        else { fail += 1; print("  FAIL 颜色不对") }
    } else { fail += 1; print("  FAIL 找不到 mojave_dark") }

    // 2. YAML 引号处理
    print("\n引号处理:")
    let cases: [(String, String)] = [
        ("[label]. [candidate]", "'[label]. [candidate]'"),
        ("linear", "linear"),
        ("true", "true"),
        ("16", "16"),
        ("a:b", "'a:b'"),
        ("", "''"),
    ]
    for (input, expect) in cases {
        let got = RimeConfig.yamlScalar(input)
        let ok = got == expect
        if !ok { fail += 1 }
        print("  \(ok ? "OK " : "FAIL") \(input.debugDescription) -> \(got.debugDescription) 期望 \(expect.debugDescription)")
    }

    // 3. 结构校验：故意造一份坏 YAML，必须被拦下
    print("\n结构校验:")
    let bad = "patch:\n  style/candidate_format: [label]\n"
    if let err = RimeConfig.validateYamlShape(bad) {
        print("  OK 拦下坏配置: \(err)")
    } else { fail += 1; print("  FAIL 没拦下未加引号的 [") }

    let good = "patch:\n  style/candidate_format: '[label]. [candidate]'\n  menu/page_size: 9\n"
    if RimeConfig.validateYamlShape(good) == nil { print("  OK 正确配置通过") }
    else { fail += 1; print("  FAIL 正确配置被误拦") }

    // 4. 读现有 custom 文件
    print("\n读取现有配置:")
    let sq = RimeConfig.readCustom(RimeConfig.squirrelCustom)
    print("  squirrel.custom 键数: \(sq.count)")
    print("  color_scheme = \(sq["style/color_scheme"] ?? "nil")")
    let df = RimeConfig.readCustom(RimeConfig.defaultCustom)
    print("  page_size = \(df["menu/page_size"] ?? "nil")")

    print("\n" + (fail == 0 ? "PASS: 配置模块全部自检通过" : "FAIL: \(fail) 项失败"))
    return fail == 0 ? 0 : 1
}
