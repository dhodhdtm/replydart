import CoreGraphics
import Foundation

private var passed = 0
private var failed = 0

private func check(_ condition: Bool, _ message: String) {
    if condition {
        passed += 1
        print("  [PASS] \(message)")
    } else {
        failed += 1
        print("  [FAIL] \(message)")
    }
}

private func makeIsolatedDefaults() -> (UserDefaults, String) {
    let suite = "com.local.iMessageDragReply.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    return (defaults, suite)
}

func runSettingsTests() {
    print("1) DragReplySettings modifier persistence & exact matching")
    let (ud, suite) = makeIsolatedDefaults()
    defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

    let settings = DragReplySettings(defaults: ud)
    check(settings.triggerModifier == .command, "Default modifier is Command")
    check(!settings.hasSeenFirstRunCoach, "First-run coach defaults to unseen")
    settings.hasSeenFirstRunCoach = true
    check(DragReplySettings(defaults: ud).hasSeenFirstRunCoach, "First-run coach flag persists")
    check(TriggerModifier.allCases == [.command, .option, .control], "Supports Command, Option, Control in order")
    check(TriggerModifier.command.keySymbolLabel == "⌘ Command", "Command key label is accurate")
    check(TriggerModifier.option.keySymbolLabel == "⌥ Option", "Option key label is accurate")
    check(TriggerModifier.control.keySymbolLabel == "⌃ Control", "Control key label is accurate")
    check(
        TriggerModifier.command.displayName.contains("⌘ Command"),
        "Command display name includes Command key label"
    )
    check(
        TriggerModifier.option.displayName.contains("⌥ Option"),
        "Option display name includes Option key label"
    )
    check(
        TriggerModifier.control.displayName.contains("⌃ Control"),
        "Control display name includes Control key label"
    )

    settings.triggerModifier = .option
    check(DragReplySettings(defaults: ud).triggerModifier == .option, "Option modifier persists")

    settings.triggerModifier = .control
    check(DragReplySettings(defaults: ud).triggerModifier == .control, "Control modifier persists")

    ud.set("none", forKey: DragReplySettings.Keys.triggerModifier)
    check(settings.triggerModifier == .command, "Invalid modifier safely falls back to .command")

    check(!TriggerModifier.command.isSatisfied(by: []), "Command rejects empty flags")
    check(TriggerModifier.command.isSatisfied(by: .maskCommand), "Command accepts maskCommand")
    check(
        TriggerModifier.command.isSatisfied(by: [.maskCommand, .maskAlphaShift, .maskNonCoalesced]),
        "Command ignores CapsLock and non-coalesced system flags"
    )
    check(
        !TriggerModifier.command.isSatisfied(by: [.maskCommand, .maskShift]),
        "Command rejects Shift+Command combo"
    )
    check(
        !TriggerModifier.command.isSatisfied(by: [.maskCommand, .maskAlternate]),
        "Command rejects Option+Command combo"
    )
    check(TriggerModifier.option.isSatisfied(by: .maskAlternate), "Option accepts maskAlternate")
    check(TriggerModifier.control.isSatisfied(by: .maskControl), "Control accepts maskControl")
    check(!TriggerModifier.control.isSatisfied(by: .maskCommand), "Control rejects Command flag")
}

