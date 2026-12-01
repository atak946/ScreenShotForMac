import AppKit

/// Draws quick marks, both live on the selection overlay and burned into the captured image.
@MainActor
enum QuickMarkRenderer {
    static let lineWidth: CGFloat = 3
    static let font = NSFont.systemFont(ofSize: 20, weight: .semibold)

    static func textAttributes(color: NSColor) -> [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: color]
    }

    /// Draws `marks` (global AppKit points) into the current graphics context.
    static func draw(_ marks: [QuickMark]) {
        guard !marks.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = CGSize(width: 0, height: -1)
        shadow.set()
        marks.forEach(draw)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Returns `image` (the crop of `globalRect` out of a display snapshot) with `marks` drawn on top.
    static func render(
        _ marks: [QuickMark],
        onto image: CGImage,
        globalRect: CGRect,
        displayFrame: CGRect,
        scale: CGFloat
    ) -> CGImage? {
        guard !marks.isEmpty else { return image }
        let space = image.colorSpace.flatMap { $0.supportsOutput ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: 0, space: space, bitmapInfo: bitmapInfo
        ) else { return nil }
        let height = CGFloat(image.height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(image.width), height: height))

        // Same pixel rect `CoordinateSpace.crop` used, so marks land exactly where they were drawn.
        let pixel = CoordinateSpace.pixelRect(forGlobalRect: globalRect, displayFrame: displayFrame, pixelScale: scale)
        let pixelOrigin = CGPoint(x: max(pixel.minX, 0), y: max(pixel.minY, 0))
        context.translateBy(
            x: -displayFrame.minX * scale - pixelOrigin.x,
            y: height + pixelOrigin.y - displayFrame.maxY * scale
        )
        context.scaleBy(x: scale, y: scale)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        draw(marks)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    // MARK: - Private

    private static func draw(_ mark: QuickMark) {
        mark.color.set()
        switch mark.shape {
        case let .rectangle(rect):
            stroke(NSBezierPath(rect: rect))
        case let .ellipse(rect):
            stroke(NSBezierPath(ovalIn: rect))
        case let .arrow(from, to):
            drawArrow(from: from, to: to)
        case let .pen(points):
            guard let first = points.first else { return }
            let path = NSBezierPath()
            path.move(to: first)
            points.dropFirst().forEach(path.line(to:))
            stroke(path)
        case let .text(string, origin):
            let text = NSAttributedString(string: string, attributes: textAttributes(color: mark.color))
            let size = text.size()
            text.draw(
                with: CGRect(x: origin.x, y: origin.y - size.height, width: size.width, height: size.height),
                options: [.usesLineFragmentOrigin]
            )
        }
    }

    private static func stroke(_ path: NSBezierPath) {
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    /// Straight shaft with a filled triangular head at `to`.
    private static func drawArrow(from: CGPoint, to: CGPoint) {
        let dx = to.x - from.x
        let dy = to.y - from.y
        let length = hypot(dx, dy)
        guard length > 1 else { return }
        let ux = dx / length
        let uy = dy / length
        let headLength = min(lineWidth * 5, length * 0.6)
        let halfWidth = headLength * 0.5
        let base = CGPoint(x: to.x - ux * headLength, y: to.y - uy * headLength)

        let shaft = NSBezierPath()
        shaft.move(to: from)
        shaft.line(to: CGPoint(x: base.x + ux, y: base.y + uy))
        stroke(shaft)

        let head = NSBezierPath()
        head.move(to: to)
        head.line(to: CGPoint(x: base.x - uy * halfWidth, y: base.y + ux * halfWidth))
        head.line(to: CGPoint(x: base.x + uy * halfWidth, y: base.y - ux * halfWidth))
        head.close()
        head.lineJoinStyle = .round
        head.lineWidth = 1
        head.fill()
        head.stroke()
    }
}
