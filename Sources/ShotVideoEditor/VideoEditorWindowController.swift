import AppKit
import ShotCore
import SwiftUI

/// One video-editor window: hosts `VideoEditorView`, runs the save / discard flow.
@MainActor
final class VideoEditorWindowController: NSObject, NSWindowDelegate {
    private static let defaultSize = CGSize(width: 980, height: 660)

    let recording: RecordingResult
    private let model: VideoEditorModel
    private let saver = VideoSaveCoordinator()
    private let onSave: @MainActor (RecordingResult) throws -> Void
    private let onClose: @MainActor (VideoEditorWindowController) -> Void
    private var window: NSWindow?
    private var errorMessage: String? {
        didSet { renderErrorBinding() }
    }

    private var hostingView: NSHostingView<VideoEditorView>?

    init(
        recording: RecordingResult,
        onSave: @escaping @MainActor (RecordingResult) throws -> Void,
        onClose: @escaping @MainActor (VideoEditorWindowController) -> Void
    ) {
        self.recording = recording
        model = VideoEditorModel(recording: recording)
        self.onSave = onSave
        self.onClose = onClose
        super.init()
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        WindowActivation.present(window)
    }

    // MARK: - Window

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = recording.fileURL.lastPathComponent
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = false
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.minSize = VideoEditorView.minimumSize
        window.delegate = self
        let hosting = NSHostingView(rootView: makeRootView())
        hostingView = hosting
        window.contentView = hosting
        window.center()
        window.setFrameAutosaveName("VideoEditorWindow")
        return window
    }

    private func makeRootView() -> VideoEditorView {
        VideoEditorView(
            model: model,
            actions: VideoEditorActions(
                save: { [weak self] in self?.save() },
                cancelExport: { [weak self] in self?.saver.cancel() },
                close: { [weak self] in self?.window?.performClose(nil) }
            ),
            errorMessage: Binding(
                get: { [weak self] in self?.errorMessage },
                set: { [weak self] in self?.errorMessage = $0 }
            )
        )
    }

    private func renderErrorBinding() {
        hostingView?.rootView = makeRootView()
    }

    /// The recording exists only as a draft, so closing asks what to do with it.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if saver.isRunning {
            saver.cancel()
            return false
        }
        guard sender.attachedSheet == nil else { return false }
        let alert = NSAlert()
        alert.messageText = String(localized: "Save this recording?", bundle: .module)
        alert.informativeText = String(localized: "If you discard it, the recording is deleted.", bundle: .module)
        alert.addButton(withTitle: String(localized: "Save", bundle: .module))
        alert.addButton(withTitle: String(localized: "Cancel", bundle: .module))
        alert.addButton(withTitle: String(localized: "Discard", bundle: .module)).hasDestructiveAction = true
        alert.beginSheetModal(for: sender) { [weak self] response in
            switch response {
            case .alertFirstButtonReturn: self?.save()
            case .alertThirdButtonReturn: self?.discard()
            default: break
            }
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        saver.cancel()
        model.tearDown()
        onClose(self)
    }

    // MARK: - Save

    private func save() {
        guard !saver.isRunning, !model.isExporting else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await saver.save(model)
                try onSave(result)
                if result.fileURL != recording.fileURL { deleteDraft() }
                window?.close()
            } catch is CancellationError {
                Log.videoEditor.info("Video export cancelled")
            } catch {
                Log.videoEditor.error("Video export failed: \(error.localizedDescription, privacy: .public)")
                errorMessage = error.localizedDescription
            }
        }
    }

    private func discard() {
        deleteDraft()
        Log.videoEditor.info("Recording discarded in the editor")
        window?.close()
    }

    private func deleteDraft() {
        do {
            try FileManager.default.removeItem(at: recording.fileURL)
        } catch {
            Log.videoEditor.error("Draft could not be deleted: \(error.localizedDescription, privacy: .public)")
        }
    }
}
