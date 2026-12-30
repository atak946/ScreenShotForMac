import CoreGraphics
import Foundation
@testable import ShotRecording
import Testing

@Suite("Recording configuration")
struct RecordingTargetTests {
    private let target = RecordingTarget(
        kind: .window(1), displayID: 1, displayFrame: CGRect(x: 0, y: 0, width: 1000, height: 800),
        rect: CGRect(x: 100, y: 100, width: 300, height: 200), scale: 2
    )

    @Test("A moved window keeps its size and is clipped to the display")
    func moved() {
        #expect(target.moved(to: CGRect(x: 200, y: 50, width: 300, height: 200))?.rect.origin == CGPoint(x: 200, y: 50))
        #expect(target.moved(to: CGRect(x: 900, y: 100, width: 300, height: 200))?.rect.width == 100)
        #expect(target.moved(to: CGRect(x: 1200, y: 100, width: 300, height: 200)) == nil)
    }

    /// Without these the hardened runtime refuses access and the app is missing from System Settings.
    @Test("The app is entitled to use the microphone and camera")
    func entitlements() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("App/ScreenShotForMac.entitlements")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
        let entitlements = try #require(plist as? [String: Any])
        #expect(entitlements["com.apple.security.device.audio-input"] as? Bool == true)
        #expect(entitlements["com.apple.security.device.camera"] as? Bool == true)
    }
}
