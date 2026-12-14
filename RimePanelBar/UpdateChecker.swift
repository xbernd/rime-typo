import Foundation

/// 检查输入法引擎（Squirrel）与词库（rime-ice）是否有更新。
///
/// 实现说明：不用 URLSession 也不用 GitHub API。
///   - GitHub API 有速率限制，这台机器上直接 403
///   - URLSession 的 dataTask 在这个环境里不回调
/// 统一走 curl 子进程，最稳。
enum UpdateChecker {

    struct Version {
        let current: String?
        let latest: String?
        var hasUpdate: Bool {
            guard let c = current, let l = latest else { return false }
            return c != l
        }
    }

    struct Result {
        var engine: Version
        var lexicon: Version
    }

    // MARK: - 本地

    static func localEngineVersion() -> String? {
        let plist = NSHomeDirectory() + "/Library/Input Methods/Squirrel.app/Contents/Info.plist"
        guard let dict = NSDictionary(contentsOfFile: plist) as? [String: Any] else { return nil }
        // 官方 Squirrel 只填 CFBundleVersion，没有 ShortVersionString
        return (dict["CFBundleShortVersionString"] as? String)
            ?? (dict["CFBundleVersion"] as? String)
    }

    static func localLexiconVersion() -> String? {
        let path = NSHomeDirectory() + "/Library/Rime/rime_ice.schema.yaml"
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        for line in text.components(separatedBy: "\n") {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("version:") {
                return t.replacingOccurrences(of: "version:", with: "")
                    .trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            }
        }
        return nil
    }

    private static var lexiconMarkPath: String {
        NSHomeDirectory() + "/Library/Rime/.rime_ice_remote_mark"
    }

    static func localLexiconMark() -> String? {
        guard let raw = try? String(contentsOfFile: lexiconMarkPath, encoding: .utf8) else { return nil }
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    static func saveLexiconMark(_ m: String) {
        try? m.write(toFile: lexiconMarkPath, atomically: true, encoding: .utf8)
    }

    // MARK: - curl

    private static func runCurl(_ args: [String], timeout: TimeInterval = 15) -> String? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }

        // 必须等进程真正退出再读管道，否则读到空数据（之前就栽在这）
        p.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let str = String(data: data, encoding: .utf8), !str.isEmpty else { return nil }
        return str
    }

    // MARK: - 远程

    /// 最新 Squirrel 版本：releases/latest 的 302 Location 里带 tag
    static func remoteEngineVersion(completion: @escaping (String?) -> Void) {
        DispatchQueue.global().async {
            guard let text = runCurl(["-sI", "--max-time", "10",
                                      "https://github.com/rime/squirrel/releases/latest"]) else {
                completion(nil); return
            }
            for line in text.components(separatedBy: "\n") {
                let low = line.lowercased()
                if low.hasPrefix("location:") && line.contains("/tag/") {
                    let tag = line.components(separatedBy: "/tag/").last?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    completion(tag.isEmpty ? nil : tag)
                    return
                }
            }
            completion(nil)
        }
    }

    /// 词库构建指纹：rime-ice 的 release 固定叫 nightly，没有语义版本号，
    /// 取 full.zip 的 ETag 或文件大小作为可比较的标记。
    static func remoteLexiconMark(completion: @escaping (String?) -> Void) {
        DispatchQueue.global().async {
            guard let text = runCurl(["-sIL", "--max-time", "18",
                                      "https://github.com/iDvel/rime-ice/releases/download/nightly/full.zip"]) else {
                completion(nil); return
            }
            var etag: String? = nil
            var size: String? = nil
            for line in text.components(separatedBy: "\n") {
                let parts = line.split(separator: ":", maxSplits: 1)
                guard parts.count == 2 else { continue }
                let k = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
                let v = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if k == "etag" && !v.isEmpty {
                    etag = v.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                }
                if k == "content-length" && v != "0" {
                    size = v
                }
            }
            completion(etag ?? size.map { "size-" + $0 })
        }
    }

    // MARK: - 综合检查

    static func check(completion: @escaping (Result) -> Void) {
        let group = DispatchGroup()
        var engineLatest: String?
        var lexiconLatest: String?

        group.enter()
        remoteEngineVersion { v in engineLatest = v; group.leave() }

        group.enter()
        remoteLexiconMark { v in lexiconLatest = v; group.leave() }

        // 总超时兜底：网络卡住也要给出结果
        var finished = false
        let lock = NSLock()
        func finishOnce(_ block: @escaping () -> Void) {
            lock.lock()
            let first = !finished
            finished = true
            lock.unlock()
            if first { DispatchQueue.main.async(execute: block) }
        }

        DispatchQueue.global().asyncAfter(deadline: .now() + 22) {
            finishOnce {
                completion(Result(
                    engine: Version(current: localEngineVersion(), latest: nil),
                    lexicon: Version(current: localLexiconMark(), latest: nil)))
            }
        }

        group.notify(queue: .main) {
            let engine = Version(current: localEngineVersion(), latest: engineLatest)

            let localMark = localLexiconMark()
            let lexVersion: Version
            if let lm = localMark, let rl = lexiconLatest {
                lexVersion = Version(current: lm, latest: rl)
            } else if let rl = lexiconLatest {
                saveLexiconMark(rl)
                lexVersion = Version(current: rl, latest: rl)
            } else {
                lexVersion = Version(current: localMark, latest: nil)
            }

            finishOnce { completion(Result(engine: engine, lexicon: lexVersion)) }
        }
    }
}
