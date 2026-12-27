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
        case "settings":
            captureSettings(controller, to: directory.appending(path: "\(name).png"))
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

    private static func captureSettings(_ controller: StatusItemController, to url: URL) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            MainActor.assumeIsolated { controller.demoOpenSettings() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            MainActor.assumeIsolated {
                guard let window = NSApp.windows.first(where: { $0.isVisible && $0.styleMask.contains(.titled) }),
                    let view = window.contentView?.superview,
                    let representation = view.bitmapImageRepForCachingDisplay(in: view.bounds)
                else { exit(1) }
                view.cacheDisplay(in: view.bounds, to: representation)
                writePNG(representation.cgImage, to: url)
                exit(0)
            }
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
#endif
