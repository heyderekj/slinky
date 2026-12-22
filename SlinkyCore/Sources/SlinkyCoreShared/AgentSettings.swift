import Foundation

/// Where AI tools keep their settings, including the MCP server entries people paste keys into.
public enum AgentSettings {
    /// Settings for every project, relative to the home folder. Codex's auth.json isn't here: that's where Codex
    /// keeps its own sign-in, not something pasted into a settings file.
    public static let homeFiles: [(tool: String, path: String)] = [
        ("Claude Code", ".claude.json"),
        ("Claude Code", ".claude/settings.json"),
        ("Claude", "Library/Application Support/Claude/claude_desktop_config.json"),
        ("Cursor", ".cursor/mcp.json"),
        ("Cursor", "Library/Application Support/Cursor/User/settings.json"),
        ("Codex", ".codex/config.toml"),
    ]

    /// The copy Slinky makes next to a settings file before its first change to it. It can hold an old key too.
    public static let backupSuffix = ".slinky-backup"

    private static let projectFiles: [(tool: String, suffix: String)] = [
        ("Claude Code", "/.mcp.json"),
        ("Claude Code", "/.claude/settings.json"),
        ("Claude Code", "/.claude/settings.local.json"),
        ("Cursor", "/.cursor/mcp.json"),
        ("Codex", "/.codex/config.toml"),
    ]

    /// The tool a file inside a project is settings for, if it is one.
    public static func tool(forProjectFile path: String) -> String? {
        projectFiles.first { path.hasSuffix($0.suffix) }?.tool
    }
}
