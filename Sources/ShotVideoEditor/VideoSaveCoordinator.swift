import Foundation
import ShotCore

/// Exports the model's edit into a temporary file named after the recording.
/// Moving it to its final place is up to the caller.
@MainActor
final class VideoSaveCoordinator {
    private var task: Task<URL, Error>?

    var isRunning: Bool { task != nil }

    /// Runs the export; progress lands in `model.phase`. Returns the exported file,
    /// or the untouched recording when there is nothing to change.
    func save(_ model: VideoEditorModel) async throws -> RecordingResult {
        model.pausePlayback()
        if model.isUnedited { return model.recording }
        model.setPhase(.exporting(progress: 0))
        let temporary = try Self.temporaryURL(for: model.sourceURL, format: model.format)
        let request = model.makeExportRequest(outputURL: temporary)
        let format = model.format
        let progress: @Sendable (Double) -> Void = { [weak model] value in
            Task { @MainActor in
                guard let model, model.isExporting else { return }
                model.setPhase(.exporting(progress: min(max(value, 0), 1)))
            }
        }
        let task = Task.detached(priority: .userInitiated) { () throws -> URL in
            switch format {
            case .mp4: try await MP4Exporter.export(request, progress: progress)
            case .gif: try await GIFExporter.export(request, progress: progress)
            }
            return temporary
        }
        self.task = task
        defer { self.task = nil }
        do {
            let exported = try await task.value
            model.setPhase(.ready)
            return model.makeResult(fileURL: exported)
        } catch {
            try? FileManager.default.removeItem(at: temporary.deletingLastPathComponent())
            model.setPhase(.ready)
            throw error
        }
    }

    func cancel() {
        task?.cancel()
    }

    /// `<temp>/VideoEdits/<uuid>/<recording name>.<ext>`: the unique folder keeps the name intact.
    private static func temporaryURL(for source: URL, format: VideoOutputFormat) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScreenShotForMac", isDirectory: true)
            .appendingPathComponent("VideoEdits", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = source.deletingPathExtension().lastPathComponent
        return folder.appendingPathComponent("\(name).\(format.fileExtension)")
    }
}
