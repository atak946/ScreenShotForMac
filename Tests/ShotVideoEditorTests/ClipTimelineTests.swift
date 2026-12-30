import Foundation
@testable import ShotVideoEditor
import Testing

@Suite("ClipTimeline")
struct ClipTimelineTests {
    private let full = ClipTimeline(sourceDuration: 10)

    /// 0–2 and 6–10 kept, 2–6 removed.
    private var cut: ClipTimeline {
        full.splitting(at: 2).splitting(at: 6).removing(at: 1)
    }

    @Test("Splitting keeps the total length")
    func split() {
        let result = full.splitting(at: 4)
        #expect(result.segments == [ClipSegment(start: 0, end: 4), ClipSegment(start: 4, end: 10)])
        #expect(result.duration == 10)
    }

    @Test("Splits too close to an edge or in a removed part are ignored", arguments: [0, 0.05, 9.95, 10, 12])
    func rejectedSplit(at seconds: Double) {
        #expect(!full.canSplit(at: seconds))
        #expect(full.splitting(at: seconds) == full)
        #expect(!cut.canSplit(at: 4))
    }

    @Test("Removing a middle part leaves the rest")
    func remove() {
        #expect(cut.segments == [ClipSegment(start: 0, end: 2), ClipSegment(start: 6, end: 10)])
        #expect(cut.duration == 6)
    }

    @Test("The last piece cannot be removed")
    func removeLast() {
        #expect(full.removing(at: 0) == full)
        #expect(full.removing(at: 5) == full)
    }

    @Test("Trimming stops at the neighbours, the source ends and the minimum length")
    func trimLimits() {
        #expect(cut.settingStart(1, at: 1).segments[1].start == 2)
        #expect(cut.settingEnd(9, at: 0).segments[0].end == 6)
        #expect(full.settingStart(-3, at: 0).segments[0].start == 0)
        #expect(full.settingEnd(20, at: 0).segments[0].end == 10)
        #expect(full.settingStart(10, at: 0).segments[0].start == 10 - ClipTimeline.minimumSpan)
        #expect(full.settingEnd(0, at: 0).segments[0].end == ClipTimeline.minimumSpan)
    }

    @Test("Output and source times map across a removed part")
    func timeMapping() {
        #expect(cut.sourceTime(atOutput: 1) == 1)
        #expect(cut.sourceTime(atOutput: 2) == 6)
        #expect(cut.sourceTime(atOutput: 5) == 9)
        #expect(cut.sourceTime(atOutput: 99) == 10)
        #expect(cut.outputTime(atSource: 4) == 2)
        #expect(cut.outputTime(atSource: 9) == 5)
    }

    @Test("The playhead snaps out of removed parts")
    func nearestKept() {
        #expect(cut.nearestKept(to: 3) == 2)
        #expect(cut.nearestKept(to: 5) == 6)
        #expect(cut.nearestKept(to: 7) == 7)
    }

    @Test("Playback skips removed parts and stops at the end")
    func playback() {
        #expect(cut.playbackStep(at: 1) == .keepPlaying)
        #expect(cut.playbackStep(at: 2) == .jump(to: 6))
        #expect(cut.playbackStep(at: 10) == .finish)
        #expect(full.splitting(at: 4).playbackStep(at: 4) == .keepPlaying)
    }
}