func runActionMatcherTests() {
    print("2) ReplyActionMatcher localization & precision tests")
    let koreanCatalyst = "Name:답장…\nTarget:0x0\nSelector:(null)"
    let englishCatalyst = "Name:Reply…\nTarget:0x0\nSelector:(null)"
    let japaneseCatalyst = "Name:返信…\nTarget:0x0\nSelector:(null)"
    let falsePositiveKorean = "Name:답장 보기\nTarget:0x0\nSelector:(null)"
    let falsePositiveEnglish = "Name:View 3 Replies\nTarget:0x0\nSelector:(null)"
    let tapbackAction = "Name:Tapback 세부사항…\nTarget:0x0\nSelector:(null)"

    check(ReplyActionMatcher.extractTitle(from: koreanCatalyst) == "답장…", "Extracts Korean Catalyst action title")
    check(ReplyActionMatcher.isReplyActionName(koreanCatalyst), "Matches Korean Catalyst Reply action")
    check(ReplyActionMatcher.isReplyActionName(englishCatalyst), "Matches English Catalyst Reply action")
    check(ReplyActionMatcher.isReplyActionName(japaneseCatalyst), "Matches Japanese Catalyst Reply action")
    check(ReplyActionMatcher.isReplyActionName("답장"), "Matches plain menu title without ellipsis")
    check(ReplyActionMatcher.isReplyActionName("Reply..."), "Matches ASCII ellipsis menu title")
    check(!ReplyActionMatcher.isReplyActionName(falsePositiveKorean), "Rejects Korean '답장 보기'")
    check(!ReplyActionMatcher.isReplyActionName(falsePositiveEnglish), "Rejects English 'View 3 Replies'")
    check(!ReplyActionMatcher.isReplyActionName(tapbackAction), "Rejects Tapback action")

    let actions = ["AXPress", "AXShowMenu", tapbackAction, koreanCatalyst, "Name:복사\nTarget:0x0\nSelector:(null)"]
    check(
        ReplyActionMatcher.findReplyAction(in: actions) == koreanCatalyst,
        "Finds exact raw Catalyst Reply action string from action list"
    )
    check(
        ReplyActionMatcher.findReplyAction(in: ["AXPress", tapbackAction]) == nil,
        "Returns nil when no Reply action is present (SMS / nested thread)"
    )
}

func runClickStateMachineTests() {
    print("3) ClickReplyStateMachine instant-reply & swallow tests")
    var sm = ClickReplyStateMachine()

    // Case A: Normal click without modifier passes through without running hitTest
    var hitTestCalls = 0
    let normalClick = sm.handleMouseDown(clickState: 1, flags: [], modifier: .command) {
        hitTestCalls += 1
        return true
    }
    check(normalClick == .passThrough && hitTestCalls == 0, "Plain click passes through without hitTest")
    check(!sm.shouldSwallowDrag() && !sm.handleMouseUp(), "Plain drag/up are not swallowed")

    // Case B: Combined modifier (Cmd+Shift) passes through without running hitTest
    let comboClick = sm.handleMouseDown(
        clickState: 1,
        flags: [.maskCommand, .maskShift],
        modifier: .command
    ) {
        hitTestCalls += 1
        return true
    }
    check(comboClick == .passThrough && hitTestCalls == 0, "Cmd+Shift click passes through without hitTest")

    // Case C: Double click passes through without running hitTest
    let doubleClick = sm.handleMouseDown(clickState: 2, flags: .maskCommand, modifier: .command) {
        hitTestCalls += 1
        return true
    }
    check(doubleClick == .passThrough && hitTestCalls == 0, "Double click passes through without hitTest")

    // Case D: Cmd+click outside a replyable bubble passes through cleanly
    let missClick = sm.handleMouseDown(clickState: 1, flags: .maskCommand, modifier: .command) {
        hitTestCalls += 1
        return false
    }
    check(missClick == .passThrough && hitTestCalls == 1, "Cmd+click on non-bubble runs hitTest and passes through")
    check(!sm.isSwallowingPress && !sm.handleMouseUp(), "Non-bubble click does not swallow subsequent mouseUp")

    // Case E: Cmd+click on a replyable bubble triggers immediately and swallows full press sequence
    let hitClick = sm.handleMouseDown(clickState: 1, flags: .maskCommand, modifier: .command) {
        hitTestCalls += 1
        return true
    }
    check(
        hitClick == .swallowAndTriggerReply && sm.isSwallowingPress,
        "Cmd+click on replyable bubble triggers instant reply and begins swallowing"
    )
    check(sm.shouldSwallowDrag(), "Minor mouseDragged while holding Cmd+click is swallowed")
    check(sm.handleMouseUp(), "Matching mouseUp is swallowed cleanly")
    check(!sm.isSwallowingPress && !sm.handleMouseUp(), "State resets after mouseUp so future events pass through")

    // Case F: App deactivation resets active swallowing state
    _ = sm.handleMouseDown(clickState: 1, flags: .maskCommand, modifier: .command) { true }
    sm.reset()
    check(!sm.isSwallowingPress && !sm.shouldSwallowDrag() && !sm.handleMouseUp(), "Reset clears swallowing state")
}

@main
struct DragReplyTestsRunner {
    static func main() {
        runSettingsTests()
        runActionMatcherTests()
        runClickStateMachineTests()

        print("\nSummary: \(passed) passed, \(failed) failed")
        if failed > 0 {
            exit(1)
        }
    }
}
