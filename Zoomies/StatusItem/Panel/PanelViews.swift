import AppKit
import ZoomiesCore

@MainActor
final class UsageBarView: NSView {
    var bar: PanelBar? {
        didSet { if bar != oldValue { needsDisplay = true } }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        NSColor.labelColor.withAlphaComponent(0.14).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        guard let bar else { return }
        let width = max(bounds.width * FrameTiming.clampUnit(bar.fraction), bounds.height)
        bar.tint.color.setFill()
        NSBezierPath(
            roundedRect: NSRect(x: 0, y: 0, width: width, height: bounds.height), xRadius: radius, yRadius: radius
        ).fill()
    }
}

@MainActor
final class SparklineView: NSView {
    var points: [LoadHistory.Point] = [] {
        didSet { if points != oldValue { needsDisplay = true } }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let area = bounds.insetBy(dx: 0, dy: 1)
        NSColor.labelColor.withAlphaComponent(0.14).setStroke()
        let base = NSBezierPath()
        base.move(to: NSPoint(x: 0, y: area.maxY))
        base.line(to: NSPoint(x: area.maxX, y: area.maxY))
        base.lineWidth = 1
        base.stroke()
        guard points.count >= 2 else { return }
        let coordinates = points.map { point in
            NSPoint(
                x: area.width * (1 - CGFloat(point.age / LoadHistory.window)),
                y: area.maxY - area.height * CGFloat(FrameTiming.clampUnit(point.value)))
        }
        let line = NSBezierPath()
        line.move(to: coordinates[0])
        for coordinate in coordinates.dropFirst() { line.line(to: coordinate) }
        let fill = line.copy() as? NSBezierPath ?? line
        fill.line(to: NSPoint(x: coordinates[coordinates.count - 1].x, y: area.maxY))
        fill.line(to: NSPoint(x: coordinates[0].x, y: area.maxY))
        fill.close()
        NSColor.controlAccentColor.withAlphaComponent(0.22).setFill()
        fill.fill()
        NSColor.controlAccentColor.setStroke()
        line.lineWidth = 1.5
        line.lineJoinStyle = .round
        line.stroke()
    }
}

@MainActor
final class PanelSectionView: NSView {
    static let width: CGFloat = 350
    private static let inset: CGFloat = 14
    private static let textX: CGFloat = 40
    private static let headerHeight: CGFloat = 22
    private static let buttonHeight: CGFloat = 22
    private static let rowHeight: CGFloat = 15
    private static let barHeight: CGFloat = 5
    private static let historyHeight: CGFloat = 24
    private static let gap: CGFloat = 4
    private static let padding: CGFloat = 6

    private let icon = NSImageView()
    private let titleLabel = PanelSectionView.makeLabel(.systemFont(ofSize: 13, weight: .semibold))
    private let valueLabel = PanelSectionView.makeLabel(
        .monospacedDigitSystemFont(ofSize: 17, weight: .semibold), alignment: .right)
    private let actionButton: NSButton?
    var onButton: (() -> Void)?
    private let barView: UsageBarView?
    private let historyView: SparklineView?
    private let rowLabels: [NSTextField]
    private let rowValues: [NSTextField]
    private var content: PanelContent
    private let actionable: Bool

    override var isFlipped: Bool { true }

