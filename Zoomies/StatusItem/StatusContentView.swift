import AppKit

/// Content of the status item button: the runner icon and the percent text.
///
/// `NSStatusBarButton` redraws its whole cell (image, title, tinting) on every `image` assignment,
/// which costs milliseconds. Here the icon is a `CALayer` whose `contents` is swapped to a
/// pre-decoded `CGImage`, so a frame change involves no drawing code at all. The text is a separate
/// view that is touched at most once per second.
@MainActor
final class StatusContentView: NSView {
    static let padding: CGFloat = 6
    static let gap: CGFloat = 3
    static let iconHeight: CGFloat = 18
    static let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    /// Width of the widest text, "100%", in the monospaced digit font.
    static let textWidth: CGFloat = ceil(
        NSAttributedString(string: "100%", attributes: [.font: font]).size().width)

    private let iconLayer = CALayer()
    private let maskLayer = CALayer()
    private let label = NSTextField(labelWithString: "")
    private var frames: [CGImage] = []
    private var iconWidth: CGFloat = 0
    private var isTemplate = true
    private var showsText = true

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        // Frame swaps must not animate.
        let noActions: [String: any CAAction] = [
            "contents": NSNull(), "backgroundColor": NSNull(), "bounds": NSNull(), "position": NSNull(),
        ]
        iconLayer.actions = noActions
        maskLayer.actions = noActions
        iconLayer.contentsGravity = .resize
        maskLayer.contentsGravity = .resize
        layer?.addSublayer(iconLayer)

        label.font = Self.font
        label.textColor = .labelColor
        label.alignment = .right
        label.isBordered = false
        label.drawsBackground = false
        label.setAccessibilityElement(false)
        addSubview(label)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Clicks must reach the status bar button underneath.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Total width of the status item for the current runner and text setting.
    var contentWidth: CGFloat {
        Self.padding * 2 + iconWidth + (showsText ? Self.gap + Self.textWidth : 0)
    }

    func setRunner(frames: [CGImage], width: CGFloat, isTemplate: Bool) {
        self.frames = frames
        iconWidth = width
        self.isTemplate = isTemplate
        if isTemplate {
            iconLayer.mask = maskLayer
            iconLayer.contents = nil
        } else {
            iconLayer.mask = nil
            iconLayer.backgroundColor = nil
        }
        updateTint()
        needsLayout = true
        showFrame(0)
    }

    func setShowsText(_ shows: Bool) {
        showsText = shows
        label.isHidden = !shows
        needsLayout = true
    }

    func setText(_ text: String) {
        label.stringValue = text
    }

    /// Per-frame update: one property assignment.
    func showFrame(_ index: Int) {
        guard index < frames.count else { return }
        if isTemplate {
            maskLayer.contents = frames[index]
        } else {
            iconLayer.contents = frames[index]
        }
    }

    override func layout() {
        super.layout()
        let iconFrame = CGRect(
            x: Self.padding, y: ((bounds.height - Self.iconHeight) / 2).rounded(),
            width: iconWidth, height: Self.iconHeight)
        iconLayer.frame = iconFrame
        maskLayer.frame = CGRect(origin: .zero, size: iconFrame.size)
        let labelHeight = ceil(label.intrinsicContentSize.height)
        label.frame = CGRect(
            x: Self.padding + iconWidth + Self.gap, y: ((bounds.height - labelHeight) / 2).rounded(),
            width: Self.textWidth, height: labelHeight)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateTint()
    }

    /// Template frames are black-on-transparent masks; fill them with the menu bar's text colour.
    private func updateTint() {
        guard isTemplate else { return }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            iconLayer.backgroundColor = NSColor.labelColor.cgColor
        }
    }
}
