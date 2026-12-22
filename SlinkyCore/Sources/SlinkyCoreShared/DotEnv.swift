import Foundation

public struct DotEnvLine: Equatable, Hashable, Sendable {
    public var name: String
    public var value: String
    /// The nearest `# comment` above this line, used as a group heading ("# Payments").
    public var group: String?
    /// What the file says about this variable: the comment after its value, or the one directly above it.
    public var note: String?

    public init(name: String, value: String, group: String? = nil, note: String? = nil) {
        self.name = name
        self.value = value
        self.group = group
        self.note = note
    }

    /// Values that ship to the browser anyway are plain config, not secrets.
    public var isPlain: Bool { DotEnv.isPlainName(name) }
}

public enum DotEnv {
    /// Parses .env text. Handles `export`, single, double and backtick quotes (a quoted value can run over several
    /// lines, like a PEM key), `\"` inside double quotes, inline `# comments`, and blank lines. When a name appears
    /// twice, both lines come back; callers that build one value per name keep the last.
    public static func parse(_ text: String) -> [DotEnvLine] {
        var out: [DotEnvLine] = []
        var group: String?
        var above: [String] = []   // comment lines since the last blank line or variable
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        var i = 0
        while i < lines.count {
            defer { i += 1 }
            var line = cleaned(lines[i])
            if line.isEmpty { above = []; continue }
            if line.hasPrefix("#") {
                let heading = line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                group = heading.isEmpty ? group : heading
                // A commented-out variable isn't about the next one, and may hold a value.
                if heading.range(of: #"^(export\s+)?[A-Za-z_][A-Za-z0-9_]*\s*="#, options: .regularExpression) == nil {
                    above.append(heading.trimmingCharacters(in: CharacterSet(charactersIn: " -=*~_#")))   // "---- Payments ----"
                }
                continue
            }
            defer { above = [] }
            if line.hasPrefix("export ") { line = String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces) }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let name = line[..<eq].trimmingCharacters(in: .whitespaces)
            guard name.range(of: #"^[A-Za-z_][A-Za-z0-9_]*$"#, options: .regularExpression) != nil else { continue }
            let afterEquals = line[line.index(after: eq)...]
            let raw = afterEquals.trimmingCharacters(in: .whitespaces)
            // `NAME= # comment` is an empty value with a comment, but `NAME=#fff` is a value.
            let isBlank = raw.hasPrefix("#") && afterEquals.first?.isWhitespace == true
            var value = isBlank ? "" : unquote(raw)
            var comment = isBlank ? raw : inlineComment(raw)
            // A quote that doesn't close on this line: the value goes on, line by line and as written, until it does.
            // If the file ends first, or the next variable starts, it was a stray quote: keep the one-line reading.
            if let quote = raw.first, quote == "\"" || quote == "'" || quote == "`",
               closingQuote(in: raw.dropFirst(), quote) == nil {
                var body = String(raw.dropFirst())
                var j = i + 1
                while j < lines.count {
                    if let close = closingQuote(in: Substring(lines[j]), quote) {
                        body += "\n" + lines[j][..<close]
                        value = quote == "\"" ? unescaped(body) : body
                        comment = commentStart(lines[j][lines[j].index(after: close)...])
                        i = j
                        break
                    }
                    // The next variable starts before the quote closed: a stray quote, not a long value.
                    if lines[j].range(of: #"^\s*(export\s+)?[A-Za-z_][A-Za-z0-9_]*\s*="#, options: .regularExpression) != nil { break }
                    body += "\n" + lines[j]
                    j += 1
                }
            }
            let inline = comment.map { $0.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces) } ?? ""
            let note = ImportedNote.clean(inline.isEmpty ? above.joined(separator: "\n") : inline, value: value)
            out.append(DotEnvLine(name: name, value: value, group: group, note: note))
        }
        return out
    }

