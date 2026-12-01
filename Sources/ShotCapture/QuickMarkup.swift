import AppKit

/// Drawing tools offered on the area selection toolbar.
enum QuickMarkupTool: Int, CaseIterable {
    case rectangle, ellipse, arrow, pen, text
}

/// One mark drawn over the frozen screen during area selection, in global AppKit points.
struct QuickMark {
    enum Shape {
        case rectangle(CGRect)
        case ellipse(CGRect)
        case arrow(from: CGPoint, to: CGPoint)
        case pen([CGPoint])
        /// `origin` is the top-left corner of the text.
        case text(String, origin: CGPoint)
    }

    var shape: Shape
    var color: NSColor
}

/// Marks, active tool and color of the area selection's quick markup. Marks live in global
/// coordinates, so moving or resizing the selection afterwards keeps them where they were drawn.
@MainActor
final class QuickMarkupSession {
    static let palette: [NSColor] = [
        NSColor(srgbRed: 1.0, green: 0.23, blue: 0.19, alpha: 1),
        NSColor(srgbRed: 1.0, green: 0.84, blue: 0.04, alpha: 1),
        NSColor(srgbRed: 0.20, green: 0.78, blue: 0.35, alpha: 1),
        NSColor(srgbRed: 0.0, green: 0.48, blue: 1.0, alpha: 1),
        NSColor.white,
        NSColor(srgbRed: 0.08, green: 0.08, blue: 0.08, alpha: 1),
    ]

    private static let minimumShapeSide: CGFloat = 2
    private static let minimumArrowLength: CGFloat = 6

    var tool: QuickMarkupTool?
    private(set) var marks: [QuickMark] = []
    private(set) var draft: QuickMark?
    private var colorIndex = 0
    private var anchor: CGPoint = .zero

    var color: NSColor { Self.palette[colorIndex] }
    var isEmpty: Bool { marks.isEmpty && draft == nil }
    var visibleMarks: [QuickMark] { draft.map { marks + [$0] } ?? marks }

    func cycleColor() {
        colorIndex = (colorIndex + 1) % Self.palette.count
    }

    /// Starts a shape at `point` with the active tool (text is added through `addText`).
    func begin(at point: CGPoint) {
        guard let tool, tool != .text else { return }
        anchor = point
        draft = QuickMark(shape: shape(for: tool, to: point, constrained: false), color: color)
    }

    /// Updates the shape being drawn. `constrained` (Shift) makes squares / circles and 45° arrows.
    func update(to point: CGPoint, constrained: Bool) {
        guard let tool, var mark = draft else { return }
        if case let .pen(points) = mark.shape {
            mark.shape = .pen(points + [point])
        } else {
            mark.shape = shape(for: tool, to: point, constrained: constrained)
        }
        draft = mark
    }

    func end() {
        defer { draft = nil }
        guard let draft, Self.isMeaningful(draft.shape) else { return }
        marks.append(draft)
    }

    func addText(_ string: String, at origin: CGPoint) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        marks.append(QuickMark(shape: .text(trimmed, origin: origin), color: color))
    }

    func undo() {
        draft = nil
        if !marks.isEmpty { marks.removeLast() }
    }

    // MARK: - Private

    private func shape(for tool: QuickMarkupTool, to point: CGPoint, constrained: Bool) -> QuickMark.Shape {
        switch tool {
        case .rectangle:
            return .rectangle(box(to: point, square: constrained))
        case .ellipse:
            return .ellipse(box(to: point, square: constrained))
        case .arrow:
            return .arrow(from: anchor, to: constrained ? snapped(point) : point)
        case .pen:
            return .pen([anchor, point])
        case .text:
            return .text("", origin: anchor)
        }
    }

    private func box(to point: CGPoint, square: Bool) -> CGRect {
        var dx = point.x - anchor.x
        var dy = point.y - anchor.y
        if square {
            let side = max(abs(dx), abs(dy))
            dx = dx < 0 ? -side : side
            dy = dy < 0 ? -side : side
        }
        return CGRect(corner: anchor, corner: CGPoint(x: anchor.x + dx, y: anchor.y + dy))
    }

    /// Snaps the arrow direction to the nearest multiple of 45°.
    private func snapped(_ point: CGPoint) -> CGPoint {
        let dx = point.x - anchor.x
        let dy = point.y - anchor.y
        let length = hypot(dx, dy)
        let step = CGFloat.pi / 4
        let angle = (atan2(dy, dx) / step).rounded() * step
        return CGPoint(x: anchor.x + cos(angle) * length, y: anchor.y + sin(angle) * length)
    }

    private static func isMeaningful(_ shape: QuickMark.Shape) -> Bool {
        switch shape {
        case let .rectangle(rect), let .ellipse(rect):
            return rect.width >= minimumShapeSide || rect.height >= minimumShapeSide
        case let .arrow(from, to):
            return hypot(to.x - from.x, to.y - from.y) >= minimumArrowLength
        case let .pen(points):
            return points.count >= 2
        case let .text(string, _):
            return !string.isEmpty
        }
    }
}
