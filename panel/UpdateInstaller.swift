import Foundation

/// 真正执行更新：下载 → 校验 → 备份 → 替换 → 重建索引 → 重新部署。
///
/// 设计原则：
///  - 所有步骤同步执行，调用方负责放到后台队列
///  - 每个不可逆步骤之前都先备份；失败时回滚
///  - 下载走 curl（URLSession 在本项目环境里不回调）
enum UpdateInstaller {

    enum InstallError: LocalizedError {
        case message(String)

        var errorDescription: String? {
            switch self {
            case .message(let m): return m
            }
        }
    }

    // MARK: - 通用

    private static func timestamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMddHHmmss"
        return f.string(from: Date())
    }

    /// 生成一个当前不存在的备份路径。时间戳到秒，同一秒内重复调用会撞名，
    /// 撞上就加后缀（沙盒测试里暴露过这个问题）。
    private static func uniqueBackupPath(base: String, ext: String = "") -> String {
        let fm = FileManager.default
        var candidate = base
        var n = 1
        while fm.fileExists(atPath: candidate + ext) {
            candidate = base + "-\(n)"
            n += 1
        }
        return candidate + ext
    }

    @discardableResult
    private static func run(_ exe: String, _ args: [String]) -> (code: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, error.localizedDescription) }

        // 先读到 EOF 再等退出：进程退出后管道会关闭，不会卡住
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    private static func trim(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 引擎（Squirrel）

    static func engineDownloadURL(_ version: String) -> String {
        "https://github.com/rime/squirrel/releases/download/\(version)/Squirrel-\(version).pkg"
    }

    /// 下载 + 解包 + 验签，返回展开后的 Squirrel.app 路径。
    static func prepareEngine(version: String, workDir: String, log: (String) -> Void) -> Result<String, Error> {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: workDir, withIntermediateDirectories: true)

        let pkg = workDir + "/Squirrel-\(version).pkg"
        log("正在下载引擎 \(version)（约 25MB）…")
        let dl = run("/usr/bin/curl", ["-fsSL", "--max-time", "600", "-o", pkg, engineDownloadURL(version)])
        guard dl.code == 0, fm.fileExists(atPath: pkg) else {
            return .failure(InstallError.message("下载引擎失败：\(trim(dl.output))"))
        }

        log("正在解包…")
        let out = workDir + "/out"
        let ex = run("/usr/sbin/pkgutil", ["--expand-full", pkg, out])
        guard ex.code == 0 else {
            return .failure(InstallError.message("解包引擎失败"))
        }

        let app = out + "/Payload/Squirrel.app"
        guard fm.fileExists(atPath: app) else {
            return .failure(InstallError.message("解包后找不到 Squirrel.app"))
        }

        log("正在校验签名…")
        let cs = run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app])
        guard cs.code == 0 else {
            return .failure(InstallError.message("引擎签名校验失败，已中止"))
        }
        return .success(app)
    }

    /// 把已校验的 .app 换进 Input Methods 目录并重启。失败回滚。
    /// restart=false 用于沙盒测试，不触碰真实进程。
    static func installEngineApp(newApp: String, inputMethodsDir: String, log: (String) -> Void,
                                 restart: Bool = true) -> Result<String, Error> {
        let fm = FileManager.default
        let current = inputMethodsDir + "/Squirrel.app"
        let backup = uniqueBackupPath(base: inputMethodsDir + "/Squirrel.app.bak-\(timestamp())")

        // 停掉旧进程
        if restart {
            run("/usr/bin/pkill", ["-f", "Squirrel.app/Contents/MacOS/Squirrel"])
            Thread.sleep(forTimeInterval: 1.0)
        }

        // 备份旧 app（同卷 rename，瞬间完成）
        var hadOld = false
        if fm.fileExists(atPath: current) {
            do { try fm.moveItem(atPath: current, toPath: backup); hadOld = true }
            catch { return .failure(InstallError.message("备份旧引擎失败：\(error.localizedDescription)")) }
        }

        func restore() {
            try? fm.removeItem(atPath: current)
            if hadOld { try? fm.moveItem(atPath: backup, toPath: current) }
            if restart { run("/usr/bin/open", ["-a", current]) }
        }

        log("正在安装新引擎…")
        let cp = run("/usr/bin/ditto", [newApp, current])
        guard cp.code == 0, fm.fileExists(atPath: current) else {
            restore()
            return .failure(InstallError.message("替换引擎失败，已恢复旧版本"))
        }

        let cs = run("/usr/bin/codesign", ["--verify", "--deep", "--strict", current])
        guard cs.code == 0 else {
            restore()
            return .failure(InstallError.message("新引擎签名校验失败，已恢复旧版本"))
        }

        if restart {
            run("/usr/bin/open", ["-a", current])
            Thread.sleep(forTimeInterval: 1.0)
        }

        return .success("引擎已更新至 \(engineVersionAt(current) ?? "?")（旧版备份：\(backup)）")
    }

    static func engineVersionAt(_ appPath: String) -> String? {
        let plist = appPath + "/Contents/Info.plist"
        guard let d = NSDictionary(contentsOfFile: plist) as? [String: Any] else { return nil }
        return (d["CFBundleShortVersionString"] as? String) ?? (d["CFBundleVersion"] as? String)
    }

    // MARK: - 词库（rime-ice）

    static let lexiconMirrorURL = "https://mirror.nju.edu.cn/github-release/iDvel/rime-ice/LatestRelease/full.zip"
    static let lexiconGitHubURL = "https://github.com/iDvel/rime-ice/releases/latest/download/full.zip"

    /// 下载 + 解压 full.zip，返回解压目录。
    static func prepareLexicon(workDir: String, log: (String) -> Void) -> Result<String, Error> {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: workDir, withIntermediateDirectories: true)
        let zip = workDir + "/full.zip"

        // 顺序很重要：**先 GitHub 后镜像**。
        // 实测镜像（南大）有滞后：2026-12-17 时它还是 6 月的包，而 GitHub 已经是 12 月的。
        // 如果先取镜像，就会把旧词库当成「更新」写进去，还顺手把 mark 更新了。
        log("正在下载词库（约 16MB）…")
        var dl = run("/usr/bin/curl", ["-fsSL", "--max-time", "600", "-o", zip, lexiconGitHubURL])
        if dl.code != 0 {
            log("GitHub 失败，改用国内镜像（可能稍旧）…")
            dl = run("/usr/bin/curl", ["-fsSL", "--max-time", "600", "-o", zip, lexiconMirrorURL])
        }
        guard dl.code == 0, fm.fileExists(atPath: zip) else {
            return .failure(InstallError.message("下载词库失败：\(trim(dl.output))"))
        }

        log("正在解压…")
        let out = workDir + "/out"
        let un = run("/usr/bin/unzip", ["-q", "-o", zip, "-d", out])
        guard un.code == 0, fm.fileExists(atPath: out + "/rime_ice.schema.yaml") else {
            return .failure(InstallError.message("词库压缩包内容异常"))
        }
        return .success(out)
    }

    /// 备份现有 Rime 目录（APFS clone，几乎不占空间）。
    static func backupRimeDir(_ rimeDir: String,
                              libraryDir: String = NSHomeDirectory() + "/Library") -> String? {
        let bak = uniqueBackupPath(base: libraryDir + "/Rime.bak." + timestamp())
        if run("/bin/cp", ["-cR", rimeDir, bak]).code != 0 {
            if run("/bin/cp", ["-R", rimeDir, bak]).code != 0 { return nil }
        }
        return bak
    }

    /// 把解压出来的词库文件覆盖进 Rime 目录。
    /// 特殊保护：custom_phrase.txt 是用户可能手改过的，覆盖后要还原。
    static func copyLexicon(extracted: String, into rimeDir: String) -> Result<Int, Error> {
        let fm = FileManager.default
        let customPhrase = rimeDir + "/custom_phrase.txt"
        let saved = try? Data(contentsOf: URL(fileURLWithPath: customPhrase))

        let dit = run("/usr/bin/ditto", [extracted, rimeDir])
        guard dit.code == 0 else {
            return .failure(InstallError.message("覆盖词库文件失败"))
        }
        if let d = saved { try? d.write(to: URL(fileURLWithPath: customPhrase)) }

        let n = (try? fm.contentsOfDirectory(atPath: extracted))?.count ?? 0
        return .success(n)
    }

    // MARK: - 纠错索引重建（与 correction/gen_index.py 等价）

    struct IndexRow: Equatable {
        let code: String
        let word: String
        let weight: Int
    }

    /// 从 base.dict.yaml 重新生成 imex_data.txt。
    /// 逻辑必须与 gen_index.py 一致：按「词」去重（后者覆盖）、每个编码取权重最高的词、
    /// 阈值过滤、按 (code, word, weight) 排序。
    static func rebuildIndex(dictPath: String, outPath: String, threshold: Int = 20000) -> Result<Int, Error> {
        guard let text = try? String(contentsOfFile: dictPath, encoding: .utf8) else {
            return .failure(InstallError.message("读不到词库：\(dictPath)"))
        }

        // 1. 按词去重（同词后者覆盖前者）并记录首次出现的顺序。
        //    Python 的 dict 保持插入顺序、list.sort 是稳定的，所以权重并列时会
        //    选「词库里先出现的那个词」。Swift 字典无序，必须用行号显式复刻这个规则。
        var words: [String: (code: String, weight: Int)] = [:]
        var firstSeen: [String: Int] = [:]
        words.reserveCapacity(600000)
        firstSeen.reserveCapacity(600000)
        var lineNo = 0
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            lineNo += 1
            if line.hasPrefix("#") { continue }
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard parts.count >= 3, let w = Int(parts[2]) else { continue }
            let word = String(parts[0])
            let code = parts[1].replacingOccurrences(of: " ", with: "")
            if words[word] == nil { firstSeen[word] = lineNo }
            words[word] = (code, w)
        }

        // 2. 每个编码取权重最高的词；权重并列时取词库中先出现的
        var best: [String: (word: String, weight: Int, order: Int)] = [:]
        for (word, info) in words {
            let order = firstSeen[word] ?? Int.max
            if let cur = best[info.code] {
                if info.weight > cur.weight || (info.weight == cur.weight && order < cur.order) {
                    best[info.code] = (word, info.weight, order)
                }
            } else {
                best[info.code] = (word, info.weight, order)
            }
        }

        // 3. 阈值过滤 + 排序
        var rows: [IndexRow] = []
        rows.reserveCapacity(best.count)
        for (code, v) in best where v.weight >= threshold {
            rows.append(IndexRow(code: code, word: v.word, weight: v.weight))
        }
        rows.sort { a, b in
            if a.code != b.code { return a.code < b.code }
            if a.word != b.word { return a.word < b.word }
            return a.weight < b.weight
        }

        // 4. 写出
        var out = ""
        out.reserveCapacity(rows.count * 24)
        for r in rows {
            out += "\(r.code)\t\(r.word)\t\(r.weight)\n"
        }
        do { try out.write(toFile: outPath, atomically: true, encoding: .utf8) }
        catch { return .failure(InstallError.message("写入索引失败：\(error.localizedDescription)")) }

        return .success(rows.count)
    }

    /// 重新部署输入法：杀进程 → 拉起。
    static func restartSquirrel(inputMethodsDir: String) {
        run("/usr/bin/pkill", ["-f", "Squirrel.app/Contents/MacOS/Squirrel"])
        Thread.sleep(forTimeInterval: 0.8)
        let app = inputMethodsDir + "/Squirrel.app"
        run("/usr/bin/open", ["-a", app])
        Thread.sleep(forTimeInterval: 1.2)
    }
}
