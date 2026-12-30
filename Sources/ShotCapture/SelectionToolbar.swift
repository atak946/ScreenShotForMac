import AppKit
import ShotCore

/// Glass capsule shown next to an editable selection: its size, a cancel button and the
/// accent Capture pill. Every control accepts the first click.
@MainActor
final class SelectionToolbar: NSView {
    private static let height: CGFloat = 40
    private static let pillHeight: CGFloat = 28
    private static let chevronWidth: CGFloat = 16

    var onCapture: (() -> Void)?
    var onCancel: (() -> Void)?
    var onQuickAction: ((CaptureQuickAction) -> Void)?
    var onToolSelected: ((QuickMarkupTool) -> Void)?
    var onCycleColor: (() -> Void)?
    var onUndo: (() -> Void)?

    private let surface = GlassSurfaceView(cornerRadius: height / 2, forceDark: true)
    private let sizeLabel = NSTextField(labelWithString: "")
    private var toolButtons: [IconButton] = []
    private var colorButton: IconButton?
    private var undoButton: IconButton?
    private var markupViews: [NSView] = []

    init() {
        super.init(frame: .zero)
        sizeLabel.font = DS.Font.numeric
        sizeLabel.textColor = .labelColor
        let markup = makeMarkupControls()

        let cancel = IconButton(
            symbol: "xmark",
            tooltip: String(localized: "Cancel (Esc)", bundle: .module),
            target: self,
            action: #selector(cancelClicked)
        )
        let capture = AccentPillButton(
            title: String(localized: "Capture ↩", bundle: .module),
            height: Self.pillHeight,
            target: self,
            action: #selector(captureClicked)
        )
        capture.toolTip = String(localized: "Capture the selection (Return)", bundle: .module)
        let copy = IconButton(
            symbol: "doc.on.doc",
            tooltip: String(localized: "Copy to Clipboard (⌘C)", bundle: .module),
            target: self,
            action: #selector(copyClicked)
        )
        let save = IconButton(
            symbol: "square.and.arrow.down",
            tooltip: String(localized: "Save to File (⌘S)", bundle: .module),
            target: self,
            action: #selector(saveClicked)
        )
        let saveOptions = IconButton(
            symbol: "chevron.down",
            tooltip: String(localized: "More Save Options", bundle: .module),
            width: Self.chevronWidth,
            pointSize: 9,
            target: self,
            action: #selector(saveOptionsClicked(_:))
        )
        let view = IconButton(
            symbol: "photo",
            tooltip: String(localized: "Open in Image Viewer (⌘O)", bundle: .module),
            target: self,
            action: #selector(viewClicked)
        )

        let stack = NSStackView(views: [sizeLabel] + markup + [cancel, copy, save, saveOptions, view, capture])
        stack.orientation = .horizontal
        stack.spacing = DS.Space.xs
        stack.setCustomSpacing(DS.Space.s, after: sizeLabel)
        stack.setCustomSpacing(0, after: save)
        markupViews = markup
        stack.edgeInsets = NSEdgeInsets(top: 0, left: DS.Space.m + DS.Space.xxs, bottom: 0, right: DS.Space.s - DS.Space.xxs)
        stack.translatesAutoresizingMaskIntoConstraints = false
        surface.translatesAutoresizingMaskIntoConstraints = false
        addSubview(surface)
        surface.contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            surface.leadingAnchor.constraint(equalTo: leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: trailingAnchor),
            surface.topAnchor.constraint(equalTo: topAnchor),
            surface.bottomAnchor.constraint(equalTo: bottomAnchor),
            surface.heightAnchor.constraint(equalToConstant: Self.height),
            stack.leadingAnchor.constraint(equalTo: surface.contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: surface.contentView.trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: surface.contentView.centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    func setSize(_ size: CGSize) {
        sizeLabel.stringValue = "\(Int(size.width.rounded())) × \(Int(size.height.rounded()))"
    }

    /// Shows or hides the drawing tools and reflects the active tool, color and undo state.
    func setMarkup(enabled: Bool, tool: QuickMarkupTool?, color: NSColor, canUndo: Bool) {
        markupViews.forEach { $0.isHidden = !enabled }
        for (index, button) in toolButtons.enumerated() {
            button.isSelectedState = tool?.rawValue == index
        }
        colorButton?.tint = color
        undoButton?.isEnabled = canUndo
        undoButton?.alphaValue = canUndo ? 1 : 0.35
    }

    private func makeMarkupControls() -> [NSView] {
        toolButtons = QuickMarkupTool.allCases.map { tool in
            let button = IconButton(symbol: tool.symbol, tooltip: tool.tooltip, target: self, action: #selector(toolClicked(_:)))
            button.tag = tool.rawValue
            return button
        }
        let color = IconButton(
            symbol: "circle.fill",
            tooltip: String(localized: "Change Color", bundle: .module),
            target: self,
            action: #selector(colorClicked)
        )
        let undo = IconButton(
            symbol: "arrow.uturn.backward",
            tooltip: String(localized: "Undo (⌘Z)", bundle: .module),
            target: self,
            action: #selector(undoClicked)
        )
        colorButton = color
        undoButton = undo
        return [Self.separator()] + toolButtons + [color, undo, Self.separator()]
    }

    private static func separator() -> NSView {
        let line = NSBox()
        line.boxType = .custom
        line.borderWidth = 0
        line.fillColor = NSColor.white.withAlphaComponent(0.18)
        line.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            line.widthAnchor.constraint(equalToConstant: 1),
            line.heightAnchor.constraint(equalToConstant: 18),
        ])
        return line
    }

    @objc
    private func toolClicked(_ sender: NSButton) {
        guard let tool = QuickMarkupTool(rawValue: sender.tag) else { return }
        onToolSelected?(tool)
    }

    @objc
    private func colorClicked() {
        onCycleColor?()
    }

    @objc
    private func undoClicked() {
        onUndo?()
    }

    @objc
    private func captureClicked() {
        onCapture?()
    }

    @objc
    private func copyClicked() {
        onQuickAction?(.copy)
    }

    @objc
    private func saveClicked() {
        onQuickAction?(.save)
    }

    /// Menu below the arrow next to Save.
    @objc
    private func saveOptionsClicked(_ sender: NSButton) {
        let menu = NSMenu()
        let item = menu.addItem(
            withTitle: String(localized: "Save As…", bundle: .module),
            action: #selector(saveAsClicked),
            keyEquivalent: "s"
        )
        item.keyEquivalentModifierMask = [.command, .shift]
        item.target = self
        menu.popUp(positioning: nil, at: CGPoint(x: 0, y: sender.bounds.maxY + DS.Space.xs), in: sender)
    }

    @objc
    private func saveAsClicked() {
        onQuickAction?(.saveAs)
    }

    @objc
    private func viewClicked() {
        onQuickAction?(.openInViewer)
    }

    @objc
    private func cancelClicked() {
        onCancel?()
    }
}

extension QuickMarkupTool {
    fileprivate var symbol: String {
        switch self {
        case .rectangle: "rectangle"
        case .ellipse: "circle"
        case .arrow: "arrow.up.right"
        case .pen: "scribble"
        case .text: "textformat"
        }
    }

