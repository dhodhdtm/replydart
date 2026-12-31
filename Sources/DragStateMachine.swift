import CoreGraphics
import Foundation

/// Outcome of processing a `leftMouseDown` event in `Messages.app`.
enum ClickReplyDecision: Equatable, Sendable {
    case passThrough
    case swallowAndTriggerReply
}

/// Pure, deterministic state machine for modifier-click instant reply.
/// When the configured modifier key is pressed on a replyable bubble, `leftMouseDown` triggers
/// native Reply immediately and the entire press sequence (`down`, `dragged`, `up`) is swallowed
/// so `Messages.app` never selects text or opens links underneath.
struct ClickReplyStateMachine: Sendable {
    private(set) var isSwallowingPress = false

    func shouldAttemptHitTest(
        clickState: Int64,
        flags: CGEventFlags,
        modifier: TriggerModifier
    ) -> Bool {
        guard clickState <= 1 else {
            return false
        }
        return modifier.isSatisfied(by: flags)
    }

    mutating func handleMouseDown(
        clickState: Int64,
        flags: CGEventFlags,
        modifier: TriggerModifier,
        hitTest: () -> Bool
    ) -> ClickReplyDecision {
        isSwallowingPress = false

        guard shouldAttemptHitTest(clickState: clickState, flags: flags, modifier: modifier) else {
            return .passThrough
        }

        guard hitTest() else {
            return .passThrough
        }

        isSwallowingPress = true
        return .swallowAndTriggerReply
    }

    func shouldSwallowDrag() -> Bool {
        isSwallowingPress
    }

    mutating func handleMouseUp() -> Bool {
        guard isSwallowingPress else {
            return false
        }
        isSwallowingPress = false
        return true
    }

    mutating func reset() {
        isSwallowingPress = false
    }
}
