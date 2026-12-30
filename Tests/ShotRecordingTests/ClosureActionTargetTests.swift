import AppKit
import ShotCore
@testable import ShotRecording
import Testing

@Suite("ClosureActionTarget")
@MainActor
struct ClosureActionTargetTests {
    /// Regression: the action used to resolve to NSObject's `performSelector:`, so clicks did nothing.
    @Test("A button action reaches the closure")
    func actionRunsHandler() {
        _ = NSApplication.shared
        var calls = 0
        let target = ClosureActionTarget { calls += 1 }
        let button = IconButton(
            symbol: "stop.fill",
            tooltip: "Stop",
            target: target,
            action: #selector(ClosureActionTarget.invokeHandler(_:))
        )

        button.sendAction(button.action, to: button.target)

        #expect(calls == 1)
    }

    @Test("The action selector is not NSObject's performSelector:")
    func selectorIsOwnMethod() {
        #expect(ClosureActionTarget.instancesRespond(to: #selector(ClosureActionTarget.invokeHandler(_:))))
        #expect(#selector(ClosureActionTarget.invokeHandler(_:)) != NSSelectorFromString("performSelector:"))
    }
}
