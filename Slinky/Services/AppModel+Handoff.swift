import Foundation
import SlinkyCoreShared

/// Handing a project over to a client: what's theirs, what's been replaced, and removing it all from Slinky.
extension AppModel {
    /// The handoff started from this project, or a fresh one. Saved with the first change to it.
    func handoff(for projectID: UUID) -> Handoff {
        document.handoffList.first { $0.id == projectID } ?? Handoff(project: projectID)
    }

    func updateHandoff(_ projectID: UUID, _ edit: (inout Handoff) -> Void) {
        var handoff = handoff(for: projectID)
        edit(&handoff)
        change { doc in
            if let i = doc.handoffList.firstIndex(where: { $0.id == projectID }) { doc.handoffList[i] = handoff }
            else { doc.handoffList.append(handoff) }
        }
    }

    /// Everything in the handoff goes to Recently Deleted as one step that Undo takes back.
    @discardableResult
    func removeHandedOff(_ handoff: Handoff) -> Bool {
        guard let project = document.projects.first(where: { $0.id == handoff.id }) else { return false }
        let groups = document.handoffGroups(handoff)
        let count = groups.reduce(0) { $0 + $1.entries.count }
        let ids = groups.flatMap { [$0.project].compactMap { $0 } + $0.entries.map(\.id) }
        // Everything else that went with it: other projects, and library items one by one.
        let others = groups.reduce(0) { $0 + ($1.project == nil ? $1.entries.count : $1.project == project.id ? 0 : 1) }
        let what = others == 0 ? "\(project.name). It's" : "\(project.name) and \(counted(others, "other item")). They're"
        let saved = change("Removed \(what) in Recently Deleted for 30 days.", undo: .records(name: "Remove Client"),
                           activity: ActivityEntry(action: .handedOff, names: [project.name], detail: "\(counted(count, "item")), by name", itemIDs: ids),
                           toastStyle: .removed) { doc in
            doc.trashHandoff(handoff)
        }
        selection = .library(.all)
        librarySelection = nil
        return saved
    }

    /// Where else each included value is saved, outside the handoff: replacing the key changes those too.
    /// Compared in memory while unlocked. For the sheet only: never in the list that's sent to a client.
    func placesOutside(_ handoff: Handoff) -> [UUID: [String]] {
        let projectIDs = handoff.projects.union([handoff.id])
        var outside: [String: [String]] = [:]
        for k in document.keys where !handoff.items.contains(k.id) { outside[k.value, default: []].append(k.name) }
        for k in document.kept where !handoff.items.contains(k.id) { outside[k.value, default: []].append(k.label) }
        for p in document.projects where !projectIDs.contains(p.id) {
            for v in p.variables where !v.isPlain {
                for value in Set(v.values.values) { outside[value, default: []].append(p.name) }
            }
        }
        var out: [UUID: [String]] = [:]
        func look(_ id: UUID, _ values: [String]) {
            // Short values match by chance ("true").
            let found = Set(values.filter { $0.count >= LeakScanner.minLength }.flatMap { outside[$0] ?? [] })
            if !found.isEmpty { out[id] = found.sorted() }
        }
        for p in document.projects where projectIDs.contains(p.id) {
            for v in p.variables where !v.isPlain { look(v.id, Array(v.values.values)) }
        }
        for k in document.keys where handoff.items.contains(k.id) { look(k.id, [k.value]) }
        for k in document.kept where handoff.items.contains(k.id) { look(k.id, [k.value]) }
        return out
    }
}
