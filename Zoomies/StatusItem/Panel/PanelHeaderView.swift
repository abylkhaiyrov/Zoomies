import AppKit

@MainActor
final class PanelHeaderView: NSView {
    static let textInset: CGFloat = 26
    private static let titleHeight: CGFloat = 24
    private static let historyHeight: CGFloat = 44

    private let icon = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let value = NSTextField(labelWithString: "")
    private let graph = PanelGraphView()
    private let period = NSTextField(labelWithString: String(localized: "Last 60 seconds"))
    private let download = NSImageView()
    private var symbol: String?

    override var isFlipped: Bool { true }

    var height: CGFloat {
        guard !period.isHidden else { return Self.titleHeight }
        return Self.titleHeight + Self.historyHeight + 4
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        period.font = .systemFont(ofSize: 11)
        download.image = NSImage(systemSymbolName: "arrow.down", accessibilityDescription: nil)
        download.toolTip = String(localized: "Download")
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        value.alignment = .right
        for view in [icon, title, value, graph, period, download] {
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func update(_ content: PanelContent) {
        if symbol != content.symbol {
            let image = NSImage(systemSymbolName: content.symbol, accessibilityDescription: nil)
            icon.image = image?.withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
            symbol = content.symbol
        }
        title.stringValue = content.title
        value.stringValue = content.value
        if case .processor = content.graph {
            period.isHidden = false
        } else {
            period.isHidden = true
        }
        if case .download = content.graph {
            download.isHidden = false
        } else {
            download.isHidden = true
        }
        value.font = .monospacedDigitSystemFont(ofSize: period.isHidden ? 16 : 20, weight: .semibold)
        graph.graph = content.graph
        needsLayout = true
    }

    func setHighlighted(_ highlighted: Bool) {
        let foreground: NSColor = highlighted ? .selectedMenuItemTextColor : .labelColor
        let secondary: NSColor = highlighted ? .selectedMenuItemTextColor : .secondaryLabelColor
        title.textColor = foreground
        value.textColor = foreground
        download.contentTintColor = foreground
        icon.contentTintColor = secondary
        period.textColor = secondary
        graph.highlighted = highlighted
    }

    override func layout() {
        super.layout()
        let center = Self.titleHeight / 2
        icon.frame = NSRect(x: 0, y: center - 10, width: 20, height: 20)
        let titleWidth = ceil(title.intrinsicContentSize.width) + 4
        title.frame = NSRect(x: Self.textInset, y: center - 9, width: titleWidth, height: 18)
        let valueWidth = min(ceil(value.intrinsicContentSize.width) + 4, bounds.width / 2)
        let valueHeight = value.intrinsicContentSize.height
        value.frame = NSRect(
            x: bounds.width - valueWidth, y: (center - valueHeight / 2).rounded(),
            width: valueWidth, height: valueHeight)
        switch graph.graph {
        case .processor:
            let start = title.frame.maxX + 2
            period.frame = NSRect(x: start, y: center - 7, width: value.frame.minX - start, height: 15)
            graph.frame = NSRect(x: 0, y: Self.titleHeight, width: bounds.width, height: Self.historyHeight)
        case .usage:
            let start = max(152, title.frame.maxX + 8)
            let end = bounds.width - max(62, valueWidth + 8)
            graph.frame = NSRect(x: start, y: center - 3, width: max(0, end - start), height: 6)
        case .download:
            let end = value.frame.minX - 14
            download.frame = NSRect(x: end, y: center - 7, width: 14, height: 14)
            let start = title.frame.maxX + 14
            graph.frame = NSRect(x: start, y: center - 11, width: max(0, end - start - 12), height: 22)
        case .none:
            graph.frame = .zero
        }
    }
}
