#if DEBUG
import AppKit
import ZoomiesCore

@MainActor
enum DemoCapture {
    static func run(_ controller: StatusItemController) {
        guard DemoMode.isEnabled, let mode = DemoMode.option("--capture"), let output = DemoMode.option("--out")
        else { return }
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = DemoMode.option("--name") ?? mode
        switch mode {
        case "menu":
            captureMenu(controller, to: directory.appending(path: "\(name).png"))
        case "closeup":
            finish { writePNG(DemoRendering.closeup(), to: directory.appending(path: "\(name).png")) }
        case "statusitem":
            reportStatusItem(controller, to: directory.appending(path: "\(name).txt"))
        case "gif":
            finish { writeGIFFrames(to: directory.appending(path: name, directoryHint: .isDirectory)) }
        default:
            FileHandle.standardError.write(Data("unknown capture mode \(mode)\n".utf8))
            exit(2)
        }
    }

    private static func reportStatusItem(_ controller: StatusItemController, to url: URL) {
        let hold = Double(DemoMode.option("--hold") ?? "12") ?? 12
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            MainActor.assumeIsolated {
                guard let window = controller.demoButton?.window, let screen = window.screen ?? NSScreen.main else {
                    exit(1)
                }
                let frame = window.frame
                let top = max(screen.frame.maxY - frame.maxY, 0)
                let text = "\(Int(frame.minX)),\(Int(top)),\(Int(frame.width)),\(Int(frame.height))"
                try? text.write(to: url, atomically: true, encoding: .utf8)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2 + hold) { exit(0) }
    }

    private static func finish(_ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated {
                work()
                exit(0)
            }
        }
    }

    private static func captureMenu(_ controller: StatusItemController, to url: URL) {
        controller.demoMenu.appearance = DemoMode.appearance
        let timer = Timer(timeInterval: 6, repeats: false) { _ in
            MainActor.assumeIsolated {
                writePNG(menuImage(), to: url)
                controller.demoMenu.cancelTracking()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            MainActor.assumeIsolated { controller.demoButton?.performClick(nil) }
        }
    }

    private static func menuImage() -> CGImage? {
        let windows = NSApp.windows.filter { $0.isVisible && ($0.contentView?.bounds.width ?? 0) > 300 }
        guard let window = windows.max(by: { $0.frame.height < $1.frame.height }), let view = window.contentView,
            let representation = view.bitmapImageRepForCachingDisplay(in: view.bounds)
        else { return nil }
        view.cacheDisplay(in: view.bounds, to: representation)
        guard let image = representation.cgImage else { return nil }
        return DemoRendering.framedMenu(image, scale: CGFloat(image.width) / view.bounds.width)
    }

    private static func writeGIFFrames(to directory: URL) {
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (index, frame) in DemoRendering.gifFrames().enumerated() {
            writePNG(frame, to: directory.appending(path: String(format: "frame_%04d.png", index)))
        }
    }

    static func writePNG(_ image: CGImage?, to url: URL) {
        guard let image, let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else {
            FileHandle.standardError.write(Data("cannot render \(url.lastPathComponent)\n".utf8))
            exit(1)
        }
        do {
            try data.write(to: url)
        } catch {
            FileHandle.standardError.write(Data("cannot write \(url.path)\n".utf8))
            exit(1)
        }
    }
}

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
