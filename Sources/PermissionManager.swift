import AppKit
import ApplicationServices
import Foundation

/// Checks and guides the user through macOS Accessibility permission required for
/// observing modifier-clicks in Apple Messages and triggering native inline Reply actions.
@MainActor
final class PermissionManager {
    static let shared = PermissionManager()

    private var windowController: PermissionWindowController?

    private init() {}

    var hasAccessibility: Bool {
        AXIsProcessTrusted()
    }

    func requestAccessibility() {
        if !hasAccessibility {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            let options = [key: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }
        openAccessibilitySettings()
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func showPermissionWindow(onGranted: @escaping @MainActor () -> Void) {
        if windowController == nil {
            windowController = PermissionWindowController(onGranted: onGranted)
        }
        windowController?.refreshStatus()
        windowController?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func closePermissionWindow() {
        windowController?.close()
    }
}

@MainActor
private final class PermissionWindowController: NSWindowController {
    private let onGranted: @MainActor () -> Void
    private let statusLabel = NSTextField(labelWithString: "")
    private let openButton = NSButton(
        title: L10n.text(ko: "손쉬운 사용 설정 열기", en: "Open Accessibility Settings"),
        target: nil,
        action: nil
    )
    private var timer: Timer?
    private var didNotifyGranted = false

    init(onGranted: @escaping @MainActor () -> Void) {
        self.onGranted = onGranted
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 230),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = L10n.text(ko: "ReplyDart 권한 설정", en: "ReplyDart Permissions")
        win.isReleasedWhenClosed = false
        win.center()
        super.init(window: win)
        setupUI()
        startPolling()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        guard let contentView = window?.contentView else {
            return
        }

        let title = NSTextField(
            labelWithString: L10n.text(
                ko: "손쉬운 사용 (Accessibility) 권한이 필요합니다",
                en: "Accessibility Permission Required"
            )
        )
        title.font = NSFont.systemFont(ofSize: 14, weight: .semibold)
        title.frame = NSRect(x: 24, y: 184, width: 432, height: 22)

        let subtitle = NSTextField(
            wrappingLabelWithString: L10n.text(
                ko:
                    "메시지 앱에서 ⌘ Command 키를 누른 채 말풍선을 클릭할 때 네이티브 '답장' 동작을 실행하기 위해 필요합니다. ReplyDart는 100% 로컬에서 동작하며 메시지 내용을 읽거나 저장·전송하지 않습니다.",
                en:
                    "ReplyDart needs Accessibility access to detect ⌘+Click on message bubbles and trigger Apple Messages' native Reply action. It runs 100% locally with zero network access and never reads or stores your messages."
            )
        )
        subtitle.font = NSFont.systemFont(ofSize: 11.5)
        subtitle.textColor = .secondaryLabelColor
        subtitle.frame = NSRect(x: 24, y: 114, width: 432, height: 62)

        let rowTitle = NSTextField(
            labelWithString: L10n.text(ko: "손쉬운 사용 권한 상태", en: "Accessibility Status")
        )
        rowTitle.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        rowTitle.frame = NSRect(x: 24, y: 74, width: 220, height: 20)

        statusLabel.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        statusLabel.alignment = .right
        statusLabel.frame = NSRect(x: 256, y: 74, width: 200, height: 20)

        openButton.bezelStyle = .rounded
        openButton.frame = NSRect(x: 24, y: 20, width: 204, height: 30)
        openButton.target = self
        openButton.action = #selector(onOpenSettings)

        let closeBtn = NSButton(
            title: L10n.text(ko: "닫기", en: "Close"),
            target: self,
            action: #selector(onClose)
        )
        closeBtn.bezelStyle = .rounded
        closeBtn.frame = NSRect(x: 376, y: 20, width: 80, height: 30)

        contentView.addSubview(title)
        contentView.addSubview(subtitle)
        contentView.addSubview(rowTitle)
        contentView.addSubview(statusLabel)
        contentView.addSubview(openButton)
        contentView.addSubview(closeBtn)

        refreshStatus()
    }

    private func startPolling() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshStatus()
            }
        }
    }

    func refreshStatus() {
        let granted = PermissionManager.shared.hasAccessibility
        statusLabel.stringValue =
            granted
            ? L10n.text(ko: "● 허용됨", en: "● Granted")
            : L10n.text(ko: "● 필요함", en: "● Required")
        statusLabel.textColor = granted ? .systemGreen : .systemRed

        if granted && !didNotifyGranted {
            didNotifyGranted = true
            onGranted()
        }
    }

    @objc private func onOpenSettings() {
        PermissionManager.shared.requestAccessibility()
    }

    @objc private func onClose() {
        window?.close()
    }
}
