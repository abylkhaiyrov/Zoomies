import AppKit

@MainActor
final class PanelRowView: NSView {
    static let height: CGFloat = 16

    private let label = NSTextField(labelWithString: "")
    private let value = NSTextField(labelWithString: "")
    private let indicator = NSImageView()
    private var row: PanelRow

    init(_ row: PanelRow) {
        self.row = row
        super.init(frame: .zero)
        label.font = .systemFont(ofSize: 12)
        value.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        value.alignment = .right
        for field in [label, value] {
            field.usesSingleLineMode = true
            field.lineBreakMode = .byTruncatingTail
            field.setAccessibilityElement(false)
            addSubview(field)
        }
        indicator.image = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)
        indicator.setAccessibilityElement(false)
        addSubview(indicator)
        setAccessibilityElement(false)
        update(row)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func update(_ row: PanelRow) {
        self.row = row
        label.stringValue = row.label
        value.stringValue = row.value
        indicator.isHidden = row.indicator == nil
        needsLayout = true
    }

    func setHighlighted(_ highlighted: Bool) {
        label.textColor = highlighted ? .selectedMenuItemTextColor : .secondaryLabelColor
        value.textColor = highlighted ? .selectedMenuItemTextColor : (row.dimmed ? .secondaryLabelColor : .labelColor)
        indicator.contentTintColor = highlighted ? .selectedMenuItemTextColor : row.indicator?.color
    }

    private var leading: CGFloat { row.indicator == nil ? 0 : 12 }

    private var labelWidth: CGFloat { ceil(label.intrinsicContentSize.width) + 4 }
    private var valueWidth: CGFloat { row.value.isEmpty ? 0 : ceil(value.intrinsicContentSize.width) + 4 }
    var fittingWidth: CGFloat { leading + labelWidth + valueWidth }

    override func layout() {
        super.layout()
        indicator.frame = NSRect(x: 1, y: 4, width: 8, height: 8)
        let available = bounds.width - leading
        let width = min(valueWidth, floor(available * 0.65))
        label.frame = NSRect(x: leading, y: 0, width: max(0, available - width), height: Self.height)
        value.frame = NSRect(x: bounds.width - width, y: 0, width: width, height: Self.height)
        label.toolTip = labelWidth > label.frame.width ? row.label : nil
        value.toolTip = valueWidth > width ? row.value : nil
    }
}
