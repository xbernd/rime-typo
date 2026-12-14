import AppKit

/// 数字输入 + 减号/加号按钮。
///
/// 直接输入数字或点按钮都生效，超出范围自动夹紧。
final class NumberStepper: NSView, NSTextFieldDelegate {

    private let field: NSTextField
    private let minusBtn: NSButton
    private let plusBtn: NSButton
    private let minValue: Int
    private let maxValue: Int
    private let stepValue: Int
    private let onChange: (Int) -> Void

    private(set) var value: Int

    init(value: Int, min: Int, max: Int, step: Int = 1, onChange: @escaping (Int) -> Void) {
        self.value = value
        self.minValue = min
        self.maxValue = max
        self.stepValue = step
        self.onChange = onChange

        field = NSTextField(string: String(value))
        minusBtn = NSButton(title: "−", target: nil, action: nil)
        plusBtn = NSButton(title: "+", target: nil, action: nil)

        super.init(frame: .zero)

        translatesAutoresizingMaskIntoConstraints = false

        field.translatesAutoresizingMaskIntoConstraints = false
        field.alignment = .center
        field.delegate = self
        field.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)

        for b in [minusBtn, plusBtn] {
            b.translatesAutoresizingMaskIntoConstraints = false
            b.bezelStyle = .rounded
            b.setButtonType(.momentaryPushIn)
            b.font = NSFont.systemFont(ofSize: 13, weight: .medium)
            b.widthAnchor.constraint(equalToConstant: 26).isActive = true
        }
        minusBtn.target = self
        minusBtn.action = #selector(decrement)
        plusBtn.target = self
        plusBtn.action = #selector(increment)

        let row = NSStackView(views: [minusBtn, field, plusBtn])
        row.orientation = .horizontal
        row.spacing = 4
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            field.widthAnchor.constraint(equalToConstant: 46),
            field.heightAnchor.constraint(equalToConstant: 22)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func setValue(_ v: Int) {
        value = clamp(v)
        field.stringValue = String(value)
        updateButtons()
    }

    private func clamp(_ v: Int) -> Int { Swift.max(minValue, Swift.min(maxValue, v)) }

    private func updateButtons() {
        minusBtn.isEnabled = value > minValue
        plusBtn.isEnabled = value < maxValue
    }

    @objc private func decrement() {
        setValue(value - stepValue)
        onChange(value)
    }

    @objc private func increment() {
        setValue(value + stepValue)
        onChange(value)
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        commitField()
    }

    func controlTextDidChange(_ obj: Notification) {
        // 输入过程中不夹紧，避免打字被打断；
        // 但让预览跟着走（能解析成数字就更新）
        if let v = Int(field.stringValue) {
            value = clamp(v)
            updateButtons()
            onChange(value)
        }
    }

    private func commitField() {
        let v = Int(field.stringValue) ?? value
        setValue(v)
        onChange(value)
    }
}
