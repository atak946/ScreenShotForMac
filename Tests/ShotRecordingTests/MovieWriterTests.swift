@preconcurrency import AVFoundation
import Foundation
@testable import ShotRecording
import Testing

@Suite("MovieWriter", .serialized)
struct MovieWriterTests {
    private static let sampleRate = 48000.0
    private static let side = 64

    /// The system track is silent, so any sound in the result comes from the microphone.
    @Test("System audio and microphone end up in one audible track")
    func mixesAudioTracks() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try MovieWriter(
            url: url, width: Self.side, height: Self.side, framesPerSecond: 10, audioSources: [.system, .microphone]
        )
        for step in 0..<20 {
            let time = CMTime(value: CMTimeValue(1000 + step), timescale: 10)
            try writer.appendVideo(Self.videoSample(at: time))
            try writer.appendAudio(Self.audioSample(at: time, amplitude: 0), source: .system)
            try writer.appendAudio(Self.audioSample(at: time, amplitude: 0.5), source: .microphone)
            try await Task.sleep(for: .milliseconds(10))
        }
        let duration = try await writer.finish(endTime: CMTime(value: 1020, timescale: 10))

        #expect(abs(duration - 2) < 0.01)
        let asset = AVURLAsset(url: url)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 1)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
        #expect(try await abs(asset.load(.duration).seconds - 2) < 0.15)
        #expect(try Self.peak(of: #require(audio.first), in: asset) > 0.2)
    }

    /// Regression: a still screen produces no frames, and the end of the movie was cut off.
    @Test("The movie lasts until Stop even when the screen stopped changing")
    func keepsStillEnding() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try MovieWriter(url: url, width: Self.side, height: Self.side, framesPerSecond: 10, audioSources: [])
        try writer.appendVideo(Self.videoSample(at: CMTime(value: 1000, timescale: 10)))
        _ = try await writer.finish(endTime: CMTime(value: 1030, timescale: 10))
        #expect(try await abs(AVURLAsset(url: url).load(.duration).seconds - 3) < 0.05)
    }

    private static func videoSample(at time: CMTime) throws -> CMSampleBuffer {
        var created: CVPixelBuffer?
        CVPixelBufferCreate(nil, side, side, kCVPixelFormatType_32BGRA, nil, &created)
        let pixels = try #require(created)
        let timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        let format = try CMVideoFormatDescription(imageBuffer: pixels)
        return try CMSampleBuffer(imageBuffer: pixels, formatDescription: format, sampleTiming: timing)
    }

    /// 0.1 s of a 440 Hz tone.
    private static func audioSample(at time: CMTime, amplitude: Float) throws -> CMSampleBuffer {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1))
        let count = Int(sampleRate / 10)
        let radiansPerSample: Double = 2 * Double.pi * 440 / sampleRate
        let values: [Float] = (0..<count).map { (index: Int) -> Float in
            let phase = Double(index) * radiansPerSample
            return amplitude * Float(sin(phase))
        }
        let size = count * MemoryLayout<Float>.size
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: size, blockAllocator: nil, customBlockSource: nil,
            offsetToData: 0, dataLength: size, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block
        )
        let data = try #require(block)
        CMBlockBufferReplaceDataBytes(with: values, blockBuffer: data, offsetIntoDestination: 0, dataLength: size)
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: data, formatDescription: format.formatDescription, sampleCount: count,
            presentationTimeStamp: time, packetDescriptions: nil, sampleBufferOut: &sample
        )
        return try #require(sample)
    }

    private static func peak(of track: AVAssetTrack, in asset: AVAsset) throws -> Float {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
        ])
        reader.add(output)
        reader.startReading()
        var peak: Float = 0
        while let sample = output.copyNextSampleBuffer() {
            guard let block = sample.dataBuffer else { continue }
            var values = [Float](repeating: 0, count: block.dataLength / MemoryLayout<Float>.size)
            CMBlockBufferCopyDataBytes(
                block, atOffset: 0, dataLength: values.count * MemoryLayout<Float>.size, destination: &values
            )
            peak = max(peak, values.map(abs).max() ?? 0)
        }
        return peak
    }
}
