#if DEBUG
import AppKit
import ZoomiesCore

@MainActor
enum DemoRendering {
    private static let barHeight: CGFloat = 24
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)

    private static var tint: CGColor {
        (DemoMode.isDark ? NSColor(white: 1, alpha: 0.90) : NSColor(white: 0, alpha: 0.85)).cgColor
    }

    private static var barColor: NSColor {
        DemoMode.isDark ? NSColor(white: 0.12, alpha: 1) : NSColor(white: 0.93, alpha: 1)
    }

    private static var artRoot: URL {
        let path = DemoMode.option("--art") ?? FileManager.default.currentDirectoryPath + "/Zoomies/Resources/Runners"
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    private static func bitmap(width: CGFloat, height: CGFloat, scale: CGFloat, draw: (CGContext) -> Void) -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: Int((width * scale).rounded()), height: Int((height * scale).rounded()),
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        draw(context)
        return context.makeImage()
    }

    private static func runnerFrame(_ runner: String, index: Int, scale: CGFloat) -> (image: CGImage, width: CGFloat)? {
        let url = artRoot.appending(path: "\(runner)/frame_\(index).png")
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let png = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        let width = CGFloat(png.width) / 2
        let height = CGFloat(png.height) / 2
        guard
            let raw = bitmap(
                width: width, height: height, scale: scale,
                draw: { context in
                    context.interpolationQuality = .none
                    context.draw(png, in: CGRect(x: 0, y: 0, width: width, height: height))
                })
        else { return nil }
        return (StatusContentView.tinted(raw, with: tint), width)
    }

    private static func textSize() -> (digit: CGFloat, percent: CGFloat, height: CGFloat) {
        let measure = { (text: String) in ceil(NSAttributedString(string: text, attributes: [.font: font]).size().width)
        }
        return (measure("0"), measure("%"), ceil(font.ascender - font.descender))
    }

    private static func drawSegment(
        _ context: CGContext, runner: String, frame: Int, percent: Int, x: CGFloat, scale: CGFloat
    ) -> CGFloat {
        guard let icon = runnerFrame(runner, index: frame, scale: scale) else { return 0 }
        let metrics = textSize()
        let textWidth = metrics.digit * 3 + metrics.percent
        let padding = StatusContentView.padding
        let gap = StatusContentView.gap
        context.draw(
            icon.image,
            in: CGRect(
                x: x + padding, y: ((barHeight - StatusContentView.iconHeight) / 2).rounded(), width: icon.width,
                height: StatusContentView.iconHeight))
        let text = NSAttributedString(
            string: "\(percent)%",
            attributes: [.font: font, .foregroundColor: NSColor(cgColor: tint) ?? NSColor.white])
        let graphics = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        let textX = x + padding + icon.width + gap + textWidth - text.size().width
        text.draw(at: NSPoint(x: textX, y: ((barHeight - metrics.height) / 2).rounded() - font.descender))
        NSGraphicsContext.restoreGraphicsState()
        return padding * 2 + icon.width + gap + textWidth
    }

    private static func segmentWidth(_ runner: String) -> CGFloat {
        let metrics = textSize()
        let icon = runnerFrame(runner, index: 0, scale: 1)?.width ?? 26
        return StatusContentView.padding * 2 + icon + StatusContentView.gap + metrics.digit * 3 + metrics.percent
    }

    static func closeup() -> CGImage? {
        let scale: CGFloat = 6
        let margin: CGFloat = 12
        let spacing: CGFloat = 20
        let segments: [(runner: String, frame: Int, percent: Int)] = [("cat", 2, 18), ("dog", 4, 47), ("horse", 6, 83)]
        let widths = segments.map { segmentWidth($0.runner) }
        let width = margin * 2 + widths.reduce(0, +) + CGFloat(segments.count - 1) * spacing
        return bitmap(width: width, height: barHeight + margin * 2, scale: scale) { context in
            context.setFillColor(barColor.cgColor)
            context.addPath(
                CGPath(
                    roundedRect: CGRect(x: 0, y: 0, width: width, height: barHeight + margin * 2), cornerWidth: 10,
                    cornerHeight: 10, transform: nil))
            context.fillPath()
            context.translateBy(x: 0, y: margin)
            var x = margin
            for (index, segment) in segments.enumerated() {
                _ = drawSegment(
                    context, runner: segment.runner, frame: segment.frame, percent: segment.percent, x: x, scale: scale)
                x += widths[index] + spacing
            }
        }
    }

    static func gifFrames() -> [CGImage] {
        let runner = DemoMode.option("--runner") ?? "cat"
        let scale: CGFloat = 5
        let width: CGFloat = 96
        let step = 0.04
        let rise = 3.0
        let hold = 0.4
        let total = Int((rise * 2 + hold) / step)
        let range = SpeedRange()
        let frameCount = (0..<64).prefix { runnerFrameExists(runner, $0) }.count
        var playback = RunnerPlayback(mode: .running)
        var frames: [CGImage] = []
        for number in 0..<total {
            let time = Double(number) * step
            let progress: Double
            if time < rise {
                progress = time / rise
            } else if time < rise + hold {
                progress = 1
            } else {
                progress = 1 - (time - rise - hold) / rise
            }
            let load = 0.05 + 0.95 * (0.5 - 0.5 * cos(Double.pi * min(max(progress, 0), 1)))
            playback.advance(by: step, load: load, range: range, speedFactor: 1, hasIdleFrames: false)
            let index = playback.runFrame(count: frameCount)
            let percent = Int((load * 100).rounded())
            let image = bitmap(width: width, height: 30, scale: scale) { context in
                context.setFillColor(barColor.cgColor)
                context.fill(CGRect(x: 0, y: 0, width: width, height: 30))
                context.translateBy(x: 0, y: 3)
                let content = segmentWidth(runner)
                _ = drawSegment(
                    context, runner: runner, frame: index, percent: percent, x: ((width - content) / 2).rounded(),
                    scale: scale)
            }
            if let image { frames.append(image) }
        }
        return frames
    }

    private static func runnerFrameExists(_ runner: String, _ index: Int) -> Bool {
        FileManager.default.fileExists(atPath: artRoot.appending(path: "\(runner)/frame_\(index).png").path)
    }

    static func framedMenu(_ image: CGImage, scale: CGFloat) -> CGImage? {
        let margin = 28 * scale
        let width = CGFloat(image.width) + margin * 2
        let height = CGFloat(image.height) + margin * 2
        let rect = CGRect(x: margin, y: margin, width: CGFloat(image.width), height: CGFloat(image.height))
        let path = CGPath(roundedRect: rect, cornerWidth: 10 * scale, cornerHeight: 10 * scale, transform: nil)
        let background = DemoMode.isDark ? NSColor(white: 0.17, alpha: 1) : NSColor(white: 0.965, alpha: 1)
        return bitmap(width: width, height: height, scale: 1) { context in
            context.setShadow(
                offset: CGSize(width: 0, height: -6 * scale), blur: 18 * scale,
                color: NSColor(white: 0, alpha: 0.35).cgColor)
            context.setFillColor(background.cgColor)
            context.addPath(path)
            context.fillPath()
            context.setShadow(offset: .zero, blur: 0, color: nil)
            context.saveGState()
            context.addPath(path)
            context.clip()
            context.draw(image, in: rect)
            context.restoreGState()
            context.setStrokeColor(NSColor(white: DemoMode.isDark ? 1 : 0, alpha: 0.14).cgColor)
            context.setLineWidth(scale)
            context.addPath(path)
            context.strokePath()
        }
    }
}
#endif
