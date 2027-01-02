import AppKit

@MainActor
final class PanelSectionView: NSView {
    static let width: CGFloat = 368
    private static let inset: CGFloat = 16
    private static let padding: CGFloat = 8
    private static let buttonHeight: CGFloat = 24

    private let header = PanelHeaderView()
    private var rows: [PanelRowView] = []
    private var actionButton: NSButton?
    private var content: PanelContent
    private var inlineSpacing: CGFloat?
    private var highlighted = false

    var onButton: (() -> Void)?
    var showsSeparator = false

    override var isFlipped: Bool { true }

    init(content: PanelContent) {
        self.content = content
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 0))
        addSubview(header)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        apply(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func update(_ newContent: PanelContent) {
        guard newContent != content else { return }
        apply(newContent)
    }

    private func apply(_ newContent: PanelContent) {
        content = newContent
        header.update(content)
        configureRows()
        configureButton()
        updateColors()
        updateAccessibility()
        let stacked = rows.dropFirst(inlineCount).reduce(0) { $0 + $1.rowHeight }
        let rowsHeight = stacked + (inlineSpacing == nil ? 0 : PanelRowView.height)
        var height = Self.padding * 2 + header.height + rowsHeight
        if actionButton != nil { height += Self.buttonHeight + 4 }
        if frame.height != height {
            setFrameSize(NSSize(width: frame.width, height: height))
        }
        needsLayout = true
    }

    private var allRows: [PanelRow] { content.rows + content.details }

    private var inlineCount: Int { inlineSpacing == nil ? 0 : content.rows.count }

    private func configureRows() {
        while rows.count > allRows.count {
            rows.removeLast().removeFromSuperview()
        }
        for (index, row) in allRows.enumerated() {
            if index < rows.count {
                rows[index].update(row)
            } else {
                let view = PanelRowView(row)
                rows.append(view)
                addSubview(view)
            }
        }
        inlineSpacing = nil
        let summary = rows.prefix(content.rows.count)
        if case .processor = content.graph, summary.count > 1 {
            let occupied = summary.reduce(0) { $0 + $1.fittingWidth }
            let spacing = (bodyWidth - occupied) / CGFloat(summary.count - 1)
            if spacing >= 8 { inlineSpacing = spacing }
        }
    }

    private func configureButton() {
        guard let title = content.buttonTitle else {
            actionButton?.removeFromSuperview()
            actionButton = nil
            return
        }
        if let actionButton {
            actionButton.title = title
            return
        }
        let button = NSButton(title: title, target: self, action: #selector(buttonPressed))
        button.bezelStyle = .rounded
        button.controlSize = .small
        actionButton = button
        addSubview(button)
    }

    private func updateAccessibility() {
        let details = (content.rows + content.details.filter { !$0.value.isEmpty }).map { row in
            row.value.isEmpty ? row.label : String(localized: "\(row.label): \(row.value)")
        }.joined(separator: ", ")
        var summary = content.title
        if case .download = content.graph {
            let download = String(localized: "Download")
            summary = String(localized: "\(summary), \(download)")
        }
        if !content.value.isEmpty {
            summary = String(localized: "\(summary), \(content.value)")
        }
        setAccessibilityLabel(summary)
        setAccessibilityValue(details)
    }

    func setHighlighted(_ selected: Bool) {
        guard highlighted != selected else { return }
        highlighted = selected
        updateColors()
        needsDisplay = true
    }

    private func updateColors() {
        header.setHighlighted(highlighted)
        for row in rows { row.setHighlighted(highlighted) }
    }

    override func draw(_ dirtyRect: NSRect) {
        if highlighted {
            NSColor.selectedContentBackgroundColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 5, dy: 1), xRadius: 6, yRadius: 6).fill()
        } else if showsSeparator {
            NSColor.separatorColor.setFill()
            NSRect(x: Self.inset, y: 0, width: bodyWidth, height: 1).fill()
        }
    }

    private var bodyWidth: CGFloat { bounds.width - 2 * Self.inset }

    override func layout() {
        super.layout()
        header.frame = NSRect(x: Self.inset, y: Self.padding, width: bodyWidth, height: header.height)
        let start = Self.inset + PanelHeaderView.textInset
        var y = header.frame.maxY
        if let inlineSpacing {
            var x = Self.inset
            for row in rows.prefix(inlineCount) {
                row.frame = NSRect(x: x.rounded(), y: y, width: row.fittingWidth, height: PanelRowView.height)
                x += row.fittingWidth + inlineSpacing
            }
            y += PanelRowView.height
        }
        for row in rows.dropFirst(inlineCount) {
            row.frame = NSRect(x: start, y: y, width: bounds.width - start - Self.inset, height: row.rowHeight)
            y += row.rowHeight
        }
        if let actionButton {
            actionButton.frame = NSRect(
                x: start, y: y + 4, width: actionButton.fittingSize.width, height: Self.buttonHeight)
        }
    }

    @objc private func buttonPressed() { onButton?() }
}