    /// Names only, for .env.example files. Each name once, in order.
    public static func names(_ text: String) -> [String] {
        var seen = Set<String>()
        return parse(text).map(\.name).filter { seen.insert($0).inserted }
    }

    /// Zero-width spaces, joiners and byte-order marks, removed by Unicode scalar (a joiner merges into the
    /// character before it, so filtering characters misses it).
    public static func withoutInvisibles(_ text: String) -> String {
        let invisible: Set<UInt32> = [0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF]
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: text.unicodeScalars.filter { !invisible.contains($0.value) })
        return String(scalars)
    }

    /// What people actually paste: a line copied from a chat or a doc can carry invisible characters, a shell
    /// prompt, or the backticks and quotes it was shown in. A variable name can't start with any of those.
    static func cleaned(_ raw: String) -> String {
        var line = withoutInvisibles(raw).trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("$ ") { line = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces) }
        while let first = line.first, ["`", "\"", "'", "“", "‘"].contains(first), line.count > 2 {
            let closing: Character = first == "“" ? "”" : first == "‘" ? "’" : first
            guard line.last == closing else { break }
            line = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }
        return line
    }

    public static func isPlainName(_ name: String) -> Bool {
        let publicPrefixes = ["NEXT_PUBLIC_", "VITE_", "PUBLIC_", "EXPO_PUBLIC_", "NUXT_PUBLIC_", "GATSBY_", "REACT_APP_"]
        return publicPrefixes.contains { name.hasPrefix($0) }
    }

    /// Renders lines back to .env text (used for "Copy as .env" on purpose, never written to disk by Slinky).
    /// A value with a newline is quoted and written with `\n`, so it stays one line and reads back the same.
    public static func render(_ lines: [(String, String)]) -> String {
        lines.map { name, value in
            let needsQuotes = value.contains { $0 == " " || $0 == "#" || $0 == "\"" || $0 == "'" || $0.isNewline }
            let escaped = value.replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n")
            return "\(name)=" + (needsQuotes ? "\"\(escaped)\"" : value)
        }.joined(separator: "\n")
    }

    private static func unquote(_ raw: String) -> String {
        let v = raw.trimmingCharacters(in: .whitespaces)
        if let first = v.first, first == "\"" || first == "'" || first == "`" {
            let body = v.dropFirst()
            if let close = closingQuote(in: body, first) {
                let inner = String(body[..<close])
                return first == "\"" ? unescaped(inner) : inner
            }
            return String(body)
        }
        // Unquoted: an inline comment starts at " #".
        if let hash = v.range(of: " #") { return String(v[..<hash.lowerBound]).trimmingCharacters(in: .whitespaces) }
        return v
    }

    /// The `# comment` after a value on the same line, with its `#`.
    private static func inlineComment(_ raw: String) -> String? {
        if let first = raw.first, first == "\"" || first == "'" || first == "`" {
            let body = raw.dropFirst()
            return closingQuote(in: body, first).flatMap { commentStart(body[body.index(after: $0)...]) }
        }
        return raw.range(of: " #").map { String(raw[raw.index(after: $0.lowerBound)...]) }
    }

    /// What follows a closing quote, when it's a comment.
    private static func commentStart(_ rest: Substring) -> String? {
        let rest = rest.trimmingCharacters(in: .whitespaces)
        return rest.hasPrefix("#") ? rest : nil
    }

    /// Where a quoted value ends: the first matching quote, skipping `\"` inside double quotes.
    private static func closingQuote(in text: Substring, _ quote: Character) -> Substring.Index? {
        var escaped = false
        for i in text.indices {
            let c = text[i]
            if quote == "\"", c == "\\", !escaped { escaped = true; continue }
            if c == quote, !escaped { return i }
            escaped = false
        }
        return nil
    }

    /// Double-quoted values: `\n` is a newline and `\"` a quote, as dotenv reads them.
    private static func unescaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "\\\"", with: "\"")
    }
}