    init(content: PanelContent, actionable: Bool) {
        self.content = content
        self.actionable = actionable
        barView = content.bar == nil ? nil : UsageBarView()
        historyView = content.history == nil ? nil : SparklineView()
        actionButton = content.buttonTitle == nil ? nil : NSButton(title: "", target: nil, action: nil)
        rowLabels = content.rows.map { _ in PanelSectionView.makeLabel(.systemFont(ofSize: 11)) }
        rowValues = content.rows.map { _ in
            PanelSectionView.makeLabel(.monospacedDigitSystemFont(ofSize: 11, weight: .regular), alignment: .right)
        }
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: Self.height(for: content)))

        icon.imageScaling = .scaleProportionallyDown
        icon.setAccessibilityElement(false)
        addSubview(icon)
        addSubview(titleLabel)
        addSubview(valueLabel)
        if let barView { addSubview(barView) }
        if let historyView { addSubview(historyView) }
        for field in rowLabels + rowValues { addSubview(field) }
        if let actionButton {
            actionButton.bezelStyle = .rounded
            actionButton.controlSize = .small
            actionButton.target = self
            actionButton.action = #selector(buttonPressed)
            addSubview(actionButton)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        apply(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    static func height(for content: PanelContent) -> CGFloat {
        var height = padding * 2 + headerHeight
        if content.bar != nil { height += gap - 1 + barHeight }
        if content.history != nil { height += gap + historyHeight }
        if !content.rows.isEmpty { height += gap + CGFloat(content.rows.count) * rowHeight }
        if content.buttonTitle != nil { height += gap + buttonHeight }
        return height
    }

    private static func makeLabel(_ font: NSFont, alignment: NSTextAlignment = .left) -> NSTextField {
        let field = NSTextField(labelWithString: "")
        field.font = font
        field.alignment = alignment
        field.lineBreakMode = .byTruncatingTail
        field.setAccessibilityElement(false)
        return field
    }

    private var isHighlighted: Bool { actionable && (enclosingMenuItem?.isHighlighted ?? false) }

    func update(_ newContent: PanelContent) {
        guard newContent.rows.count == content.rows.count, (newContent.bar == nil) == (content.bar == nil),
            (newContent.buttonTitle == nil) == (content.buttonTitle == nil),
            (newContent.history == nil) == (content.history == nil), newContent != content
        else { return }
        content = newContent
        apply(newContent)
    }

    private func apply(_ content: PanelContent) {
        let image = NSImage(systemSymbolName: content.symbol, accessibilityDescription: nil)
        icon.image = image?.withSymbolConfiguration(.init(pointSize: 14, weight: .regular))
        titleLabel.stringValue = content.title
        valueLabel.stringValue = content.value
        actionButton?.title = content.buttonTitle ?? ""
        barView?.bar = content.bar
        historyView?.points = content.history ?? []
        for (index, row) in content.rows.enumerated() {
            rowLabels[index].attributedStringValue = attributed(row)
            rowValues[index].stringValue = row.value
        }
        applyColors()
        let details = content.rows.map { row in
            row.value.isEmpty ? row.label : String(localized: "\(row.label): \(row.value)")
        }.joined(separator: ", ")
        let summary = content.value.isEmpty ? content.title : String(localized: "\(content.title), \(content.value)")
        setAccessibilityLabel(summary)
        setAccessibilityValue(details)
        enclosingMenuItem?.title = summary
    }

    private func attributed(_ row: PanelRow) -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: 11)
        let result = NSMutableAttributedString()
        if let indicator = row.indicator {
            result.append(
                NSAttributedString(string: "● ", attributes: [.font: font, .foregroundColor: indicator.color]))
        }
        result.append(NSAttributedString(string: row.label, attributes: [.font: font]))
        return result
    }

    private func applyColors() {
        let highlighted = isHighlighted
        let selected = NSColor.selectedMenuItemTextColor
        titleLabel.textColor = highlighted ? selected : .labelColor
        valueLabel.textColor = highlighted ? selected : .labelColor
        icon.contentTintColor = highlighted ? selected : .secondaryLabelColor
        for (index, row) in content.rows.enumerated() {
            let color: NSColor = highlighted ? selected : (row.dimmed ? .tertiaryLabelColor : .secondaryLabelColor)
            rowLabels[index].textColor = color
            rowValues[index].textColor = color
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        if isHighlighted {
            NSColor.selectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 1), xRadius: 6, yRadius: 6).fill()
        }
        applyColors()
    }

    override func layout() {
        super.layout()
        let textWidth = bounds.width - Self.textX - Self.inset
        var y = Self.padding
        icon.frame = NSRect(x: Self.inset, y: y + 2, width: 22, height: 18)
        let valueWidth = min(max(valueLabel.intrinsicContentSize.width + 4, 40), textWidth * 0.6)
        valueLabel.frame = NSRect(x: bounds.width - Self.inset - valueWidth, y: y, width: valueWidth, height: 21)
        titleLabel.frame = NSRect(x: Self.textX, y: y + 3, width: textWidth - valueWidth - 4, height: 17)
        y += Self.headerHeight
        if let barView {
            y += Self.gap - 1
            barView.frame = NSRect(x: Self.textX, y: y, width: textWidth, height: Self.barHeight)
            y += Self.barHeight
        }
        if let historyView {
            y += Self.gap
            historyView.frame = NSRect(x: Self.textX, y: y, width: textWidth, height: Self.historyHeight)
            y += Self.historyHeight
        }
        if !content.rows.isEmpty { y += Self.gap }
        let labelColumn: CGFloat = 172
        for index in content.rows.indices {
            let wide = content.rows[index].value.isEmpty
            rowLabels[index].frame = NSRect(
                x: Self.textX, y: y, width: wide ? textWidth : labelColumn, height: Self.rowHeight)
            rowValues[index].frame = NSRect(
                x: Self.textX + labelColumn, y: y, width: textWidth - labelColumn, height: Self.rowHeight)
            y += Self.rowHeight
        }
        if let actionButton {
            y += Self.gap
            let size = actionButton.fittingSize
            actionButton.frame = NSRect(x: Self.textX, y: y, width: size.width, height: Self.buttonHeight)
        }
    }

    @objc private func buttonPressed() { onButton?() }
}
