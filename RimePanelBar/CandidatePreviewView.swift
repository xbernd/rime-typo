import AppKit

/// 候选窗预览：按给定皮肤的配色与外观参数，画出与真实候选窗一致的样式。
///
/// 支持的参数会随左侧配置区实时变化：
///   配色（来自皮肤）、字号、圆角、行间距、阴影、候选格式、拼音显示位置、横竖排。
final class CandidatePreviewView: NSView {

    private var colors: [String: NSColor] = [:]

    var fontSize: CGFloat = 16 { didSet { needsDisplay = true } }
    var cornerRadius: CGFloat = 7 { didSet { needsDisplay = true } }
    var lineSpacing: CGFloat = 5 { didSet { needsDisplay = true } }
    var shadowSize: CGFloat = 0 { didSet { needsDisplay = true } }
    var layout: String = "linear" { didSet { needsDisplay = true } }
    var textOrientation: String = "horizontal" { didSet { needsDisplay = true } }
    var showPreedit: Bool = true { didSet { needsDisplay = true } }
    var candidateFormat: String = "[label]. [candidate] [comment]" { didSet { needsDisplay = true } }

    /// 示例候选：第一项带注释，模拟纠错提示
    private let samples: [(text: String, comment: String?)] = [
        ("我在", "纠错"), ("我子啊", nil), ("沃在", nil), ("我", nil)
    ]

    func apply(scheme: RimeConfig.Scheme) {
        var map: [String: NSColor] = [:]
        for (k, v) in scheme.colors {
            if let c = RimeColor.parse(v) { map[k] = c }
        }
        colors = map
        needsDisplay = true
    }

    private func color(_ key: String, _ fallback: NSColor) -> NSColor {
        colors[key] ?? fallback
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current else { return }
        ctx.saveGraphicsState()

        let back = color("back_color", NSColor(white: 0.18, alpha: 1))
        let hlBack = color("hilited_candidate_back_color", NSColor.clear)
        let textColor = color("candidate_text_color", .white)
        let hlTextColor = color("hilited_candidate_text_color", .white)
        let labelColor = color("label_color", textColor.withAlphaComponent(0.55))
        let hlLabelColor = color("hilited_candidate_label_color", hlTextColor)
        let commentColor = color("comment_text_color", textColor.withAlphaComponent(0.5))
        let preeditColor = color("text_color", textColor.withAlphaComponent(0.6))

        // 阴影
        if shadowSize > 0 {
            let s = NSShadow()
            s.shadowBlurRadius = shadowSize
            s.shadowOffset = NSSize(width: 0, height: -shadowSize / 2)
            s.shadowColor = NSColor.black.withAlphaComponent(0.35)
            s.set()
        }

        let tf = NSFont.systemFont(ofSize: fontSize)
        let lf = NSFont.systemFont(ofSize: max(9, fontSize - 3))
        let cf = NSFont.systemFont(ofSize: max(9, fontSize - 4))

        // 依据候选格式渲染单个候选项
        func attributed(_ idx: Int, _ text: String, _ comment: String?, highlighted: Bool) -> NSAttributedString {
            let lblColor = highlighted ? hlLabelColor : labelColor
            let txtColor = highlighted ? hlTextColor : textColor
            let cmtColor = highlighted ? hlTextColor.withAlphaComponent(0.8) : commentColor
            let out = NSMutableAttributedString()
            let fmt = candidateFormat
            // 简化处理：按 [label] [candidate] [comment] 顺序解析
            let parts = fmt.replacingOccurrences(of: "[", with: "\u{1}").replacingOccurrences(of: "]", with: "\u{2}")
            var i = parts.startIndex
            while i < parts.endIndex {
                let ch = parts[i]
                if ch == "\u{1}" {
                    guard let end = parts[i...].firstIndex(of: "\u{2}") else { break }
                    let token = String(parts[parts.index(after: i)..<end])
                    let val: String
                    switch token {
                    case "label": val = String(idx + 1)
                    case "candidate": val = text
                    case "comment": val = comment ?? ""
                    default: val = ""
                    }
                    let f: NSFont = (token == "comment") ? cf : (token == "label" ? lf : tf)
                    let c: NSColor = (token == "comment") ? cmtColor : (token == "label" ? lblColor : txtColor)
                    out.append(NSAttributedString(string: val, attributes: [.font: f, .foregroundColor: c]))
                    i = parts.index(after: end)
                } else {
                    out.append(NSAttributedString(string: String(ch), attributes: [.font: tf, .foregroundColor: txtColor]))
                    i = parts.index(after: i)
                }
            }
            return out
        }

        let isVertical = (layout == "stacked")

        // 计算候选窗区域
        let padX: CGFloat = 12
        let padY: CGFloat = 8
        var boxWidth: CGFloat
        var boxHeight: CGFloat

        let attrs = samples.enumerated().map { attributed($0.offset, $0.element.text, $0.element.comment, highlighted: $0.offset == 0) }
        let sizes = attrs.map { $0.size() }

        if isVertical {
            boxWidth = (sizes.map { $0.width }.max() ?? 0) + padX * 2 + 8
            let total = sizes.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(0, sizes.count - 1))
            boxHeight = total + padY * 2
        } else {
            let total = sizes.reduce(0) { $0 + $1.width } + CGFloat(max(0, sizes.count - 1)) * 22
            boxWidth = total + padX * 2
            boxHeight = (sizes.map { $0.height }.max() ?? 0) + padY * 2
        }

        // 水平居中，留出拼音行
        let preeditHeight: CGFloat = showPreedit ? (fontSize + 6) : 0
        let startY = preeditHeight + 4
        let boxRect = NSRect(x: max(0, (bounds.width - boxWidth) / 2),
                             y: startY,
                             width: min(boxWidth, bounds.width),
                             height: min(boxHeight, bounds.height - startY))

        let r = max(0, cornerRadius)
        back.setFill()
        NSBezierPath(roundedRect: boxRect, xRadius: r, yRadius: r).fill()

        // 拼音行
        if showPreedit {
            let pre = NSAttributedString(string: "wozia", attributes: [
                .font: NSFont.systemFont(ofSize: fontSize - 2),
                .foregroundColor: preeditColor
            ])
            let ps = pre.size()
            pre.draw(at: NSPoint(x: (bounds.width - ps.width) / 2, y: 0))
        }

        // 高亮项底色
        if hlBack.alphaComponent > 0.001 {
            let firstSize = sizes.first ?? .zero
            let hlRect: NSRect
            if isVertical {
                hlRect = NSRect(x: boxRect.minX + 4, y: boxRect.minY + padY,
                                width: boxRect.width - 8, height: firstSize.height)
            } else {
                hlRect = NSRect(x: boxRect.minX + padX - 4, y: boxRect.minY + padY - 2,
                                width: firstSize.width + 8, height: firstSize.height + 4)
            }
            hlBack.setFill()
            NSBezierPath(roundedRect: hlRect, xRadius: min(4, r), yRadius: min(4, r)).fill()
        }

        // 候选项
        if isVertical {
            var y = boxRect.minY + padY
            for (i, a) in attrs.enumerated() {
                a.draw(at: NSPoint(x: boxRect.minX + padX, y: y))
                y += sizes[i].height + lineSpacing
            }
        } else {
            var x = boxRect.minX + padX
            let midY = boxRect.midY
            for (i, a) in attrs.enumerated() {
                a.draw(at: NSPoint(x: x, y: midY - sizes[i].height / 2))
                x += sizes[i].width + 22
            }
        }

        ctx.restoreGraphicsState()
    }
}
