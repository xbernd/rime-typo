import Foundation

/// 更新器的离线自检：不联网、不动真实目录。
func runUpdateSelfTest() -> Int32 {
    var fail = 0
    let fm = FileManager.default

    // 1. 索引重建：并列权重必须选「词库里先出现」的那个词（与 gen_index.py 的稳定排序一致）
    let tmp = NSTemporaryDirectory() + "rime-typo-selftest-\(ProcessInfo.processInfo.processIdentifier)"
    try? fm.removeItem(atPath: tmp)
    try? fm.createDirectory(atPath: tmp, withIntermediateDirectories: true)

    // 注意：词库格式是 词\t拼音\t权重；同一拼音两种写法（带空格/不带空格）
    let dict = [
        "# comment",
        "甲词\tma ci\t30000",
        "乙词\tma ci\t30000",
        "丙词\tbing ci\t50000",
        "丁词\tbing ci\t10000",
        "戊词\twa ci\t19999"
    ].joined(separator: "\n") + "\n"
    let dictPath = tmp + "/base.dict.yaml"
    let outPath = tmp + "/imex_data.txt"
    try? dict.write(toFile: dictPath, atomically: true, encoding: .utf8)

    switch UpdateInstaller.rebuildIndex(dictPath: dictPath, outPath: outPath) {
    case .success(let n):
        let got = (try? String(contentsOfFile: outPath, encoding: .utf8)) ?? ""
        let expected = "bing ci\t丙词\t50000\nma ci\t甲词\t30000\n"
        // 拼音里的空格会被去掉，索引里 code 无空格
        let expected2 = "bingci\t丙词\t50000\nmaci\t甲词\t30000\n"
        if got == expected2 {
            print("  OK 索引重建: \(n) 条，并列取先出现、低权重过滤正确")
        } else {
            fail += 1
            print("  FAIL 索引重建输出不符，实得:\n\(got.debugDescription)")
            print("  期望:\n\(expected2.debugDescription)")
        }
        _ = expected
    case .failure(let e):
        fail += 1
        print("  FAIL 索引重建: \(e.localizedDescription)")
    }

    // 2. 阈值边界：权重 == 阈值要保留，< 阈值丢弃
    let dict2 = ["上界\tshang jie\t20000", "下界\txia jie\t19999"].joined(separator: "\n") + "\n"
    try? dict2.write(toFile: dictPath, atomically: true, encoding: .utf8)
    switch UpdateInstaller.rebuildIndex(dictPath: dictPath, outPath: outPath) {
    case .success(let n):
        if n == 1 { print("  OK 阈值边界: ==20000 保留，19999 丢弃") }
        else { fail += 1; print("  FAIL 阈值边界: 期望 1 条，实得 \(n)") }
    case .failure(let e):
        fail += 1; print("  FAIL 阈值边界: \(e.localizedDescription)")
    }

    // 3. 引擎下载 URL
    let url = UpdateInstaller.engineDownloadURL("1.2.3")
    if url == "https://github.com/rime/squirrel/releases/download/1.2.3/Squirrel-1.2.3.pkg" {
        print("  OK 引擎下载 URL 模板")
    } else {
        fail += 1; print("  FAIL 引擎 URL: \(url)")
    }

    // 4. 拷贝词库时保护 custom_phrase.txt（用户手改的文件）
    let rime = tmp + "/Rime", extracted = tmp + "/extracted"
    try? fm.createDirectory(atPath: rime, withIntermediateDirectories: true)
    try? fm.createDirectory(atPath: extracted, withIntermediateDirectories: true)
    try? "我的自定义短语\n".write(toFile: rime + "/custom_phrase.txt", atomically: true, encoding: .utf8)
    try? "官方短语\n".write(toFile: extracted + "/custom_phrase.txt", atomically: true, encoding: .utf8)
    try? "x\n".write(toFile: extracted + "/newfile.txt", atomically: true, encoding: .utf8)
    switch UpdateInstaller.copyLexicon(extracted: extracted, into: rime) {
    case .success:
        let kept = (try? String(contentsOfFile: rime + "/custom_phrase.txt", encoding: .utf8)) ?? ""
        let added = fm.fileExists(atPath: rime + "/newfile.txt")
        if kept == "我的自定义短语\n" && added { print("  OK 拷贝词库: custom_phrase 被保留，新文件已写入") }
        else { fail += 1; print("  FAIL 拷贝词库保护: kept=\(kept.debugDescription) added=\(added)") }
    case .failure(let e):
        fail += 1; print("  FAIL copyLexicon: \(e.localizedDescription)")
    }

    try? fm.removeItem(atPath: tmp)
    print("\n" + (fail == 0 ? "PASS: 更新器自检全部通过" : "FAIL: \(fail) 项失败"))
    return fail == 0 ? 0 : 1
}
