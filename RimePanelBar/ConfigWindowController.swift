import AppKit

/// 配置窗口。
///
/// 布局：上半部分是「候选词 / 功能开关」这类简单项，
/// 「外观」区改成左右分栏 —— 左侧是全部外观控件，右侧是实时预览。
/// 左侧任何改动都会立刻反映到右侧。
final class ConfigWindowController: NSWindowController {
    private var schemes: [RimeConfig.Scheme] = []
    private var currentSchemeName = ""
    private var preview: CandidatePreviewView!

    private var schemePopup: NSPopUpButton!
    private var pageSizePopup: NSPopUpButton!
    private var layoutPopup: NSPopUpButton!
    private var orientPopup: NSPopUpButton!
    private var fontStepper: NumberStepper!
    private var cornerStepper: NumberStepper!
    private var spacingStepper: NumberStepper!
    private var shadowStepper: NumberStepper!
    private var formatField: NSTextField!
    private var inlinePreeditCheck: NSButton!
    private var imexCheck: NSButton!
    private var statusLabel: NSTextField!

    private let labelWidth: CGFloat = 84

    convenience init() {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
                           styleMask: [.titled, .closable, .miniaturizable],
                           backing: .buffered, defer: false)
        win.title = "鼠须管配置"
        win.isReleasedWhenClosed = false
        self.init(window: win)
        build()
        reload()
        win.center()
    }

    private func build() {
        guard let win = window, let content = win.contentView else { return }

        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 14
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            root.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22)
        ])

        // ── 顶部：候选词 ──
        root.addArrangedSubview(hdr("候选词"))
        pageSizePopup = popup((1...12).map { String($0) })
        pageSizePopup.widthAnchor.constraint(equalToConstant: 80).isActive = true
        root.addArrangedSubview(row("每页候选数量", pageSizePopup))

        // ── 外观：左右分栏 ──
        root.addArrangedSubview(hdr("外观"))

        let leftCol = NSStackView()
        leftCol.orientation = .vertical
        leftCol.alignment = .leading
        leftCol.spacing = 9

        schemePopup = popup([])
        schemePopup.target = self
        schemePopup.action = #selector(anyChange)
        schemePopup.widthAnchor.constraint(equalToConstant: 210).isActive = true
        leftCol.addArrangedSubview(row("配色方案", schemePopup))

        layoutPopup = popup(["横排 linear", "竖排 stacked"])
        layoutPopup.target = self
        layoutPopup.action = #selector(anyChange)
        layoutPopup.widthAnchor.constraint(equalToConstant: 180).isActive = true
        leftCol.addArrangedSubview(row("候选排列", layoutPopup))

        orientPopup = popup(["横向 horizontal", "竖排 vertical"])
        orientPopup.target = self
        orientPopup.action = #selector(anyChange)
        orientPopup.widthAnchor.constraint(equalToConstant: 180).isActive = true
        leftCol.addArrangedSubview(row("文字方向", orientPopup))

        fontStepper = NumberStepper(value: 16, min: 10, max: 32, step: 1, onChange: { [weak self] _ in self?.anyChange() })
        leftCol.addArrangedSubview(row("字号", fontStepper))

        cornerStepper = NumberStepper(value: 7, min: 0, max: 20, step: 1, onChange: { [weak self] _ in self?.anyChange() })
        leftCol.addArrangedSubview(row("圆角半径", cornerStepper))

        spacingStepper = NumberStepper(value: 5, min: 0, max: 20, step: 1, onChange: { [weak self] _ in self?.anyChange() })
        leftCol.addArrangedSubview(row("行间距", spacingStepper))

        shadowStepper = NumberStepper(value: 0, min: 0, max: 20, step: 1, onChange: { [weak self] _ in self?.anyChange() })
        leftCol.addArrangedSubview(row("阴影大小", shadowStepper))

        formatField = NSTextField(string: "[label]. [candidate] [comment]")
        formatField.translatesAutoresizingMaskIntoConstraints = false
        formatField.widthAnchor.constraint(equalToConstant: 260).isActive = true
        formatField.target = self
        formatField.action = #selector(anyChange)
        (formatField as NSTextField).delegate = self
        leftCol.addArrangedSubview(row("候选格式", formatField))

        inlinePreeditCheck = NSButton(checkboxWithTitle: "拼音显示在输入处", target: self, action: #selector(anyChange))
        leftCol.addArrangedSubview(padLeft(inlinePreeditCheck, labelWidth + 10))

        // 右侧预览
        let rightCol = NSStackView()
        rightCol.orientation = .vertical
        rightCol.alignment = .leading
        rightCol.spacing = 8

        let pvTitle = NSTextField(labelWithString: "预览")
        pvTitle.font = NSFont.systemFont(ofSize: 11)
        pvTitle.textColor = .tertiaryLabelColor
        rightCol.addArrangedSubview(pvTitle)

        preview = CandidatePreviewView()
        preview.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            preview.widthAnchor.constraint(equalToConstant: 330),
            preview.heightAnchor.constraint(equalToConstant: 150)
        ])
        rightCol.addArrangedSubview(preview)

        let hint = NSTextField(wrappingLabelWithString: "左侧改动会立刻反映在这里，不需要部署。")
        hint.font = NSFont.systemFont(ofSize: 10)
        hint.textColor = .tertiaryLabelColor
        hint.preferredMaxLayoutWidth = 330
        hint.widthAnchor.constraint(equalToConstant: 330).isActive = true
        rightCol.addArrangedSubview(hint)

        let split = NSStackView(views: [leftCol, rightCol])
        split.orientation = .horizontal
        split.alignment = .top
        split.spacing = 28
        root.addArrangedSubview(split)

        // ── 功能开关 ──
        root.addArrangedSubview(hdr("功能开关"))
        imexCheck = NSButton(checkboxWithTitle: "相邻交换纠错（wozia 自动纠正为 我在）", target: nil, action: nil)
        root.addArrangedSubview(padLeft(imexCheck, labelWidth + 10))

        // ── 底部 ──
        let note = NSTextField(wrappingLabelWithString: "改动写入 *.custom.yaml 打补丁，不改动原文件；每次写入前自动备份。")
        note.font = NSFont.systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 700
        note.widthAnchor.constraint(equalToConstant: 700).isActive = true
        root.addArrangedSubview(note)

        let applyBtn = NSButton(title: "应用并重新部署", target: self, action: #selector(applyChanges))
        applyBtn.bezelStyle = .rounded
        applyBtn.keyEquivalent = "\r"
        let reloadBtn = NSButton(title: "重新读取", target: self, action: #selector(doReload))
        reloadBtn.bezelStyle = .rounded
        let updateBtn = NSButton(title: "检查更新", target: self, action: #selector(onCheckUpdates))
        updateBtn.bezelStyle = .rounded
        let btns = NSStackView(views: [applyBtn, reloadBtn, updateBtn])
        btns.orientation = .horizontal
        btns.spacing = 10
        root.addArrangedSubview(btns)

        statusLabel = NSTextField(labelWithString: "")
        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        root.addArrangedSubview(statusLabel)

        content.layoutSubtreeIfNeeded()
        let fit = root.fittingSize
        win.setContentSize(NSSize(width: max(720, fit.width + 44), height: fit.height + 40))
    }

    // MARK: - 小工具

    private func hdr(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.font = NSFont.boldSystemFont(ofSize: 12)
        l.textColor = .controlAccentColor
        return l
    }

    private func padLeft(_ v: NSView, _ by: CGFloat) -> NSView {
        let wrap = NSView()
        wrap.translatesAutoresizingMaskIntoConstraints = false
        v.translatesAutoresizingMaskIntoConstraints = false
        wrap.addSubview(v)
        NSLayoutConstraint.activate([
            v.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: by),
            v.topAnchor.constraint(equalTo: wrap.topAnchor),
            v.bottomAnchor.constraint(equalTo: wrap.bottomAnchor),
            v.trailingAnchor.constraint(lessThanOrEqualTo: wrap.trailingAnchor)
        ])
        return wrap
    }

    private func row(_ label: String, _ ctl: NSView) -> NSStackView {
        let l = NSTextField(labelWithString: label)
        l.translatesAutoresizingMaskIntoConstraints = false
        l.widthAnchor.constraint(equalToConstant: labelWidth).isActive = true
        l.alignment = .right
        let r = NSStackView(views: [l, ctl])
        r.orientation = .horizontal
        r.spacing = 10
        r.alignment = .centerY
        return r
    }

    private func popup(_ items: [String]) -> NSPopUpButton {
        let p = NSPopUpButton(frame: .zero, pullsDown: false)
        p.translatesAutoresizingMaskIntoConstraints = false
        if !items.isEmpty { p.addItems(withTitles: items) }
        return p
    }

    // MARK: - 数据

    func reload() {
        schemes = RimeConfig.readSchemes()
        let style = RimeConfig.readStyle()
        let sq = RimeConfig.readCustom(RimeConfig.squirrelCustom)
        let df = RimeConfig.readCustom(RimeConfig.defaultCustom)
        let ric = RimeConfig.readCustom(RimeConfig.rimeIceCustom)
        func pick(_ k: String, _ s: [String: String], _ fb: String) -> String {
            if let v = s[k], !v.isEmpty { return v }
            return fb
        }
        let names = schemes.map { $0.name }
        schemePopup.removeAllItems()
        schemePopup.addItems(withTitles: names)
        currentSchemeName = pick("style/color_scheme", sq, style["color_scheme"] ?? (names.first ?? ""))
        if names.contains(currentSchemeName) { schemePopup.selectItem(withTitle: currentSchemeName) }

        pageSizePopup.selectItem(withTitle: pick("menu/page_size", df, "5"))
        layoutPopup.selectItem(at: pick("style/candidate_list_layout", sq, style["candidate_list_layout"] ?? "stacked") == "linear" ? 0 : 1)
        orientPopup.selectItem(at: pick("style/text_orientation", sq, style["text_orientation"] ?? "horizontal") == "vertical" ? 1 : 0)

        fontStepper.setValue(Int(pick("style/font_point", sq, style["font_point"] ?? "16")) ?? 16)
        cornerStepper.setValue(Int(pick("style/corner_radius", sq, style["corner_radius"] ?? "7")) ?? 7)
        spacingStepper.setValue(Int(pick("style/line_spacing", sq, style["line_spacing"] ?? "5")) ?? 5)
        shadowStepper.setValue(Int(pick("style/shadow_size", sq, style["shadow_size"] ?? "0")) ?? 0)

        formatField.stringValue = pick("style/candidate_format", sq, style["candidate_format"] ?? "[label]. [candidate] [comment]")
        inlinePreeditCheck.state = pick("style/inline_preedit", sq, style["inline_preedit"] ?? "true") == "true" ? .on : .off
        imexCheck.state = pick("imex_filter/enabled", ric, "true") == "true" ? .on : .off

        refreshPreview()
        statusLabel.stringValue = "已读取当前配置"
        statusLabel.textColor = .secondaryLabelColor
    }

    /// 把左侧所有外观控件的当前值同步到右侧预览
    private func refreshPreview() {
        if let s = schemes.first(where: { $0.name == currentSchemeName }) {
            preview.apply(scheme: s)
        }
        preview.fontSize = CGFloat(fontStepper.value)
        preview.cornerRadius = CGFloat(cornerStepper.value)
        preview.lineSpacing = CGFloat(spacingStepper.value)
        preview.shadowSize = CGFloat(shadowStepper.value)
        preview.layout = layoutPopup.indexOfSelectedItem == 0 ? "linear" : "stacked"
        preview.textOrientation = orientPopup.indexOfSelectedItem == 1 ? "vertical" : "horizontal"
        preview.showPreedit = (inlinePreeditCheck.state == .on)
        preview.candidateFormat = formatField.stringValue
    }

    // MARK: - 动作

    @objc private func anyChange() { refreshPreview() }
    @objc private func doReload() { reload() }

    @objc private func onCheckUpdates() { runUpdateCheck(interactive: true) }

    /// 检查引擎与词库更新。interactive=false 时不弹窗（静默检查）。
    func runUpdateCheck(interactive: Bool) {
        if interactive {
            statusLabel.stringValue = "正在检查更新…"
            statusLabel.textColor = .secondaryLabelColor
        }
        UpdateChecker.check { [weak self] result in
            guard let self = self else { return }
            let e = result.engine
            let l = result.lexicon

            var parts: [String] = []
            parts.append("引擎 " + (e.current ?? "?") +
                         (e.hasUpdate ? " → \(e.latest!)" : "（最新）"))
            if l.latest != nil {
                parts.append(l.hasUpdate ? "词库有更新" : "词库最新")
            } else {
                parts.append("词库检查失败")
            }
            let summary = parts.joined(separator: "  ·  ")

            self.statusLabel.stringValue = summary
            self.statusLabel.textColor = (e.hasUpdate || l.hasUpdate) ? .systemOrange : .systemGreen

            if interactive {
                let alert = NSAlert()
                alert.messageText = (e.hasUpdate || l.hasUpdate) ? "有可用更新" : "已是最新"
                var info = "输入法引擎：\(e.current ?? "未知")"
                if e.hasUpdate { info += "  →  可更新到 \(e.latest!)" }
                info += "\n词库（rime-ice）："
                info += l.hasUpdate ? "有新版本，可重新下载 full.zip 覆盖" : "已是最新"
                alert.informativeText = info
                alert.addButton(withTitle: "好")
                if e.hasUpdate {
                    alert.addButton(withTitle: "打开下载页")
                }
                let resp = alert.runModal()
                if e.hasUpdate && resp == .alertSecondButtonReturn {
                    NSWorkspace.shared.open(URL(string: "https://github.com/rime/squirrel/releases/latest")!)
                }
            }
        }
    }

    @objc private func applyChanges() {
        var p: [String: String] = [:]
        p["style/color_scheme"] = currentSchemeName
        p["style/color_scheme_dark"] = currentSchemeName
        p["style/candidate_list_layout"] = layoutPopup.indexOfSelectedItem == 0 ? "linear" : "stacked"
        p["style/text_orientation"] = orientPopup.indexOfSelectedItem == 1 ? "vertical" : "horizontal"
        p["style/font_point"] = String(fontStepper.value)
        p["style/corner_radius"] = String(cornerStepper.value)
        p["style/line_spacing"] = String(spacingStepper.value)
        p["style/shadow_size"] = String(shadowStepper.value)
        p["style/candidate_format"] = formatField.stringValue
        p["style/inline_preedit"] = inlinePreeditCheck.state == .on ? "true" : "false"

        let probe = "patch:\n  style/candidate_format: " + RimeConfig.yamlScalar(formatField.stringValue) + "\n"
        if let err = RimeConfig.validateYamlShape(probe) {
            statusLabel.stringValue = "格式非法: " + err
            statusLabel.textColor = .systemRed
            return
        }
        if case .failure(let e) = RimeConfig.mergeWrite(RimeConfig.squirrelCustom, patch: p) {
            statusLabel.stringValue = e.localizedDescription
            statusLabel.textColor = .systemRed
            return
        }
        RimeConfig.mergeWrite(RimeConfig.defaultCustom, patch: ["menu/page_size": pageSizePopup.titleOfSelectedItem ?? "5"])
        RimeConfig.mergeWrite(RimeConfig.rimeIceCustom, patch: ["imex_filter/enabled": imexCheck.state == .on ? "true" : "false"])
        statusLabel.stringValue = "已写入，正在重新部署…"
        statusLabel.textColor = .secondaryLabelColor
        RimeConfig.redeploy { [weak self] in
            self?.statusLabel.stringValue = "部署完成"
            self?.statusLabel.textColor = .systemGreen
        }
    }
}

extension ConfigWindowController: NSTextFieldDelegate {
    func controlTextDidChange(_ obj: Notification) {
        refreshPreview()
    }
}
