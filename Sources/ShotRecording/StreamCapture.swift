@preconcurrency import CoreMedia
import Foundation
@preconcurrency import ScreenCaptureKit
import ShotCore

/// Owns the SCStream and forwards valid, retimed samples to a `SampleSink`.
///
/// Sample callbacks arrive on a private serial queue. `start` / `stop` / `pause` /
/// `resume` are called sequentially by the recording session, so the mutable
/// `stream` reference is never accessed concurrently.
final class StreamCapture: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.screenshotformac.recording.samples", qos: .userInteractive)
    private let sink: SampleSink
    private let retimer = SampleRetimer()
    private let onFailure: @Sendable (Error) -> Void
    private var stream: SCStream?
    /// Newest frame that arrived while paused. Only touched on `queue`.
    private var pausedFrame: CMSampleBuffer?

    init(sink: SampleSink, onFailure: @escaping @Sendable (Error) -> Void) {
        self.sink = sink
        self.onFailure = onFailure
    }

    func start(plan: CapturePlan) async throws {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw Self.mapError(error)
        }
        let filter = try CaptureFilterFactory.filter(for: plan, content: content)
        let config = CaptureFilterFactory.configuration(for: plan)
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        do {
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            if plan.capturesSystemAudio {
                try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
            }
            if plan.capturesMicrophone, #available(macOS 15.0, *) {
                try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue)
            }
            try await stream.startCaptureBridged()
        } catch {
            throw Self.mapError(error)
        }
        self.stream = stream
        Log.recording.info("Stream started at \(plan.outputWidth)x\(plan.outputHeight) @\(plan.framesPerSecond) fps")
    }

    /// Stops the stream and waits until every queued sample was delivered.
    /// Returns the stop time on the output timeline.
    func stop() async -> CMTime {
        let endTime = retimer.adjustedNow()
        if let stream {
            self.stream = nil
            do {
                try await stream.stopCaptureBridged()
            } catch {
                // Already stopped (e.g. after a stream error); nothing else to do.
                Log.recording.info("stopCapture reported: \(error.localizedDescription, privacy: .public)")
            }
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async { continuation.resume() }
        }
        return endTime
    }

    func pause() { retimer.pause() }

    /// Frames only arrive when the screen changes, so a change made during the pause is written
    /// now; otherwise the old picture would stay until the next change.
    func resume() {
        retimer.resume()
        queue.async { [self] in
            guard let frame = pausedFrame else { return }
            pausedFrame = nil
            let timing = CMSampleTimingInfo(
                duration: frame.duration, presentationTimeStamp: SampleRetimer.hostNow(), decodeTimeStamp: .invalid
            )
            guard let current = try? CMSampleBuffer(copying: frame, withNewTiming: [timing]),
                  let retimed = retimer.retime(current) else { return }
            sink.appendVideo(retimed)
        }
    }

    /// Applies a moved capture area to the running stream.
    func update(plan: CapturePlan) async {
        guard let stream else { return }
        do {
            try await stream.updateBridged(CaptureFilterFactory.configuration(for: plan))
        } catch {
            Log.recording.error("Capture area not updated: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sampleBuffer.isValid else { return }
        switch type {
        case .screen:
            guard Self.isCompleteFrame(sampleBuffer) else { return }
            pausedFrame = retimer.isPaused ? sampleBuffer : nil
            guard let retimed = retimer.retime(sampleBuffer) else { return }
            sink.appendVideo(retimed)
        case .audio:
            guard let retimed = retimer.retime(sampleBuffer) else { return }
            sink.appendAudio(retimed, source: .system)
        default:
            guard #available(macOS 15.0, *), type == .microphone,
                  let retimed = retimer.retime(sampleBuffer) else { return }
            sink.appendAudio(retimed, source: .microphone)
        }
    }

    // MARK: - SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        Log.recording.error("Stream stopped with error: \(error.localizedDescription, privacy: .public)")
        onFailure(error)
    }

    // MARK: - Helpers

    private static func isCompleteFrame(_ buffer: CMSampleBuffer) -> Bool {
        guard buffer.imageBuffer != nil,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
              as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: rawStatus) else { return false }
        return status == .complete
    }

    static func mapError(_ error: Error) -> Error {
        if error is CaptureError { return error }
        let nsError = error as NSError
        if nsError.domain == SCStreamErrorDomain, nsError.code == SCStreamError.Code.userDeclined.rawValue {
            return CaptureError.permissionDenied
        }
        return CaptureError.captureFailed(error.localizedDescription)
    }

    static func isUserStopped(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == SCStreamErrorDomain && nsError.code == SCStreamError.Code.userStopped.rawValue
    }
}

/// Hand-written bridges: the generated async versions of completion-handler methods without
/// a result can crash on macOS 15 when built with Xcode 26.
extension SCStream {
    fileprivate func startCaptureBridged() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            startCapture { continuation.resume(with: $0.map { .failure($0) } ?? .success(())) }
        }
    }

    fileprivate func updateBridged(_ configuration: SCStreamConfiguration) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            updateConfiguration(configuration) { continuation.resume(with: $0.map { .failure($0) } ?? .success(())) }
        }
    }

    fileprivate func stopCaptureBridged() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            stopCapture { continuation.resume(with: $0.map { .failure($0) } ?? .success(())) }
        }
    }
}
