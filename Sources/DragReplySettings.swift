import CoreGraphics
import Foundation

/// Lightweight Korean/English localization helper based on macOS preferred language.
enum L10n {
    static var isKorean: Bool {
        Locale.preferredLanguages.first?.hasPrefix("ko") == true
    }

    static func text(ko: String, en: String) -> String {
        isKorean ? ko : en
    }
}

/// Modifier key required to click a message bubble and immediately enter native Reply mode.
enum TriggerModifier: String, CaseIterable, Sendable {
    case command
    case option
    case control

    private static let relevantModifiers: CGEventFlags = [
        .maskCommand,
        .maskAlternate,
        .maskControl,
        .maskShift,
    ]

    var displayName: String {
        switch self {
        case .command:
            return L10n.text(ko: "⌘ Command + 클릭", en: "⌘ Command + Click")
        case .option:
            return L10n.text(ko: "⌥ Option + 클릭", en: "⌥ Option + Click")
        case .control:
            return L10n.text(ko: "⌃ Control + 클릭", en: "⌃ Control + Click")
        }
    }

    var keySymbolLabel: String {
        switch self {
        case .command:
            return "⌘ Command"
        case .option:
            return "⌥ Option"
        case .control:
            return "⌃ Control"
        }
    }

    func isSatisfied(by flags: CGEventFlags) -> Bool {
        let active = flags.intersection(Self.relevantModifiers)
        switch self {
        case .command:
            return active == .maskCommand
        case .option:
            return active == .maskAlternate
        case .control:
            return active == .maskControl
        }
    }
}

/// Persistent settings for ReplyDart.
final class DragReplySettings {
    enum Keys {
        static let triggerModifier = "ReplyDart.triggerModifier"
        static let hasSeenFirstRunCoach = "ReplyDart.hasSeenFirstRunCoach"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var triggerModifier: TriggerModifier {
        get {
            guard let raw = defaults.string(forKey: Keys.triggerModifier),
                let parsed = TriggerModifier(rawValue: raw)
            else {
                return .command
            }
            return parsed
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.triggerModifier)
        }
    }

    var hasSeenFirstRunCoach: Bool {
        get {
            defaults.bool(forKey: Keys.hasSeenFirstRunCoach)
        }
        set {
            defaults.set(newValue, forKey: Keys.hasSeenFirstRunCoach)
        }
    }
}
