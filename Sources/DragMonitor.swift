import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Monitors modifier-clicks on message bubbles in `Messages.app` (`com.apple.MobileSMS`).
/// Without the configured modifier key (`⌘` by default, or `⌥` / `⌃`), all mouse events pass
/// straight through untouched so normal clicking and text selection remain 100% native.
/// With the modifier key held on a replyable bubble, `leftMouseDown` immediately triggers native
/// iMessage inline Reply and the entire click sequence (`down`, `dragged`, `up`) is swallowed cleanly.
@MainActor
final class DragMonitor {
    private let settings: DragReplySettings
    private let axQueue = DispatchQueue(label: "io.github.dhodhdtm.replydart.ax", qos: .userInteractive)

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var workspaceObserver: NSObjectProtocol?

    private var stateMachine = ClickReplyStateMachine()
    private var activeMessagesPID: pid_t?
    private var isMessagesFrontmost = false

    var onStatusChanged: (() -> Void)?

    var isTapRunning: Bool {
        eventTap != nil
    }

    init(settings: DragReplySettings) {
        self.settings = settings
        refreshFrontmostApp()
        observeWorkspaceActivation()
    }

    deinit {
        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    @discardableResult
    func start() -> Bool {
        if eventTap != nil {
            return true
        }
        guard AXIsProcessTrusted() else {
            return false
        }

        let mask: CGEventMask =
            (1 << CGEventType.leftMouseDown.rawValue)
            | (1 << CGEventType.leftMouseDragged.rawValue)
            | (1 << CGEventType.leftMouseUp.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard
            let tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: mask,
                callback: { _, type, event, refcon in
                    guard let refcon = refcon else {
                        return Unmanaged.passUnretained(event)
                    }
                    let monitor = Unmanaged<DragMonitor>.fromOpaque(refcon).takeUnretainedValue()
                    return MainActor.assumeIsolated {
                        monitor.handleTapEvent(type: type, event: event)
                    }
                },
                userInfo: userInfo
            )
        else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        onStatusChanged?()
        return true
    }

    func stop() {
        stateMachine.reset()
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        onStatusChanged?()
    }

    // MARK: - Workspace Tracking

    private func observeWorkspaceActivation() {
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshFrontmostApp()
            }
        }
    }

    private func refreshFrontmostApp() {
        let front = NSWorkspace.shared.frontmostApplication
        let wasMessages = isMessagesFrontmost
        if front?.bundleIdentifier == MessagesAccessibility.messagesBundleIdentifier {
            isMessagesFrontmost = true
            activeMessagesPID = front?.processIdentifier
        } else {
            isMessagesFrontmost = false
            activeMessagesPID = nil
            if wasMessages {
                stateMachine.reset()
            }
        }
    }

    // MARK: - Event Tap Callback

    private func handleTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard isMessagesFrontmost, let pid = activeMessagesPID else {
            if stateMachine.isSwallowingPress {
                stateMachine.reset()
            }
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .leftMouseDown:
            let swallow = handleMouseDown(event: event, pid: pid)
            return swallow ? nil : Unmanaged.passUnretained(event)

        case .leftMouseDragged:
            return stateMachine.shouldSwallowDrag() ? nil : Unmanaged.passUnretained(event)

        case .leftMouseUp:
            return stateMachine.handleMouseUp() ? nil : Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func handleMouseDown(event: CGEvent, pid: pid_t) -> Bool {
        let clickState = event.getIntegerValueField(.mouseEventClickState)
        var resolvedCandidate: BubbleCandidate?

        let decision = stateMachine.handleMouseDown(
            clickState: clickState,
            flags: event.flags,
            modifier: settings.triggerModifier
        ) {
            guard let candidate = MessagesAccessibility.hitTestBubble(at: event.location, pid: pid) else {
                return false
            }
            resolvedCandidate = candidate
            return true
        }

        guard decision == .swallowAndTriggerReply, let candidate = resolvedCandidate else {
            return false
        }

        axQueue.async {
            MessagesAccessibility.executeReply(for: candidate, pid: pid)
        }
        return true
    }
}
