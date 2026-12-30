@preconcurrency import AVFoundation
import Observation
import ShotCore

/// State of one video-editor window: playback, kept pieces, undo and export options.
@MainActor
@Observable
final class VideoEditorModel {
    enum Phase: Equatable {
        case loading
        case ready
        case exporting(progress: Double)
        case failed(String)
    }

    private static let thumbnailCount = 14
    private static let thumbnailHeight: CGFloat = 96
    private static let timescale: CMTimeScale = 600
    private static let replayThreshold = 0.05
    private static let observerInterval = CMTime(value: 1, timescale: 30)

    private struct Snapshot {
        let timeline: ClipTimeline
        let selectedIndex: Int
    }

    let recording: RecordingResult
    let player: AVPlayer
    private(set) var phase: Phase = .loading
    private(set) var hasAudio = false
    private(set) var thumbnails: [CGImage] = []
    private(set) var currentTime: Double = 0
    private(set) var isPlaying = false
    private(set) var timeline = ClipTimeline(sourceDuration: 0)
    private(set) var selectedIndex = 0
    private var undoStack: [Snapshot] = []

    var isMuted = false { didSet { player.isMuted = isMuted } }
    var speed: PlaybackSpeed = .normal { didSet { if isPlaying { player.rate = Float(speed.rawValue) } } }
    var format: VideoOutputFormat = .mp4
    var gifFramesPerSecond = 15
    var gifWidth: GIFWidth = .w640

    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var pendingSeeks = 0
    @ObservationIgnored private var isTrimming = false

    init(recording: RecordingResult) {
        self.recording = recording
        player = AVPlayer(url: recording.fileURL)
        player.actionAtItemEnd = .pause
    }

    var sourceURL: URL { recording.fileURL }
    var duration: Double { timeline.sourceDuration }

    /// True when saving can hand over the recording as it is, without re-encoding.
    var isUnedited: Bool {
        format == .mp4 && speed == .normal && !isMuted && timeline == ClipTimeline(sourceDuration: duration)
    }

    var isExporting: Bool {
        if case .exporting = phase { return true }
        return false
    }

    var editedDuration: Double { timeline.duration / speed.rawValue }
    var editedTime: Double { timeline.outputTime(atSource: currentTime) / speed.rawValue }

    // MARK: - Loading

    func load() async {
        let asset = AVURLAsset(url: sourceURL)
        do {
            let seconds = try await asset.load(.duration).seconds
            guard seconds.isFinite, seconds > 0,
                  try await !asset.loadTracks(withMediaType: .video).isEmpty else {
                phase = .failed(VideoEditorError.unreadable.localizedDescription)
                return
            }
            hasAudio = try await !asset.loadTracks(withMediaType: .audio).isEmpty
            timeline = ClipTimeline(sourceDuration: seconds)
            phase = .ready
            installTimeObserver()
        } catch {
            Log.videoEditor.error("Video load failed: \(error.localizedDescription, privacy: .public)")
            phase = .failed(VideoEditorError.unreadable.localizedDescription)
            return
        }
        thumbnails = await ThumbnailLoader.load(
            url: sourceURL, duration: duration, count: Self.thumbnailCount, height: Self.thumbnailHeight
        )
    }

    func tearDown() {
        player.pause()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
    }

    // MARK: - Playback

    func togglePlay() {
        guard phase == .ready else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
            return
        }
        if currentTime >= timeline.end - Self.replayThreshold {
            seek(to: timeline.segments[0].start)
        }
        player.rate = Float(speed.rawValue)
        isPlaying = true
    }

    /// Moves the playhead (removed parts are skipped) and selects the piece under it.
    func scrub(to seconds: Double) {
        let target = timeline.nearestKept(to: seconds)
        selectedIndex = timeline.index(at: target) ?? selectedIndex
        seek(to: target)
    }

    private func seek(to seconds: Double) {
        currentTime = seconds
        pendingSeeks += 1
        let time = CMTime(seconds: seconds, preferredTimescale: Self.timescale)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in self?.pendingSeeks -= 1 }
        }
    }

    // MARK: - Editing

    var canSplit: Bool { timeline.canSplit(at: currentTime) }
    var canDeleteSelection: Bool { timeline.segments.count > 1 }
    var canUndo: Bool { !undoStack.isEmpty }

    /// Splits the piece under the playhead and selects the part after the cut.
    func split() {
        guard phase == .ready, canSplit else { return }
        pushUndo()
        timeline = timeline.splitting(at: currentTime)
        selectedIndex = timeline.index(at: currentTime) ?? selectedIndex
    }

    func deleteSelection() {
        guard phase == .ready, canDeleteSelection else { return }
        pausePlayback()
        pushUndo()
        timeline = timeline.removing(at: selectedIndex)
        selectedIndex = min(selectedIndex, timeline.segments.count - 1)
        seek(to: timeline.segments[selectedIndex].start)
    }

    func undo() {
        guard phase == .ready, let last = undoStack.popLast() else { return }
        pausePlayback()
        timeline = last.timeline
        selectedIndex = last.selectedIndex
        seek(to: timeline.nearestKept(to: currentTime))
    }

    func trimStart(to seconds: Double) {
        beginTrim()
        timeline = timeline.settingStart(seconds, at: selectedIndex)
        seek(to: timeline.segments[selectedIndex].start)
    }

    func trimEnd(to seconds: Double) {
        beginTrim()
        timeline = timeline.settingEnd(seconds, at: selectedIndex)
        seek(to: timeline.segments[selectedIndex].end)
    }

    /// Ends a handle drag, so the next one becomes its own undo step.
    func endTrim() {
        isTrimming = false
    }

    private func beginTrim() {
        guard !isTrimming else { return }
        isTrimming = true
        pausePlayback()
        pushUndo()
    }

    private func pushUndo() {
        undoStack.append(Snapshot(timeline: timeline, selectedIndex: selectedIndex))
    }

    // MARK: - Player clock

    private func installTimeObserver() {
        timeObserver = player.addPeriodicTimeObserver(forInterval: Self.observerInterval, queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.playerDidAdvance(to: time.seconds) }
        }
    }

    private func playerDidAdvance(to seconds: Double) {
        // Clock values from before a pending seek lands are stale.
        guard isPlaying, pendingSeeks == 0 else { return }
        currentTime = seconds
        switch timeline.playbackStep(at: seconds) {
        case let .jump(target):
            seek(to: target)
        case .keepPlaying where player.rate != 0:
            break
        case .keepPlaying, .finish:
            pausePlayback()
            seek(to: timeline.nearestKept(to: seconds))
        }
    }

    // MARK: - Export

    func makeExportRequest(outputURL: URL) -> VideoExportRequest {
        VideoExportRequest(
            sourceURL: sourceURL,
            outputURL: outputURL,
            timeline: timeline,
            speed: speed.rawValue,
            removesAudio: isMuted || !hasAudio,
            gifFramesPerSecond: gifFramesPerSecond,
            gifMaxWidth: gifWidth.maxWidth
        )
    }

    func pausePlayback() {
        player.pause()
        isPlaying = false
    }

    /// Describes the exported file for the history.
    func makeResult(fileURL: URL) -> RecordingResult {
        let size = recording.pixelSize
        let maxWidth = format == .gif ? gifWidth.maxWidth ?? size.width : size.width
        let scale = size.width > 0 ? min(1, maxWidth / size.width) : 1
        return RecordingResult(
            fileURL: fileURL,
            format: format == .gif ? .gif : .mp4,
            duration: editedDuration,
            pixelSize: CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        )
    }

    func setPhase(_ newPhase: Phase) {
        phase = newPhase
    }
}
