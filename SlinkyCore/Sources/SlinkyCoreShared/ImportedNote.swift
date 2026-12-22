import Foundation

/// Text from someone's file on its way to becoming an item's note. Notes are shown in the open, and secrets do end
/// up in comments (an old key, a commented-out line), so anything that looks like it holds one is left behind.
public enum ImportedNote {
    static let limit = 2_000   // the note field's own limit

    /// The text, tidied, or nil when there's nothing to say or it may hold a secret. `value` is the item's own.
    public static func clean(_ text: String?, value: String = "") -> String? {
        guard let note = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              note.contains(where: \.isLetter), !holdsSecret(note) else { return nil }
        if value.count >= 6, note.contains(value) { return nil }
        return String(note.prefix(limit))
    }

    static func holdsSecret(_ text: String) -> Bool {
        if Detector.isWalletSeed(text) || RecoveryCodes.extract(text, minimum: 2).contains(where: { $0.contains(where: \.isNumber) }) { return true }
        if text.range(of: #"\b(password|passwd|passcode|pwd|pin)\s*[:=]"#, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        let quotes = CharacterSet(charactersIn: "\"'`“”‘’()<>[]{},;.")
        for word in text.split(whereSeparator: \.isWhitespace) {
            // The word as it is (a database URL), and its parts ("KEY=sk-…", "key:sk-…").
            for part in [word] + word.split(whereSeparator: { $0 == "=" || $0 == ":" }) {
                let part = String(part).trimmingCharacters(in: quotes)
                guard part.count >= 8 else { continue }
                switch Detector.detect(part)?.kind {
                case .apiKey, .recoveryKey, .setupKey: return true
                default: break
                }
                // No service Slinky knows, but long and random: a run of mixed letters and digits, or a UUID.
                // Web addresses (they have a dot) often carry an account id, which is fine.
                if !part.contains("."),
                   part.range(of: #"(?=[A-Za-z]*\d)(?=\d*[A-Za-z])[A-Za-z0-9]{16,}|[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}"#,
                              options: .regularExpression) != nil { return true }
            }
        }
        return false
    }
}