    fileprivate var tooltip: String {
        switch self {
        case .rectangle: String(localized: "Rectangle", bundle: .module)
        case .ellipse: String(localized: "Oval", bundle: .module)
        case .arrow: String(localized: "Arrow", bundle: .module)
        case .pen: String(localized: "Pen", bundle: .module)
        case .text: String(localized: "Text", bundle: .module)
        }
    }
}

/// Prominent accent capsule (AppKit counterpart of `PrimaryPillButtonStyle`).
@MainActor
private final class AccentPillButton: NSButton {
    private var trackingArea: NSTrackingArea?
    private var isHovering = false { didSet { updateFill() } }

    init(title: String, height: CGFloat, target: AnyObject, action: Selector) {
        super.init(frame: .zero)
        self.target = target
        self.action = action
        isBordered = false
        bezelStyle = .regularSquare
        wantsLayer = true
        layer?.cornerRadius = height / 2
        layer?.cornerCurve = .continuous
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.white,
        ])
        setAccessibilityLabel(title)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: height),
            widthAnchor.constraint(equalToConstant: ceil(attributedTitle.size().width) + DS.Space.m * 2),
        ])
        updateFill()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { isHovering = true }
    override func mouseExited(with event: NSEvent) { isHovering = false }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFill()
    }

    private func updateFill() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let accent = DS.Palette.accent
            let fill = isHovering ? (accent.highlight(withLevel: 0.12) ?? accent) : accent
            layer?.backgroundColor = fill.cgColor
        }
    }
}
