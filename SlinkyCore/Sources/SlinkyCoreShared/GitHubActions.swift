import Foundation

/// What Slinky needs to know to send secrets to GitHub Actions: which repository, and which names GitHub takes.
public enum GitHubActions {
    /// "owner/name" from a git remote (https, ssh or git@), with the server in front when it isn't github.com.
    /// Never keeps a username or token that's part of the address.
    public static func repository(fromRemote remote: String) -> String? {
        var text = remote.trimmingCharacters(in: .whitespacesAndNewlines)
        let host: String, path: String
        if let scheme = text.range(of: "://") {
            text = String(text[scheme.upperBound...])
            guard let slash = text.firstIndex(of: "/") else { return nil }
            let server = text[..<slash].split(separator: "@").last.map(String.init) ?? ""
            host = server.split(separator: ":").first.map(String.init) ?? ""
            path = String(text[text.index(after: slash)...])
        } else {
            guard let colon = text.firstIndex(of: ":") else { return nil }
            host = text[..<colon].split(separator: "@").last.map(String.init) ?? ""
            path = String(text[text.index(after: colon)...])
        }
        var parts = path.split(separator: "/").map(String.init)
        guard parts.count == 2, !host.isEmpty else { return nil }
        if parts[1].hasSuffix(".git") { parts[1].removeLast(4) }
        guard isRepository(parts.joined(separator: "/")) else { return nil }
        let github = ["github.com", "ssh.github.com", "www.github.com"].contains(host.lowercased())
        return (github ? "" : host.lowercased() + "/") + parts.joined(separator: "/")
    }

    /// "owner/name", or "server/owner/name".
    public static func isRepository(_ text: String) -> Bool {
        text.range(of: #"^([A-Za-z0-9._-]+/)?[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil && !text.hasPrefix("-")
    }

    /// GitHub takes letters, numbers and underscores, not starting with a number or with GITHUB_.
    public static func acceptsName(_ name: String) -> Bool {
        name.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil && !name.uppercased().hasPrefix("GITHUB_")
    }
}
