import AppKit
import Foundation

/// Displays a sleek, frosted-glass one-time coach card on first launch to introduce
/// the `⌘ Command + Click` shortcut, then permanently hides once dismissed.
@MainActor
final class CoachCardController {
    private var panel: NSPanel?
    private var autoDismissTimer: Timer?
    private var onDismiss: (() -> Void)?

    func show(modifier: TriggerModifier, onDismiss: @escaping @MainActor () -> Void) {
        dismiss(notify: false)
        self.onDismiss = onDismiss

        let cardWidth: CGFloat = 396
        let cardHeight: CGFloat = 158

        let frame = initialFrame(width: cardWidth, height: cardHeight)
        let cardPanel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        cardPanel.isFloatingPanel = true
        cardPanel.level = .floating
        cardPanel.backgroundColor = .clear
        cardPanel.isOpaque = false
        cardPanel.hasShadow = true
        cardPanel.collectionBehavior = [.canJoinAllSpaces, .transient]
        cardPanel.hidesOnDeactivate = false

        let effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: cardWidth, height: cardHeight))
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 18
        effect.layer?.masksToBounds = true
        effect.layer?.borderWidth = 1.0
        effect.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor

        let badge = NSView(frame: NSRect(x: 20, y: cardHeight - 54, width: 34, height: 34))
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 10
        badge.layer?.backgroundColor = NSColor.systemBlue.cgColor
        effect.addSubview(badge)

        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        let iconView = NSImageView(frame: NSRect(x: 7, y: 7, width: 20, height: 20))
        iconView.image = NSImage(
            systemSymbolName: "arrowshape.turn.up.left.fill",
            accessibilityDescription: "ReplyDart"
        )?.withSymbolConfiguration(symbolConfig)
        iconView.contentTintColor = .white
        badge.addSubview(iconView)

        let title = NSTextField(
            labelWithString: L10n.text(
                ko: "ReplyDart 준비 완료",
                en: "ReplyDart is ready"
            )
        )
        title.font = NSFont.systemFont(ofSize: 14.5, weight: .semibold)
        title.textColor = .labelColor
        title.frame = NSRect(x: 66, y: cardHeight - 40, width: cardWidth - 86, height: 20)
        effect.addSubview(title)

        let subtitle = NSTextField(
            wrappingLabelWithString: L10n.text(
                ko: "메시지 앱에서 \(modifier.keySymbolLabel) 키를 누른 채 말풍선을 클릭하면 우클릭 없이 바로 답장할 수 있어요.",
                en: "Hold \(modifier.keySymbolLabel) and click any bubble in Apple Messages to reply instantly."
            )
        )
        subtitle.font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        subtitle.textColor = .secondaryLabelColor
        subtitle.frame = NSRect(x: 66, y: 56, width: cardWidth - 86, height: 48)
        effect.addSubview(subtitle)

        let footerNote = NSTextField(
            labelWithString: L10n.text(
                ko: "상단 메뉴막대 ↩ 아이콘에서 보조키를 바꿀 수 있습니다",
                en: "Switch modifier keys anytime from the ↩ menu bar icon"
            )
        )
        footerNote.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        footerNote.textColor = .tertiaryLabelColor
        footerNote.frame = NSRect(x: 20, y: 20, width: cardWidth - 116, height: 18)
        effect.addSubview(footerNote)

        let okButton = NSButton(
            title: L10n.text(ko: "확인", en: "Got it"),
            target: self,
            action: #selector(handleDismissClicked)
        )
        okButton.bezelStyle = .rounded
        okButton.keyEquivalent = "\r"
        okButton.frame = NSRect(x: cardWidth - 86, y: 14, width: 68, height: 28)
        effect.addSubview(okButton)

        cardPanel.contentView = effect
        cardPanel.alphaValue = 0
        cardPanel.orderFrontRegardless()
        panel = cardPanel

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            cardPanel.animator().alphaValue = 1
        }

        autoDismissTimer = Timer.scheduledTimer(withTimeInterval: 14.0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.dismiss(notify: true)
            }
        }
    }

    func dismiss(notify: Bool = false) {
        autoDismissTimer?.invalidate()
        autoDismissTimer = nil

        let callback = notify ? onDismiss : nil
        onDismiss = nil

        guard let existing = panel else {
            callback?()
            return
        }
        panel = nil

        NSAnimationContext.runAnimationGroup(
            { context in
                context.duration = 0.16
                existing.animator().alphaValue = 0
            },
            completionHandler: {
                Task { @MainActor in
                    existing.orderOut(nil)
                    callback?()
                }
            }
        )
    }

    @objc private func handleDismissClicked() {
        dismiss(notify: true)
    }

    private func initialFrame(width: CGFloat, height: CGFloat) -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let x = visible.maxX - width - 20
        let y = visible.maxY - height - 18
        return NSRect(x: x, y: y, width: width, height: height)
    }
}
