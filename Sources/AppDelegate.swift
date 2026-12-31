import AppKit
import Foundation
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = DragReplySettings()
    private let coachCard = CoachCardController()
    private lazy var dragMonitor = DragMonitor(settings: settings)

    private var statusItem: NSStatusItem?
    private var permissionPollTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if terminateIfDuplicateInstanceRunning() {
            return
        }

        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        dragMonitor.onStatusChanged = { [weak self] in
            self?.updateStatusItemIcon()
        }

        if PermissionManager.shared.hasAccessibility {
            _ = dragMonitor.start()
            updateStatusItemIcon()
            showFirstRunCoachIfNeeded()
        } else {
            updateStatusItemIcon()
            startPermissionPolling()
            PermissionManager.shared.showPermissionWindow { [weak self] in
                self?.handlePermissionGranted()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
        coachCard.dismiss(notify: false)
        dragMonitor.stop()
    }

    // MARK: - Single Instance Guard

    private func terminateIfDuplicateInstanceRunning() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else {
            return false
        }
        let currentPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != currentPID && !$0.isTerminated }
        guard let existing = others.first else {
            return false
        }
        existing.activate()
        NSApp.terminate(nil)
        return true
    }

    // MARK: - First-Run Coach Card

    private func showFirstRunCoachIfNeeded() {
        guard !settings.hasSeenFirstRunCoach else {
            return
        }
        coachCard.show(modifier: settings.triggerModifier) { [weak self] in
            self?.settings.hasSeenFirstRunCoach = true
        }
    }

    // MARK: - Status Item & Minimal Menu

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        updateStatusItemIcon()
    }

    private func updateStatusItemIcon() {
        guard let button = statusItem?.button else {
            return
        }

        let hasAX = PermissionManager.shared.hasAccessibility
        let symbolName = hasAX ? "arrowshape.turn.up.left.fill" : "exclamationmark.bubble"
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "ReplyDart")?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
        button.appearsDisabled = !hasAX
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let hasAX = PermissionManager.shared.hasAccessibility
        let statusTitle: String
        if !hasAX {
            statusTitle = L10n.text(ko: "손쉬운 사용 권한 필요", en: "Accessibility Permission Needed")
        } else {
            statusTitle = L10n.text(
                ko: "활성 (\(settings.triggerModifier.displayName))",
                en: "Active (\(settings.triggerModifier.displayName))"
            )
        }

        let header = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        if !hasAX {
            let permItem = NSMenuItem(
                title: L10n.text(ko: "손쉬운 사용 권한 설정 열기…", en: "Open Accessibility Settings…"),
                action: #selector(openPermissionWindow),
                keyEquivalent: ""
            )
            permItem.target = self
            menu.addItem(permItem)
        }

        menu.addItem(.separator())

        let currentModifier = settings.triggerModifier
        for mode in TriggerModifier.allCases {
            let item = NSMenuItem(
                title: mode.displayName,
                action: #selector(selectTriggerModifier(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == currentModifier) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let launchAtLoginItem = NSMenuItem(
            title: L10n.text(ko: "로그인 시 자동 실행", en: "Launch at Login"),
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        launchAtLoginItem.target = self
        launchAtLoginItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        menu.addItem(launchAtLoginItem)

        let quitItem = NSMenuItem(
            title: L10n.text(ko: "ReplyDart 종료", en: "Quit ReplyDart"),
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Permission Polling

    private func startPermissionPolling() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else {
                    return
                }
                if PermissionManager.shared.hasAccessibility {
                    self.handlePermissionGranted()
                }
            }
        }
    }

    private func handlePermissionGranted() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
        if !dragMonitor.isTapRunning {
            _ = dragMonitor.start()
        }
        updateStatusItemIcon()
        PermissionManager.shared.closePermissionWindow()
        showFirstRunCoachIfNeeded()
    }

    // MARK: - Actions

    @objc private func openPermissionWindow() {
        startPermissionPolling()
        PermissionManager.shared.showPermissionWindow { [weak self] in
            self?.handlePermissionGranted()
        }
    }

    @objc private func selectTriggerModifier(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
            let mode = TriggerModifier(rawValue: raw)
        else {
            return
        }
        settings.triggerModifier = mode
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSSound.beep()
        }
    }

    @objc private func quitApp() {
        coachCard.dismiss(notify: false)
        dragMonitor.stop()
        NSApp.terminate(nil)
    }
}
