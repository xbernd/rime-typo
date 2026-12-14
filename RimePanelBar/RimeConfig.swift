import Foundation

/// Rime 配置文件的读写。
///
/// 设计约束（都是踩过坑总结的）：
///  1. 只写 *.custom.yaml，绝不改原文件——原文件更新时会被覆盖
///  2. 每次写入前备份
///  3. 写入前做 YAML 合法性自检。之前因为 candidate_format 里的 [ 没加引号，
///     整份 patch 被 Rime 静默丢弃，表现为「改了配置但完全没生效」。
enum RimeConfig {

    static let rimeDir = NSHomeDirectory() + "/Library/Rime"
    static let squirrelYaml = rimeDir + "/squirrel.yaml"
    static let squirrelCustom = rimeDir + "/squirrel.custom.yaml"
    static let defaultCustom = rimeDir + "/default.custom.yaml"
    static let rimeIceCustom = rimeDir + "/rime_ice.custom.yaml"

    // MARK: - 读取

    /// 读 *.custom.yaml 里 patch 下的单层键值
    static func readCustom(_ path: String) -> [String: String] {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return [:] }
        var result: [String: String] = [:]
        var inPatch = false
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line == "patch:" { inPatch = true; continue }
            guard inPatch, !line.isEmpty, !line.hasPrefix("#") else { continue }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            var val = String(line[line.index(after: colon)...])
            if let hash = val.firstIndex(of: "#") { val = String(val[..<hash]) }
            val = unquote(val.trimmingCharacters(in: .whitespaces))
            if !key.isEmpty { result[key] = val }
        }
        return result
    }

    /// 读 squirrel.yaml 的 style 段
    static func readStyle() -> [String: String] {
        guard let text = try? String(contentsOfFile: squirrelYaml, encoding: .utf8) else { return [:] }
        var result: [String: String] = [:]
        var inStyle = false
        for raw in text.components(separatedBy: "\n") {
            if raw.hasPrefix("style:") { inStyle = true; continue }
            guard inStyle else { continue }
            if !raw.hasPrefix(" ") && !raw.isEmpty && !raw.hasPrefix("#") { break }
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#"), let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon])
            var val = String(line[line.index(after: colon)...])
            if let hash = val.firstIndex(of: "#") { val = String(val[..<hash]) }
            val = unquote(val.trimmingCharacters(in: .whitespaces))
            if !val.isEmpty { result[key] = val }
        }
        return result
    }

    private static func unquote(_ s: String) -> String {
        var t = s
        if t.count >= 2, (t.hasPrefix("'") && t.hasSuffix("'")) || (t.hasPrefix("\"") && t.hasSuffix("\"")) {
            t = String(t.dropFirst().dropLast())
        }
        return t
    }

    // MARK: - 皮肤数据

    struct Scheme {
        let name: String
        var displayName: String
        var colors: [String: String] = [:]
    }

    /// 读全部皮肤及其配色，供预览使用
    static func readSchemes() -> [Scheme] {
        guard let text = try? String(contentsOfFile: squirrelYaml, encoding: .utf8) else { return [] }
        var list: [Scheme] = []
        var current: Scheme? = nil
        var inPresets = false
        for raw in text.components(separatedBy: "\n") {
            if raw.hasPrefix("preset_color_schemes:") { inPresets = true; continue }
            guard inPresets else { continue }
            if !raw.hasPrefix(" ") && !raw.isEmpty && !raw.hasPrefix("#") { break }
            if raw.hasPrefix("  ") && !raw.hasPrefix("    ") {
                let t = raw.trimmingCharacters(in: .whitespaces)
                if t.hasSuffix(":") && !t.hasPrefix("#") {
                    if let c = current { list.append(c) }
                    current = Scheme(name: String(t.dropLast()), displayName: String(t.dropLast()))
                }
                continue
            }
            guard var cur = current, raw.hasPrefix("    ") else { continue }
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.hasPrefix("#"), let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon])
            var val = String(line[line.index(after: colon)...])
            if let hash = val.firstIndex(of: "#") { val = String(val[..<hash]) }
            val = unquote(val.trimmingCharacters(in: .whitespaces))
            if key == "name" { current?.displayName = val.isEmpty ? cur.name : val }
            else if val.lowercased().hasPrefix("0x") { cur.colors[key] = val }
            current = cur
        }
        if let c = current { list.append(c) }
        return list
    }

    // MARK: - 写入

    /// 把值转成 YAML 标量。含特殊字符必须加引号，
    /// 否则 [ 会被当数组、# 会被当注释——都能让整份 patch 失效。
    static func yamlScalar(_ v: String) -> String {
        if v.isEmpty { return "''" }
        if v == "true" || v == "false" { return v }
        if Int(v) != nil || Double(v) != nil { return v }
        let specials: Set<Character> = ["[", "]", "{", "}", "*", "&", "!", "|", ">", "%", "@", "`", ":", "#", ",", "\"", "'"]
        let needQuote = v.first.map { specials.contains($0) } ?? false
            || v.contains(where: { specials.contains($0) })
            || v != v.trimmingCharacters(in: .whitespaces)
        if needQuote {
            return "'" + v.replacingOccurrences(of: "'", with: "''") + "'"
        }
        return v
    }

    /// 合并写入 custom 文件，保留其它键。返回是否成功。
    @discardableResult
    static func mergeWrite(_ path: String, patch: [String: String]) -> Result<Void, ConfigError> {
        var existing = readCustom(path)
        for (k, v) in patch { existing[k] = v }

        var lines = ["patch:"]
        for key in existing.keys.sorted() {
            lines.append("  \(key): \(yamlScalar(existing[key]!))")
        }
        let text = lines.joined(separator: "\n") + "\n"

        // 写盘前自检：结构必须合法
        if let err = validateYamlShape(text) {
            return .failure(.invalidYaml(err))
        }

        if FileManager.default.fileExists(atPath: path) {
            let stamp = ISO8601DateFormatter().string(from: Date())
                .replacingOccurrences(of: ":", with: "")
            try? FileManager.default.copyItem(atPath: path, toPath: path + ".bak." + stamp)
        }

        do {
            try text.write(toFile: path, atomically: true, encoding: .utf8)
            return .success(())
        } catch {
            return .failure(.writeFailed(error.localizedDescription))
        }
    }

    enum ConfigError: Error, LocalizedError {
        case invalidYaml(String)
        case writeFailed(String)
        var errorDescription: String? {
            switch self {
            case .invalidYaml(let m): return "生成的 YAML 不合法: \(m)"
            case .writeFailed(let m): return "写入失败: \(m)"
            }
        }
    }

    /// 轻量 YAML 结构校验：
    ///  - 首行必须是 patch:
    ///  - 每个键值行必须是两个空格缩进
    ///  - 值部分若是裸的 [ 或 { 开头且未加引号，判为非法
    static func validateYamlShape(_ text: String) -> String? {
        let lines = text.components(separatedBy: "\n").filter { !$0.isEmpty }
        guard lines.first == "patch:" else { return "首行不是 patch:" }
        for line in lines.dropFirst() {
            guard line.hasPrefix("  "), !line.hasPrefix("   ") else {
                return "缩进异常: \(line)"
            }
            let body = String(line.dropFirst(2))
            guard let colon = body.firstIndex(of: ":") else { return "缺冒号: \(line)" }
            let val = String(body[body.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if val.isEmpty { return "值为空: \(line)" }
            // 未加引号却以流式集合符号开头 = 会被 YAML 当数组/映射
            if let f = val.first, "[{".contains(f) {
                return "值以 \(f) 开头但没加引号，YAML 会误判为集合: \(line)"
            }
            if val.contains(": ") && !val.hasPrefix("'") && !val.hasPrefix("\"") {
                return "值里含 ': ' 但没加引号: \(line)"
            }
        }
        return nil
    }

    // MARK: - 部署

    /// 重新部署：先杀进程再拉起。
    /// squirrel.yaml 的 style 改动需要进程重启才重绘；
    /// 只改词库配置的话，重启也会顺带触发 build 刷新。
    static func redeploy(completion: (() -> Void)? = nil) {
        DispatchQueue.global().async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
            p.arguments = ["-f", "Squirrel.app/Contents/MacOS/Squirrel"]
            try? p.run()
            p.waitUntilExit()
            Thread.sleep(forTimeInterval: 0.8)

            let o = Process()
            o.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            o.arguments = ["-a", NSHomeDirectory() + "/Library/Input Methods/Squirrel.app"]
            try? o.run()
            Thread.sleep(forTimeInterval: 1.2)
            DispatchQueue.main.async { completion?() }
        }
    }
}
