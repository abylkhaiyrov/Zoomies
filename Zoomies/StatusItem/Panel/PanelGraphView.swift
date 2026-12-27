import AppKit
import ZoomiesCore

@MainActor
final class PanelGraphView: NSView {
    var graph: PanelGraph = .none {
        didSet {
            if graph != oldValue { needsDisplay = true }
        }
    }

    var highlighted = false {
        didSet {
            if highlighted != oldValue { needsDisplay = true }
        }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        switch graph {
        case .none:
            break
        case .usage(let fraction, let tint):
            drawBar(fraction: fraction, color: foreground(tint))
        case .processor(let points, let tint):
            drawHistory(points, color: foreground(tint), showsGrid: true)
        case .download(let points):
            drawHistory(points, color: foreground(.accent), showsGrid: false)
        }
    }

    private func foreground(_ tint: PanelTint) -> NSColor {
        highlighted ? .selectedMenuItemTextColor : tint.color
    }

    private func drawBar(fraction: Double, color: NSColor) {
        let radius = bounds.height / 2
        let track = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        let background = highlighted ? NSColor.selectedMenuItemTextColor : NSColor.labelColor
        background.withAlphaComponent(highlighted ? 0.35 : 0.12).setFill()
        track.fill()

        let width = bounds.width * FrameTiming.clampUnit(fraction)
        guard width > 0 else { return }
        let fill = NSRect(x: 0, y: 0, width: width, height: bounds.height)
        color.setFill()
        NSBezierPath(roundedRect: fill, xRadius: min(radius, width / 2), yRadius: radius).fill()
    }

    private func drawHistory(_ points: [LoadHistory.Point], color: NSColor, showsGrid: Bool) {
        let radius: CGFloat = showsGrid ? 3 : 2
        let area = bounds.insetBy(dx: radius, dy: radius)
        guard area.width > 0, area.height > 0 else { return }
        if showsGrid {
            drawGrid(in: area)
        }
        guard let first = points.first else { return }

        func position(_ point: LoadHistory.Point) -> NSPoint {
            let age = FrameTiming.clampUnit(point.age / LoadHistory.window)
            return NSPoint(
                x: area.maxX - area.width * age,
                y: area.maxY - area.height * FrameTiming.clampUnit(point.value))
        }

        let line = NSBezierPath()
        let start = position(first)
        line.move(to: start)
        for point in points.dropFirst() {
            line.line(to: position(point))
        }
        let end = line.currentPoint
        let areaFill = NSBezierPath()
        areaFill.append(line)
        areaFill.line(to: NSPoint(x: end.x, y: area.maxY))
        areaFill.line(to: NSPoint(x: start.x, y: area.maxY))
        areaFill.close()
        let gradient = NSGradient(
            starting: color.withAlphaComponent(0.28), ending: color.withAlphaComponent(0.03))
        gradient?.draw(in: areaFill, angle: 90)

        color.setStroke()
        line.lineWidth = showsGrid ? 1.8 : 1.5
        line.lineJoinStyle = .round
        line.stroke()
        color.setFill()
        let dot = NSRect(x: end.x - radius, y: end.y - radius, width: radius * 2, height: radius * 2)
        NSBezierPath(ovalIn: dot).fill()
    }

    private func drawGrid(in area: NSRect) {
        let grid = NSBezierPath()
        for y in [area.minY, area.midY, area.maxY] {
            grid.move(to: NSPoint(x: area.minX, y: y))
            grid.line(to: NSPoint(x: area.maxX, y: y))
        }
        let color = highlighted ? NSColor.selectedMenuItemTextColor : NSColor.labelColor
        color.withAlphaComponent(highlighted ? 0.3 : 0.12).setStroke()
        grid.lineWidth = 0.75
        grid.stroke()
    }
}
