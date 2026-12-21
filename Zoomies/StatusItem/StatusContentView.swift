import AppKit

/// Content of the status item button: the runner icon and the percent text.
///
/// `NSStatusBarButton` redraws its whole cell (image, title, tinting) on every change, and an
/// `NSTextField` re-lays out text, each costing milliseconds per update. Here everything is a bare
/// `CALayer` whose `contents` is a pre-rendered, pre-tinted `CGImage`: a frame or digit change is a
/// property assignment with no drawing code. Images are re-tinted only when the menu bar appearance
/// changes.
@MainActor
final class StatusContentView: NSView {
    static let padding: CGFloat = 6
    static let gap: CGFloat = 3
    static let iconHeight: CGFloat = 18
    static let digitSlots = 3

    private static let atlas = GlyphAtlas(font: .monospacedDigitSystemFont(ofSize: 12, weight: .medium))

    private let iconLayer = CALayer()
    private let glyphLayers: [CALayer] = (0...3).map { _ in CALayer() }
    private var sourceFrames: [CGImage] = []
    private var tintedFrames: [CGImage] = []
    private var shownGlyphs: [Character?] = Array(repeating: nil, count: 4)
    private var frameIndex = 0
    private var tint: CGColor = NSColor.white.cgColor
    private var iconWidth: CGFloat = 0
    private var isTemplate = true
    private var showsText = true

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        // Contents swaps must never animate.
        let noActions: [String: any CAAction] = [
            "contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "hidden": NSNull(),
        ]
        for layer in [iconLayer] + glyphLayers {
            layer.actions = noActions
            layer.contentsGravity = .resize
            self.layer?.addSublayer(layer)
        }
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// Clicks must reach the status bar button underneath.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Width of the widest text, "100%".
    static var textWidth: CGFloat { atlas.digitWidth * CGFloat(digitSlots) + atlas.percentWidth }

    /// Total width of the status item for the current runner and text setting.
    var contentWidth: CGFloat {
        Self.padding * 2 + iconWidth + (showsText ? Self.gap + Self.textWidth : 0)
    }

    func setRunner(frames: [CGImage], width: CGFloat, isTemplate: Bool) {
        sourceFrames = frames
        iconWidth = width
        self.isTemplate = isTemplate
        retintFrames()
        needsLayout = true
        showFrame(0)
    }

    func setShowsText(_ shows: Bool) {
        showsText = shows
        for layer in glyphLayers { layer.isHidden = !shows }
        needsLayout = true
    }

    /// Shows `value` as up to three digits and a percent sign; `nil` shows a dash.
    func setPercent(_ value: Int?) {
        let characters: [Character?]
        if let value {
            let digits = Array(String(min(max(value, 0), 999)))
            let padding = [Character?](repeating: nil, count: Self.digitSlots - digits.count)
            characters = padding + digits.map { Character?($0) } + ["%"]
        } else {
            characters = [nil, nil, "–", nil]
        }
        for (index, character) in characters.enumerated() where character != shownGlyphs[index] {
            shownGlyphs[index] = character
            glyphLayers[index].contents = character.flatMap { Self.atlas.tinted[$0] }
        }
    }

    /// Per-frame update: one property assignment.
    func showFrame(_ index: Int) {
        guard index < tintedFrames.count else { return }
        frameIndex = index
        iconLayer.contents = tintedFrames[index]
    }

    /// Re-tints everything for the given menu bar appearance. Called when `effectiveAppearance`
    /// of the status bar button changes.
    ///
    /// The colour is what AppKit itself uses for template images in a status item (measured on
    /// macOS 26): white at 90 % on a dark menu bar, black at 85 % on a light one. Whether the bar is
    /// dark is read from the button's own appearance, not from the system theme, because the menu bar
    /// can be dark in light mode (and the other way round) depending on the wallpaper. The colour does
    /// not change while the menu is open, matching the system's rendering of `button.image`.
    func applyAppearance(_ appearance: NSAppearance) {
        var isDark = true
        appearance.performAsCurrentDrawingAppearance {
            let label = NSColor.labelColor.usingColorSpace(.deviceRGB)
            isDark = (label?.brightnessComponent ?? 1) > 0.5
        }
        let color = (isDark ? NSColor(white: 1, alpha: 0.90) : NSColor(white: 0, alpha: 0.85)).cgColor
        guard color != tint else { return }
        tint = color
        retintFrames()
        Self.atlas.retint(color)
        for (index, character) in shownGlyphs.enumerated() {
            glyphLayers[index].contents = character.flatMap { Self.atlas.tinted[$0] }
        }
    }

    private func retintFrames() {
        // Template frames are black-on-transparent masks, filled with the menu bar's text colour.
        tintedFrames = isTemplate ? sourceFrames.map { Self.tinted($0, with: tint) } : sourceFrames
        // Keep the visible frame in sync (the animation may be paused).
        if frameIndex < tintedFrames.count { iconLayer.contents = tintedFrames[frameIndex] }
    }

    override func layout() {
        super.layout()
        iconLayer.frame = CGRect(
            x: Self.padding, y: ((bounds.height - Self.iconHeight) / 2).rounded(),
            width: iconWidth, height: Self.iconHeight)

        let atlas = Self.atlas
        let height = atlas.lineHeight
        let y = ((bounds.height - height) / 2).rounded()
        var x = Self.padding + iconWidth + Self.gap
        for (index, layer) in glyphLayers.enumerated() {
            let width = index < Self.digitSlots ? atlas.digitWidth : atlas.percentWidth
            layer.frame = CGRect(x: x, y: y, width: width, height: height)
            x += width
        }
    }

    static func tinted(_ image: CGImage, with color: CGColor) -> CGImage {
        let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        guard
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        context.draw(image, in: rect)
        context.setBlendMode(.sourceIn)
        context.setFillColor(color)
        context.fill(rect)
        return context.makeImage() ?? image
    }
}

/// Pre-rendered glyphs for "0"–"9", "%" and "–" in the status item font.
@MainActor
final class GlyphAtlas {
    /// Scale of the rendered images: status items are drawn @2x.
    private static let scale: CGFloat = 2

    let digitWidth: CGFloat
    let percentWidth: CGFloat
    let lineHeight: CGFloat
    private var masks: [Character: CGImage] = [:]
    private(set) var tinted: [Character: CGImage] = [:]

    init(font: NSFont) {
        let measure = { (text: String) -> CGFloat in
            ceil(NSAttributedString(string: text, attributes: [.font: font]).size().width)
        }
        digitWidth = (0...9).map { measure(String($0)) }.max() ?? 8
        percentWidth = measure("%")
        lineHeight = ceil(font.ascender - font.descender)
        for character in "0123456789%–" {
            let width = character == "%" ? percentWidth : digitWidth
            masks[character] = Self.render(String(character), font: font, width: width, height: lineHeight)
        }
        retint(NSColor.white.cgColor)
    }

    func retint(_ color: CGColor) {
        tinted = masks.mapValues { StatusContentView.tinted($0, with: color) }
    }

    private static func render(_ text: String, font: NSFont, width: CGFloat, height: CGFloat) -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: Int(width * scale), height: Int(height * scale), bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        let graphics = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        let attributed = NSAttributedString(
            string: text, attributes: [.font: font, .foregroundColor: NSColor.black])
        // Centre the glyph in its cell (monospaced digits are already the cell width).
        let size = attributed.size()
        attributed.draw(at: NSPoint(x: (width - size.width) / 2, y: -font.descender))
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }
}
