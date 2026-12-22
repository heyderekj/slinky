import SlinkyCoreShared
import SwiftUI

/// Project › Share › Hand Off to Client…: the client's key names as a list to send them, a box to check as each
/// key is replaced, and one button that removes everything of theirs from Slinky. Names only, throughout.
struct HandoffSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let projectID: UUID
    @State private var message: String?
    @State private var confirmRemove = false

    private var project: Project? { model.document.projects.first { $0.id == projectID } }

    var body: some View {
        let handoff = model.handoff(for: projectID)
        let groups = model.document.handoffGroups(handoff)
        let keys = groups.flatMap(\.toReplace)
        let left = keys.filter { !handoff.done.contains($0.id) }.count
        VStack(alignment: .leading, spacing: 14) {
            Text("Hand Off \(project?.name ?? "")").font(.title3.weight(.semibold)).lineLimit(1).truncationMode(.middle)
            Text("Send your client the list of key names, check off each key once it's been replaced, then remove their things from Slinky. The list never includes a value.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            HStack {
                Text(keys.isEmpty ? "No keys to replace" : "\(keys.count - left) of \(keys.count) replaced")
                    .font(.headline)
                    .monospacedDigit()
                Spacer()
                includeMenu(handoff)
            }

            list(groups, handoff: handoff, outside: model.placesOutside(handoff))

            if let message { Text(message).font(.callout).foregroundStyle(.secondary) }

            HStack {
                Button("Remove from Slinky…", role: .destructive) { confirmRemove = true }.glassButton()
                Spacer()
                Button("Copy List") { copy(groups, handoff) }.glassButton()
                Button("Save List…") { save(groups, handoff) }.glassButton()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).glassProminentButton()
            }
            .dialogButtons()
        }
        .padding(22)
        .frame(width: 600, height: min(600, 380 + CGFloat(keys.count) * 48))
        .onExitCommand { dismiss() }
        .confirmationDialog("Remove \(project?.name ?? "this client") from Slinky?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) {
                dismiss()
                model.removeHandedOff(handoff)
            }
        } message: {
            Text(removal(groups, left: left, handoff))
        }
    }

    /// What removing does, and what it doesn't.
    private func removal(_ groups: [HandoffGroup], left: Int, _ handoff: Handoff) -> String {
        var lines: [String] = []
        if left > 0 { lines.append("\(counted(left, "item")) \(left == 1 ? "isn't" : "aren't") checked off as replaced yet.") }
        let names = groups.filter { $0.project != nil }.map(\.title)
        let items = groups.filter { $0.project == nil }.flatMap(\.entries).count
        lines.append("\(names.formatted(.list(type: .and)))\(items > 0 ? " and \(counted(items, "other item"))" : "") will move to Recently Deleted for 30 days.")
        lines.append("This doesn't turn off any keys. Files in the project folder, hosts and backups you made keep their copies.")
        let going = handoff.projects.union([handoff.id])
        if model.document.projects.contains(where: { going.contains($0.id) && $0.sharing != nil }) {
            lines.append("People you shared a project with keep theirs too.")
        }
        return lines.joined(separator: " ")
    }

    // MARK: The list

    private func list(_ groups: [HandoffGroup], handoff: Handoff, outside: [UUID: [String]]) -> some View {
        List {
            ForEach(groups) { group in
                Section {
                    HStack {
                        Text(group.title).font(.headline).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if let id = group.project, id != projectID {
                            leaveOut(group.title) { $0.projects.remove(id) }
                        }
                    }
                    .padding(.top, 6)
                    .listRowSeparator(.hidden)
                    ForEach(group.toReplace) { entry in
                        row(entry, handoff: handoff, outside: outside[entry.id] ?? [], removable: group.project == nil)
                    }
                    if !group.settings.isEmpty {
                        Text("Public settings, nothing to replace: \(group.settings.map(\.name).joined(separator: ", "))")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                    }
                    if group.entries.isEmpty { Text("No variables saved.").foregroundStyle(.secondary) }
                }
            }
        }
        .frame(minHeight: 110)
    }

    private func row(_ entry: HandoffEntry, handoff: Handoff, outside: [String], removable: Bool) -> some View {
        HStack(spacing: 10) {
            Toggle(isOn: Binding(get: { handoff.done.contains(entry.id) }, set: { on in
                model.updateHandoff(projectID) { if on { $0.done.insert(entry.id) } else { $0.done.remove(entry.id) } }
            })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name).font(.system(.body, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                    Text([entry.detail, entry.service].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    if !outside.isEmpty {
                        Text("The same value is also in \(outside.prefix(3).formatted(.list(type: .and)))\(outside.count > 3 ? " and more" : "").")
                            .font(.caption).foregroundStyle(Color.attention).lineLimit(2)
                    }
                }
            }
            .help("Check this once it's been replaced")
            Spacer(minLength: 8)
            if let page = entry.page, let url = URL(string: page), let service = entry.service {
                Button("Open \(service)") { NSWorkspace.shared.open(url) }
                    .controlSize(.small)
                    .help("Opens \(service), where a new one is made and the old one is turned off")
            }
            if removable { leaveOut(entry.name) { $0.items.remove(entry.id) } }
        }
        .padding(.vertical, 2)
    }

    private func leaveOut(_ name: String, _ edit: @escaping (inout Handoff) -> Void) -> some View {
        Button { model.updateHandoff(projectID, edit) } label: { Image(systemName: "minus.circle") }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Leave \(name) out of this handoff")
            .accessibilityLabel("Leave \(name) out")
    }

    // MARK: Adding what else is theirs

    private func includeMenu(_ handoff: Handoff) -> some View {
        let doc = model.document
        let projects = doc.projects.filter { $0.id != projectID && !handoff.projects.contains($0.id) }
        let keys = doc.keys.filter { !handoff.items.contains($0.id) }
        let codes = doc.codeSets.filter { !handoff.items.contains($0.id) }
        let kept = doc.kept.filter { !handoff.items.contains($0.id) }
        let files = doc.secretFiles.filter { !handoff.items.contains($0.id) }
        return Menu("Add What Else Is Theirs") {
            submenu("Projects", projects.map { ($0.id, $0.name) }) { id in { $0.projects.insert(id) } }
            submenu("Keys & Tokens", keys.map { ($0.id, $0.name) }) { id in { $0.items.insert(id) } }
            submenu("Recovery Codes", codes.map { ($0.id, $0.account) }) { id in { $0.items.insert(id) } }
            submenu("Recovery Keys", kept.map { ($0.id, $0.label) }) { id in { $0.items.insert(id) } }
            submenu("Files", files.map { ($0.id, $0.name) }) { id in { $0.items.insert(id) } }
        }
        .fixedSize()
        .disabled(projects.isEmpty && keys.isEmpty && codes.isEmpty && kept.isEmpty && files.isEmpty)
        .help("Add another project, key, set of codes or file that belongs to this client")
    }

    @ViewBuilder
    private func submenu(_ title: String, _ items: [(UUID, String)], _ add: @escaping (UUID) -> (inout Handoff) -> Void) -> some View {
        if !items.isEmpty {
            Menu(title) {
                ForEach(items, id: \.0) { id, name in
                    Button(name) { model.updateHandoff(projectID, add(id)) }
                }
            }
        }
    }

    // MARK: Sending it

    private func text(_ groups: [HandoffGroup], _ handoff: Handoff) -> String {
        HandoffText.make(title: project?.name ?? "Project", groups: groups, done: handoff.done,
                         date: Date.now.formatted(date: .long, time: .omitted))
    }

    private func copy(_ groups: [HandoffGroup], _ handoff: Handoff) {
        Clipboard.copy(text(groups, handoff), clearAfter: Double(Preferences.shared.clipboardSeconds))
        message = "Copied the list. \(AppModel.clipboardNote)"
    }

    private func save(_ groups: [HandoffGroup], _ handoff: Handoff) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = HandoffText.fileName(project?.name ?? "Project")
        panel.message = "This list has names only, with no values."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try text(groups, handoff).write(to: url, atomically: true, encoding: .utf8)
            message = "Saved \(url.lastPathComponent)."
        } catch {
            message = "Couldn't save \(url.lastPathComponent)."
        }
    }
}
