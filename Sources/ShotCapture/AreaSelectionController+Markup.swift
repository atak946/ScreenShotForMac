import AppKit

/// Quick markup on an editable selection: pick a tool on the toolbar, then draw inside the
/// selection. Handles stay usable for resizing; double-click no longer confirms while a tool
/// is active (Return or the Capture button still do).
extension AreaSelectionController {
    // MARK: - Toolbar actions

    func selectTool(_ tool: QuickMarkupTool) {
        commitText()
        markup.tool = markup.tool == tool ? nil : tool
        refresh()
    }

    func cycleColor() {
        markup.cycleColor()
        refresh()
    }

    func undoMark() {
        if textEdit != nil {
            cancelText()
        } else {
            markup.undo()
        }
        refresh()
    }

    // MARK: - Input

    /// Handles a mouse down on the editing selection. Returns true when it was consumed.
    func markupMouseDown(at point: CGPoint, in rect: CGRect) -> Bool {
        // A click while typing only finishes the text.
        if textEdit != nil {
            commitText()
            return true
        }
        guard allowsMarkup else { return false }
        if SelectionGeometry.handle(at: point, in: rect) != nil { return false }
        guard let tool = markup.tool else {
            // Without a tool, a click outside would start a new selection and drop the marks.
            return !markup.isEmpty && !rect.contains(point)
        }
        guard rect.contains(point) else { return true }
        if tool == .text {
            beginText(at: point)
        } else {
            markup.begin(at: point)
            phase = .drawing
        }
        return true
    }

    /// Keys while marking up. nil lets the regular selection shortcuts handle the event.
    func markupKeyDown(_ event: NSEvent) -> Bool? {
        if textEdit != nil {
            switch event.keyCode {
            case KeyCode.escape:
                cancelText()
            case KeyCode.returnKey, KeyCode.keypadEnter:
                commitText()
            default:
                return false // typing goes to the inline text field
            }
            refresh()
            return true
        }
        let command = event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
        if event.keyCode == KeyCode.z, command, allowsMarkup {
            undoMark()
            return true
        }
        return nil
    }

    func markupCursor(at point: CGPoint, in rect: CGRect) -> NSCursor? {
        guard allowsMarkup else { return nil }
        if let tool = markup.tool {
            guard rect.contains(point) else { return .arrow }
            return tool == .text ? .iBeam : .crosshair
        }
        return !markup.isEmpty && !rect.contains(point) ? .arrow : nil
    }

    // MARK: - Text

    func beginText(at point: CGPoint) {
        guard let index = views.firstIndex(where: { $0.window?.frame.contains(point) == true }) else { return }
        textEdit = (origin: point, viewIndex: index)
        views[index].beginTextEditing(at: point, color: markup.color)
    }

    func commitText() {
        guard let edit = textEdit else { return }
        textEdit = nil
        if let text = views[edit.viewIndex].endTextEditing() {
            markup.addText(text, at: edit.origin)
        }
    }

    func cancelText() {
        guard let edit = textEdit else { return }
        textEdit = nil
        _ = views[edit.viewIndex].endTextEditing()
    }
}
