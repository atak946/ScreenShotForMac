import Foundation
import ShotCore

/// Opens editor windows for fresh MP4 recordings that are not saved yet.
///
/// The editor offers splitting, deleting and trimming pieces on a filmstrip, undo, play / pause
/// (Space), audio removal, speed (0.5× – 2×) and MP4 or GIF output. The recording stays a
/// temporary draft until the user saves or discards it.
@MainActor
public final class VideoEditorPresenter {
    private var controllers: [VideoEditorWindowController] = []

    public init() {}

    /// Recordings in open editors that were neither saved nor discarded.
    public var unsavedRecordings: [RecordingResult] {
        controllers.map(\.recording)
    }

    /// Opens the editor for `recording`. `onSave` moves the finished file to its final place;
    /// when it throws, the editor stays open and shows the error.
    public func open(_ recording: RecordingResult, onSave: @escaping @MainActor (RecordingResult) throws -> Void) {
        let controller = VideoEditorWindowController(
            recording: recording,
            onSave: onSave,
            onClose: { [weak self] closed in
                self?.controllers.removeAll { $0 === closed }
            }
        )
        controllers.append(controller)
        controller.show()
    }
}
