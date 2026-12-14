import AppKit
import Foundation

/// Rime 颜色解析。
///
/// 关键事实（两次独立验证得出的，不要再按 RGB 猜）：
///  1. squirrel.yaml 中 mojave_dark 的字段注释明确写着「BGR顺序」
///  2. 实测像素：hilited_candidate_back_color=0xcb5d00 时，
///     真实候选窗高亮块取样 rgb(38,92,196) 为蓝色；
///     按 BGR 解得 rgb(0,93,203)，按 RGB 解得橙色，与实测不符。
///
/// 24 位格式：0xBBGGRR
/// 32 位格式：0xAABBGGRR
enum RimeColor {

    /// 解析 Rime 颜色字符串，返回 NSColor。无法解析时返回 nil。
    static func parse(_ raw: String) -> NSColor? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }

        let hexPart: String
        if s.lowercased().hasPrefix("0x") {
            hexPart = String(s.dropFirst(2))
        } else {
            hexPart = s
        }
        guard !hexPart.isEmpty,
              hexPart.count <= 8,
              UInt32(hexPart, radix: 16) != nil else { return nil }

        // 位数判断必须看字符串长度，不能看数值大小：
        // 0x00000000（全透明）数值为 0，按数值判断会被误认为 6 位纯黑。
        let is32 = hexPart.count > 6

        let a: Double
        let r: Double
        let g: Double
        let b: Double

        if is32 {
            let v = UInt32(hexPart, radix: 16) ?? 0
            a = Double((v >> 24) & 0xFF) / 255.0
            b = Double((v >> 16) & 0xFF) / 255.0
            g = Double((v >> 8) & 0xFF) / 255.0
            r = Double(v & 0xFF) / 255.0
        } else {
            let v = UInt32(hexPart, radix: 16) ?? 0
            a = 1.0
            b = Double((v >> 16) & 0xFF) / 255.0
            g = Double((v >> 8) & 0xFF) / 255.0
            r = Double(v & 0xFF) / 255.0
        }
        return NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    /// 转成 CSS 风格的字符串，用于自检时和 Python 基准逐条比对
    static func canonical(_ raw: String) -> String? {
        guard let c = parse(raw) else { return nil }
        let r = Int((c.redComponent * 255).rounded())
        let g = Int((c.greenComponent * 255).rounded())
        let b = Int((c.blueComponent * 255).rounded())
        let a = c.alphaComponent
        if abs(a - 1.0) < 0.001 {
            return String(format: "#%02x%02x%02x", r, g, b)
        }
        return String(format: "rgba(%d,%d,%d,%.2f)", r, g, b, a)
    }
}
