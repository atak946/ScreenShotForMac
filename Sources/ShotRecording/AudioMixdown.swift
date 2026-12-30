@preconcurrency import AVFoundation
import ShotCore

/// Mixes the system-audio and microphone tracks of a finished recording into one track.
/// Many players and browsers only play the first audio track, which would hide the microphone.
enum AudioMixdown {
    /// One reader output feeding one writer input.
    private struct Lane {
        let output: AVAssetReaderOutput
        let input: AVAssetWriterInput
    }

    private static let idleWait: Duration = .milliseconds(5)

    /// Rewrites the movie at `url` in place; the video is copied without re-encoding.
    /// The file is left untouched when this throws or when there is nothing to mix.
    @concurrent
    static func mergeAudioTracks(in url: URL, audioSettings: [String: Any]) async throws {
        let asset = AVURLAsset(url: url)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard audioTracks.count > 1, let video = try await asset.loadTracks(withMediaType: .video).first else { return }
        let duration = try await asset.load(.duration)
        let videoFormat = try await video.load(.formatDescriptions).first

        let temporary = url.deletingLastPathComponent().appendingPathComponent("\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: temporary) }
        let reader = try AVAssetReader(asset: asset)
        let writer = try AVAssetWriter(outputURL: temporary, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let lanes = [
            Lane(
                output: AVAssetReaderTrackOutput(track: video, outputSettings: nil),
                input: AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: videoFormat)
            ),
            Lane(
                output: AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: nil),
                input: AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            ),
        ]
        for lane in lanes {
            guard reader.canAdd(lane.output), writer.canAdd(lane.input) else { throw failure(nil) }
            reader.add(lane.output)
            writer.add(lane.input)
        }

        guard reader.startReading() else { throw failure(reader.error) }
        guard writer.startWriting() else { throw failure(writer.error) }
        writer.startSession(atSourceTime: .zero)
        try await copy(lanes, reader: reader, writer: writer)
        writer.endSession(atSourceTime: duration)
        await writer.finishWritingBridged()
        guard writer.status == .completed else { throw failure(writer.error) }
        _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
    }

    /// Feeds every lane whenever its input has room, so the tracks stay interleaved.
    private static func copy(_ lanes: [Lane], reader: AVAssetReader, writer: AVAssetWriter) async throws {
        var open = lanes
        while !open.isEmpty {
            var didAppend = false
            var remaining: [Lane] = []
            for lane in open {
                guard lane.input.isReadyForMoreMediaData else {
                    remaining.append(lane)
                    continue
                }
                guard let sample = lane.output.copyNextSampleBuffer() else {
                    lane.input.markAsFinished()
                    continue
                }
                guard lane.input.append(sample) else { throw failure(writer.error) }
                didAppend = true
                remaining.append(lane)
            }
            open = remaining
            guard writer.status == .writing else { throw failure(writer.error) }
            if !didAppend, !open.isEmpty { try await Task.sleep(for: idleWait) }
        }
        guard reader.status == .completed else { throw failure(reader.error) }
    }

    private static func failure(_ error: Error?) -> Error {
        error ?? CaptureError.captureFailed("Audio mixdown failed")
    }
}

extension AVAssetWriter {
    /// Bridged by hand: the generated async version of `finishWriting` crashes on macOS 15
    /// when built with Xcode 26.
    func finishWritingBridged() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            finishWriting { continuation.resume() }
        }
    }
}
