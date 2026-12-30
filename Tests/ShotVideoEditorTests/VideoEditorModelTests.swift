import AVFoundation
import Foundation
import ShotCore
@testable import ShotVideoEditor
import Testing

@Suite("Video editing", .serialized)
@MainActor
struct VideoEditorModelTests {
    private static let size = CGSize(width: 64, height: 48)

    @Test("Split, delete, undo and export")
    func editAndExport() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("Recording.mp4")
        try await Self.writeMovie(to: source, seconds: 4)
        let recording = RecordingResult(fileURL: source, format: .mp4, duration: 4, pixelSize: Self.size)
        let model = VideoEditorModel(recording: recording)
        await model.load()
        defer { model.tearDown() }

        #expect(model.phase == .ready)
        let untouched = try await VideoSaveCoordinator().save(model)
        #expect(untouched.fileURL == source)

        model.scrub(to: 1)
        model.split()
        model.scrub(to: 3)
        model.split()
        model.scrub(to: 2)
        #expect(model.selectedIndex == 1)
        model.deleteSelection()
        #expect(abs(model.editedDuration - 2) < 0.05)
        #expect(!model.isUnedited)

        let edited = try await VideoSaveCoordinator().save(model)
        defer { try? FileManager.default.removeItem(at: edited.fileURL.deletingLastPathComponent()) }
        #expect(edited.fileURL.lastPathComponent == "Recording.mp4")
        let seconds = try await AVURLAsset(url: edited.fileURL).load(.duration).seconds
        #expect(abs(seconds - 2) < 0.15)
        #expect(FileManager.default.fileExists(atPath: source.path))

        for _ in 0..<3 { model.undo() }
        #expect(model.isUnedited)
        #expect(!model.canUndo)
    }

    private static func writeMovie(to url: URL, seconds: Int) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        var created: CVPixelBuffer?
        CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA, nil, &created)
        let buffer = try #require(created)
        for frame in 0..<(seconds * 10) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds), timescale: 1))
        nonisolated(unsafe) let finishing = writer
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            finishing.finishWriting { continuation.resume() }
        }
        #expect(writer.status == .completed)
    }
}
