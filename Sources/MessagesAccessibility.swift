import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Represents a replyable message bubble inside macOS Messages.app (`com.apple.MobileSMS`).
struct BubbleCandidate: @unchecked Sendable {
    let targetElement: AXUIElement
    let windowElement: AXUIElement
    let replyActionName: String
}

/// Outcome of attempting to enter native iMessage inline Reply mode.
enum ReplyExecutionResult: Equatable, Sendable {
    case succeededDirectAX
    case succeededContextMenu
    case failed
}

/// Accessibility inspector and native Reply action executor for macOS `Messages.app` (`com.apple.MobileSMS`).
enum MessagesAccessibility {
    static let messagesBundleIdentifier = "com.apple.MobileSMS"

    private static let transcriptIdentifier = "TranscriptCollectionView"
    private static let conversationListIdentifier = "ConversationList"
    private static let conversationListCollectionIdentifier = "CKConversationListCollectionView"
    private static let messageEntryIdentifier = "MessageEntryView"
    private static let messageBodyIdentifier = "messageBodyField"
    private static let stickerIdentifier = "Sticker"

    /// Resolves whether a Quartz screen coordinate hits a replyable message bubble in `Messages.app`.
    static func hitTestBubble(at quartzPoint: CGPoint, pid: pid_t) -> BubbleCandidate? {
        let axApp = AXUIElementCreateApplication(pid)
        var rawHit: AXUIElement?
        let hitErr = AXUIElementCopyElementAtPosition(axApp, Float(quartzPoint.x), Float(quartzPoint.y), &rawHit)
        guard hitErr == .success, let hitElement = rawHit else {
            return nil
        }

        var current: AXUIElement? = hitElement
        var depth = 0
        var insideTranscript = false
        var insideExcludedArea = false
        var windowElement: AXUIElement?
        var stickerElement: AXUIElement?
        var replyTarget: (element: AXUIElement, actionName: String)?

        while let element = current, depth < 16 {
            let role = stringAttribute(element, kAXRoleAttribute)
            let identifier = stringAttribute(element, kAXIdentifierAttribute)

            if identifier == conversationListIdentifier
                || identifier == conversationListCollectionIdentifier
                || identifier == messageEntryIdentifier
                || identifier == messageBodyIdentifier
                || role == kAXToolbarRole as String
            {
                insideExcludedArea = true
                break
            }

            if identifier == stickerIdentifier && stickerElement == nil {
                stickerElement = element
            }

            if identifier == transcriptIdentifier {
                insideTranscript = true
            }

            if replyTarget == nil && !insideTranscript {
                if let action = ReplyActionMatcher.findReplyAction(in: actionNames(element)) {
                    replyTarget = (element, action)
                }
            }

            if role == kAXWindowRole as String {
                windowElement = element
                break
            }

            current = parentElement(of: element)
            depth += 1
        }

        guard insideTranscript, !insideExcludedArea else {
            return nil
        }

        if windowElement == nil {
            windowElement = attributeValue(hitElement, kAXWindowAttribute) as! AXUIElement?
        }

        guard let window = windowElement else {
            return nil
        }

        if replyTarget == nil, let sticker = stickerElement {
            for child in childElements(of: sticker) {
                if let action = ReplyActionMatcher.findReplyAction(in: actionNames(child)) {
                    replyTarget = (child, action)
                    break
                }
            }
        }

        guard let resolvedTarget = replyTarget else {
            return nil
        }

        if let toolbarMaxY = findToolbarMaxY(in: window), quartzPoint.y < toolbarMaxY {
            return nil
        }

        return BubbleCandidate(
            targetElement: resolvedTarget.element,
            windowElement: window,
            replyActionName: resolvedTarget.actionName
        )
    }

