import Foundation

/// Identifies localized macOS Messages inline Reply actions in both Catalyst AX custom action strings
/// (`Name:답장…\nTarget:0x0\nSelector:(null)`) and AXMenuItem titles (`답장…` / `Reply…`).
enum ReplyActionMatcher {
    private static let localizedReplyKeywords: Set<String> = [
        "답장",
        "reply",
        "返信",
        "回复",
        "回覆",
        "responder",
        "répondre",
        "antworten",
        "rispondi",
        "ответить",
        "odpowiedz",
        "yanıtla",
        "trả lời",
        "balas",
        "ตอบกลับ",
        "beantwoorden",
        "svara",
        "svar",
        "vastaa",
    ]

    /// Extracts the human-readable action title from a Catalyst custom action descriptor or plain menu title.
    static func extractTitle(from rawActionName: String) -> String {
        if rawActionName.hasPrefix("Name:") {
            let afterPrefix = rawActionName.dropFirst("Name:".count)
            if let newlineIdx = afterPrefix.firstIndex(of: "\n") {
                return String(afterPrefix[..<newlineIdx])
            }
            return String(afterPrefix)
        }
        return rawActionName
    }

    /// Normalizes an action title by trimming whitespace and trailing ellipses (`…`, `...`).
    static func normalizeTitle(_ title: String) -> String {
        var trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("…") || trimmed.hasSuffix(".") {
            trimmed.removeLast()
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Returns `true` if `rawActionName` represents the native inline Reply action (excluding unrelated items like "View Reply").
    static func isReplyActionName(_ rawActionName: String) -> Bool {
        let extracted = extractTitle(from: rawActionName)
        let normalized = normalizeTitle(extracted)
        return localizedReplyKeywords.contains(normalized)
    }

    /// Finds the first raw AX action name matching native Reply.
    static func findReplyAction(in actionNames: [String]) -> String? {
        actionNames.first {
            isReplyActionName($0)
        }
    }
}
