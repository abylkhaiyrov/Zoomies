import AppKit

@MainActor
final class PanelRowView: NSView {
    static let height: CGFloat = 16
    private static let progressHeight: CGFloat = 26

    private let label = NSTextField(labelWithString: "")
    private let value = NSTextField(labelWithString: "")
    private let indicator = NSImageView()
    private var row: PanelRow
    private var highlighted = false

    private static let headingHeight: CGFloat = 20

    var rowHeight: CGFloat {
        if row.progress != nil { return Self.progressHeight }
        return row.emphasized ? Self.headingHeight : Self.height
    }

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
        label.font = .systemFont(ofSize: 12, weight: row.emphasized ? .semibold : .regular)
        needsDisplay = true
        needsLayout = true
    }

    func setHighlighted(_ highlighted: Bool) {
        self.highlighted = highlighted
        needsDisplay = true
        let resting: NSColor = row.emphasized ? .labelColor : .secondaryLabelColor
        label.textColor = highlighted ? .selectedMenuItemTextColor : resting
        value.textColor = highlighted ? .selectedMenuItemTextColor : (row.dimmed ? .secondaryLabelColor : .labelColor)
        indicator.contentTintColor = highlighted ? .selectedMenuItemTextColor : row.indicator?.color
    }

    private var leading: CGFloat { row.indicator == nil ? 0 : 12 }

    private var labelWidth: CGFloat { ceil(label.intrinsicContentSize.width) + 4 }
    private var valueWidth: CGFloat { row.value.isEmpty ? 0 : ceil(value.intrinsicContentSize.width) + 4 }
    var fittingWidth: CGFloat { leading + labelWidth + valueWidth }

    override func layout() {
        super.layout()
        let textY = row.progress == nil ? 0 : rowHeight - Self.height
        indicator.frame = NSRect(x: 1, y: textY + 4, width: 8, height: 8)
        let available = bounds.width - leading
        let width = min(valueWidth, floor(available * 0.65))
        label.frame = NSRect(x: leading, y: textY, width: max(0, available - width), height: Self.height)
        value.frame = NSRect(x: bounds.width - width, y: textY, width: width, height: Self.height)
        label.toolTip = labelWidth > label.frame.width ? row.label : nil
        value.toolTip = valueWidth > width ? row.value : nil
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let progress = row.progress else { return }
        let track = NSRect(x: 0, y: 4, width: bounds.width, height: 4)
        let base: NSColor = highlighted ? .selectedMenuItemTextColor : .labelColor
        base.withAlphaComponent(highlighted ? 0.35 : 0.12).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        let width = bounds.width * progress
        guard width > 0 else { return }
        let color: NSColor = highlighted ? .selectedMenuItemTextColor : row.progressTint.color
        color.withAlphaComponent(row.dimmed ? 0.45 : 1).setFill()
        let fill = NSRect(x: 0, y: track.minY, width: max(width, 4), height: track.height)
        NSBezierPath(roundedRect: fill, xRadius: 2, yRadius: 2).fill()
    }
}
