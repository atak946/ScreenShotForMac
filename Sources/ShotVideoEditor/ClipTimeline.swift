import Foundation

/// A kept piece of the source video, in source seconds.
struct ClipSegment: Equatable, Sendable {
    let start: Double
    let end: Double

    var duration: Double { end - start }
}

/// The pieces of a recording that survive editing: ordered, non-overlapping and never empty.
/// Every edit returns a new timeline, so undo is a stack of values.
struct ClipTimeline: Equatable, Sendable {
    enum PlaybackStep: Equatable {
        case keepPlaying
        case jump(to: Double)
        case finish
    }

    static let minimumSpan: Double = 0.1
    /// Tolerance for the player's periodic clock at segment ends.
    private static let boundaryTolerance = 0.01

    let sourceDuration: Double
    let segments: [ClipSegment]

    init(sourceDuration: Double) {
        self.init(sourceDuration: sourceDuration, segments: [ClipSegment(start: 0, end: sourceDuration)])
    }

    private init(sourceDuration: Double, segments: [ClipSegment]) {
        self.sourceDuration = sourceDuration
        self.segments = segments
    }

    /// Length of all kept pieces together.
    var duration: Double { segments.reduce(0) { $0 + $1.duration } }
    var end: Double { segments.last?.end ?? 0 }

    // MARK: - Lookup

    /// Index of the piece at `seconds`; at a cut between two touching pieces the later one wins.
    func index(at seconds: Double) -> Int? {
        segments.lastIndex { $0.start <= seconds && seconds <= $0.end }
    }

    /// `seconds` when it is inside a kept piece, otherwise the closest piece edge.
    func nearestKept(to seconds: Double) -> Double {
        guard index(at: seconds) == nil else { return seconds }
        return segments.flatMap { [$0.start, $0.end] }.min { abs($0 - seconds) < abs($1 - seconds) } ?? 0
    }

    /// Position in the edited video for a source position.
    func outputTime(atSource seconds: Double) -> Double {
        segments.reduce(0) { $0 + min(max(seconds - $1.start, 0), $1.duration) }
    }

    /// Source position for a position in the edited video.
    func sourceTime(atOutput seconds: Double) -> Double {
        var remaining = max(0, seconds)
        for segment in segments {
            if remaining < segment.duration { return segment.start + remaining }
            remaining -= segment.duration
        }
        return end
    }

    /// What the player should do when its clock reaches `seconds`.
    func playbackStep(at seconds: Double) -> PlaybackStep {
        let inside = segments.contains { $0.start <= seconds && seconds < $0.end - Self.boundaryTolerance }
        if inside { return .keepPlaying }
        guard let next = segments.first(where: { $0.end - Self.boundaryTolerance > seconds }) else { return .finish }
        return next.start - seconds <= Self.boundaryTolerance ? .keepPlaying : .jump(to: next.start)
    }

    // MARK: - Edits

    func canSplit(at seconds: Double) -> Bool {
        guard let index = index(at: seconds) else { return false }
        return seconds - segments[index].start >= Self.minimumSpan && segments[index].end - seconds >= Self.minimumSpan
    }

    func splitting(at seconds: Double) -> ClipTimeline {
        guard canSplit(at: seconds), let index = index(at: seconds) else { return self }
        let segment = segments[index]
        return replacing(index, with: [
            ClipSegment(start: segment.start, end: seconds),
            ClipSegment(start: seconds, end: segment.end),
        ])
    }

    /// Removes a piece; the last remaining piece cannot be removed.
    func removing(at index: Int) -> ClipTimeline {
        guard segments.count > 1, segments.indices.contains(index) else { return self }
        return replacing(index, with: [])
    }

    /// Moves the start of a piece, limited by the previous piece and the minimum length.
    func settingStart(_ seconds: Double, at index: Int) -> ClipTimeline {
        guard segments.indices.contains(index) else { return self }
        let lower = index > 0 ? segments[index - 1].end : 0
        let end = segments[index].end
        return replacing(index, with: [ClipSegment(start: max(lower, min(seconds, end - Self.minimumSpan)), end: end)])
    }

    /// Moves the end of a piece, limited by the next piece and the minimum length.
    func settingEnd(_ seconds: Double, at index: Int) -> ClipTimeline {
        guard segments.indices.contains(index) else { return self }
        let upper = index < segments.count - 1 ? segments[index + 1].start : sourceDuration
        let start = segments[index].start
        return replacing(index, with: [ClipSegment(start: start, end: min(upper, max(seconds, start + Self.minimumSpan)))])
    }

    private func replacing(_ index: Int, with pieces: [ClipSegment]) -> ClipTimeline {
        ClipTimeline(
            sourceDuration: sourceDuration,
            segments: Array(segments[..<index]) + pieces + Array(segments[(index + 1)...])
        )
    }
}
