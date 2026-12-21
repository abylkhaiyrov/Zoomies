// Renders art/runners/<id>/frame_N.svg into 1 px = 1 SVG unit PNGs (height 36 px).
// Usage: swift scripts/render-runners.swift <art-dir> <output-dir>
import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: render-runners.swift <art-dir> <output-dir>\n".utf8))
    exit(2)
}
let artRoot = URL(fileURLWithPath: arguments[1])
let outRoot = URL(fileURLWithPath: arguments[2])
let fileManager = FileManager.default

func render(svg: URL, to destination: URL) throws {
    guard let image = NSImage(contentsOf: svg), image.size.width > 0 else {
        throw NSError(domain: "render", code: 1, userInfo: [NSLocalizedDescriptionKey: "cannot load \(svg.path)"])
    }
    let width = Int(image.size.width.rounded())
    let height = Int(image.size.height.rounded())
    guard
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0),
        let context = NSGraphicsContext(bitmapImageRep: rep)
    else { throw NSError(domain: "render", code: 2) }
    rep.size = NSSize(width: Double(width) / 2, height: Double(height) / 2)  // 144 dpi: @2x
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    NSColor.clear.set()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "render", code: 3)
    }
    try png.write(to: destination)
}

do {
    let runners = try fileManager.contentsOfDirectory(atPath: artRoot.path).sorted()
    for runner in runners {
        let source = artRoot.appendingPathComponent(runner)
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: source.path, isDirectory: &isDirectory), isDirectory.boolValue
        else { continue }
        let destination = outRoot.appendingPathComponent(runner)
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
        for name in try fileManager.contentsOfDirectory(atPath: source.path).sorted() {
            let file = source.appendingPathComponent(name)
            if name.hasSuffix(".svg") {
                let target = destination.appendingPathComponent(name.replacingOccurrences(of: ".svg", with: ".png"))
                try render(svg: file, to: target)
            } else if name == "manifest.json" {
                let target = destination.appendingPathComponent(name)
                try? fileManager.removeItem(at: target)
                try fileManager.copyItem(at: file, to: target)
            }
        }
        print("rendered \(runner)")
    }
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
