import Foundation

/// Handing a project over to a client: what belongs to them, and which keys have been replaced so far. Ids and
/// dates only. It lives in this vault and is never part of a shared project.
public struct Handoff: Codable, Identifiable, Hashable, Sendable {
    /// The project it started from.
    public var id: UUID
    /// Other projects that belong to the same client.
    public var projects: Set<UUID>
    /// Library items (keys, codes, recovery keys, files) that belong to the same client.
    public var items: Set<UUID>
    /// Variables and items the person has checked off as replaced.
    public var done: Set<UUID>
    /// When it last changed, for sync.
    public var modified: Date

    public init(project: UUID, now: Date = .now) {
        self.id = project
        self.projects = []
        self.items = []
        self.done = []
        self.modified = now
    }
}

/// One line of a handoff list: a name, where it applies and where to replace it. Never a value.
public struct HandoffEntry: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// "Local, Production" for a variable, "Recovery codes" for a set of codes.
    public var detail: String
    /// The service it's managed at, when Slinky knows.
    public var service: String?
    /// That service's page for making a new one.
    public var page: String?
    /// Public settings are listed, but there's nothing to replace.
    public var isPublic: Bool
}

public struct HandoffGroup: Identifiable, Hashable, Sendable {
    /// The project's id, or nil for library items.
    public var project: UUID?
    public var title: String
    public var entries: [HandoffEntry]
    public var id: String { project?.uuidString ?? "library" }

    public var toReplace: [HandoffEntry] { entries.filter { !$0.isPublic } }
    public var settings: [HandoffEntry] { entries.filter(\.isPublic) }
}

extension VaultDocument {
    public var handoffList: [Handoff] {
        get { handoffs ?? [] }
        set { handoffs = newValue.isEmpty ? nil : newValue }
    }

    /// Everything in a handoff, by name: the project it started from, any others, then library items.
    public func handoffGroups(_ handoff: Handoff) -> [HandoffGroup] {
        var groups: [HandoffGroup] = []
        let chosen = projects.filter { $0.id == handoff.id } + projects.filter { $0.id != handoff.id && handoff.projects.contains($0.id) }
        for project in chosen {
            groups.append(HandoffGroup(project: project.id, title: project.name, entries: project.variables.map { v in
                let environments = AppEnvironment.allCases.filter { v.value(in: $0) != nil }.map(\.title).joined(separator: ", ")
                return Self.entry(v.id, v.name, environments, service: v.service, provider: v.provider, link: v.link, isPublic: v.isPlain)
            }))
        }
        var items: [HandoffEntry] = []
        for k in keys where handoff.items.contains(k.id) {
            items.append(Self.entry(k.id, k.name, "Key", service: k.service, provider: k.provider, link: k.link))
        }
        for c in codeSets where handoff.items.contains(c.id) {
            items.append(Self.entry(c.id, c.account, "Recovery codes", service: c.service, link: c.link))
        }
        for k in kept where handoff.items.contains(k.id) {
            items.append(Self.entry(k.id, k.label, k.kind.title, service: k.service, provider: k.from, link: k.link))
        }
        for f in secretFiles where handoff.items.contains(f.id) {
            items.append(Self.entry(f.id, f.name, f.kind.title, service: f.service, link: f.link))
        }
        if !items.isEmpty { groups.append(HandoffGroup(project: nil, title: "Keys, codes and files", entries: items)) }
        return groups
    }

    private static func entry(_ id: UUID, _ name: String, _ detail: String, service: String?, provider: String? = nil,
                              link: String?, isPublic: Bool = false) -> HandoffEntry {
        let known = service.flatMap(ServiceCatalog.service(id:)) ?? ServiceCatalog.match(name: name, provider: provider, link: link)
        return HandoffEntry(id: id, name: name, detail: detail, service: known?.name,
                            page: known.flatMap { $0.tokenURL ?? $0.domains.first.map { "https://\($0)" } }, isPublic: isPublic)
    }

    /// Moves everything in a handoff to Recently Deleted. Returns the ids of what moved.
    @discardableResult
    public mutating func trashHandoff(_ handoff: Handoff, now: Date = .now) -> [UUID] {
        var moved: [TrashedItem] = []
        let goingProjects = handoff.projects.union([handoff.id])
        moved += projects.filter { goingProjects.contains($0.id) }.map(TrashedItem.project)
        moved += keys.filter { handoff.items.contains($0.id) }.map(TrashedItem.key)
        moved += codeSets.filter { handoff.items.contains($0.id) }.map(TrashedItem.codes)
        moved += kept.filter { handoff.items.contains($0.id) }.map(TrashedItem.kept)
        moved += secretFiles.filter { handoff.items.contains($0.id) }.map(TrashedItem.file)
        projects.removeAll { goingProjects.contains($0.id) }
        keys.removeAll { handoff.items.contains($0.id) }
        codeSets.removeAll { handoff.items.contains($0.id) }
        kept.removeAll { handoff.items.contains($0.id) }
        secretFiles.removeAll { handoff.items.contains($0.id) }
        trashed.insert(contentsOf: moved.map { TrashEntry($0, deletedAt: now) }, at: 0)
        return moved.map(\.itemID)
    }

    /// Forgets handoffs whose project is gone for good (not just in Recently Deleted).
    mutating func pruneHandoffs() {
        guard handoffs != nil else { return }
        let ids = allIDs
        handoffList.removeAll { !ids.contains($0.id) }
    }
}

public enum HandoffText {
    /// The list as plain text, to send to the client: names, services and pages, with a box to check for each.
    /// Never a value, a note, a username or a saved link, since any of those could hold something private.
    public static func make(title: String, groups: [HandoffGroup], done: Set<UUID>, date: String) -> String {
        var out = ["\(title) handoff", "Prepared \(date)", "", "This list has names only. No keys or passwords are in it.", ""]
        for group in groups {
            out += [group.title, String(repeating: "-", count: group.title.count)]
            for e in group.toReplace {
                out.append("[\(done.contains(e.id) ? "x" : " ")] \(e.name)" + (e.detail.isEmpty ? "" : " (\(e.detail))"))
                if let service = e.service { out.append("    \(service)" + (e.page.map { ": \($0)" } ?? "")) }
            }
            if !group.settings.isEmpty {
                out.append("Public settings, nothing to replace: " + group.settings.map(\.name).joined(separator: ", "))
            }
            if group.entries.isEmpty { out.append("Nothing saved.") }
            out.append("")
        }
        out += ["To replace each one", "-------------------",
                "1. Make a new one in your own account with the service.",
                "2. Put it wherever your site or app runs, and check that everything still works.",
                "3. Turn off the old one at the service.", ""]
        return out.joined(separator: "\n")
    }

    /// A file name for the saved list, without characters Finder doesn't allow.
    public static func fileName(_ title: String) -> String {
        let clean = title.components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.newlines)).joined(separator: "-")
        return "\(clean) handoff.txt"
    }
}