    /// Triggers native iMessage inline Reply using direct Catalyst AX custom action first,
    /// falling back to context menu (`AXShowMenu`) + pressing the localized Reply menu item.
    @discardableResult
    static func executeReply(for candidate: BubbleCandidate, pid: pid_t) -> ReplyExecutionResult {
        if AXUIElementPerformAction(candidate.targetElement, candidate.replyActionName as CFString) == .success {
            return .succeededDirectAX
        }

        if let refreshedAction = ReplyActionMatcher.findReplyAction(in: actionNames(candidate.targetElement)) {
            if AXUIElementPerformAction(candidate.targetElement, refreshedAction as CFString) == .success {
                return .succeededDirectAX
            }
        }

        guard AXUIElementPerformAction(candidate.targetElement, kAXShowMenuAction as CFString) == .success else {
            return .failed
        }

        let axApp = AXUIElementCreateApplication(pid)
        let deadline = Date().addingTimeInterval(0.35)
        while Date() < deadline {
            if let menu = findOpenContextMenu(in: candidate.windowElement, axApp: axApp) {
                if let replyItem = findReplyMenuItem(in: menu) {
                    if AXUIElementPerformAction(replyItem, kAXPressAction as CFString) == .success {
                        return .succeededContextMenu
                    }
                    return .failed
                } else {
                    _ = AXUIElementPerformAction(menu, kAXCancelAction as CFString)
                    return .failed
                }
            }
            Thread.sleep(forTimeInterval: 0.025)
        }

        return .failed
    }

    // MARK: - Private AX Helpers

    private static func findToolbarMaxY(in window: AXUIElement) -> CGFloat? {
        for child in childElements(of: window) {
            if stringAttribute(child, kAXRoleAttribute) == kAXToolbarRole as String {
                let frame = frameOf(child)
                if frame.height > 0 {
                    return frame.maxY
                }
            }
        }
        return nil
    }

    private static func findOpenContextMenu(in window: AXUIElement, axApp: AXUIElement) -> AXUIElement? {
        if let menu = findElementByRole(in: window, targetRole: kAXMenuRole as String, maxDepth: 4) {
            return menu
        }
        if let menu = findElementByRole(in: axApp, targetRole: kAXMenuRole as String, maxDepth: 3) {
            return menu
        }
        return nil
    }

    private static func findElementByRole(
        in root: AXUIElement,
        targetRole: String,
        maxDepth: Int,
        currentDepth: Int = 0
    ) -> AXUIElement? {
        guard currentDepth <= maxDepth else {
            return nil
        }
        if stringAttribute(root, kAXRoleAttribute) == targetRole {
            return root
        }
        for child in childElements(of: root) {
            if let found = findElementByRole(
                in: child,
                targetRole: targetRole,
                maxDepth: maxDepth,
                currentDepth: currentDepth + 1
            ) {
                return found
            }
        }
        return nil
    }

    private static func findReplyMenuItem(in menu: AXUIElement) -> AXUIElement? {
        for item in childElements(of: menu) {
            let role = stringAttribute(item, kAXRoleAttribute)
            guard role == kAXMenuItemRole as String else {
                continue
            }
            let title = stringAttribute(item, kAXTitleAttribute)
            if ReplyActionMatcher.isReplyActionName(title) {
                return item
            }
        }
        return nil
    }

    private static func attributeValue(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
        var value: AnyObject?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return err == .success ? value : nil
    }

    private static func stringAttribute(_ element: AXUIElement, _ attribute: String) -> String {
        attributeValue(element, attribute) as? String ?? ""
    }

    private static func parentElement(of element: AXUIElement) -> AXUIElement? {
        guard let raw = attributeValue(element, kAXParentAttribute) else {
            return nil
        }
        return (raw as! AXUIElement)
    }

    private static func childElements(of element: AXUIElement) -> [AXUIElement] {
        (attributeValue(element, kAXChildrenAttribute) as? [AXUIElement]) ?? []
    }

    private static func actionNames(_ element: AXUIElement) -> [String] {
        var names: CFArray?
        let err = AXUIElementCopyActionNames(element, &names)
        guard err == .success, let list = names as? [String] else {
            return []
        }
        return list
    }

    private static func frameOf(_ element: AXUIElement) -> CGRect {
        var origin = CGPoint.zero
        var size = CGSize.zero
        if let posVal = attributeValue(element, kAXPositionAttribute) {
            AXValueGetValue(posVal as! AXValue, .cgPoint, &origin)
        }
        if let sizeVal = attributeValue(element, kAXSizeAttribute) {
            AXValueGetValue(sizeVal as! AXValue, .cgSize, &size)
        }
        return CGRect(origin: origin, size: size)
    }
}
