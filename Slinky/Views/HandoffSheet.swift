import SlinkyCoreShared
import SwiftUI

/// Project › Share › Hand Off to Client…: the client's key names as a list to send them, a box to check as each
/// key is replaced, and one button that removes everything of theirs from Slinky. Names only, throughout.
struct HandoffSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let projectID: UUID
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var message: String?
    @State private var confirmRemove = false

    private var project: Project? { model.document.projects.first { $0.id == projectID } }

    var body: some View {
        let handoff = model.handoff(for: projectID)
        let groups = model.document.handoffGroups(handoff)
        let keys = groups.flatMap(\.toReplace)
        let left = keys.filter { !handoff.done.contains($0.id) }.count
        let outside = model.placesOutside(handoff)
        let ideal = idealHeight(groups, outside: outside.count)
        VStack(spacing: 0) {
            SheetHero(project: project?.name ?? "", title: "Hand Off \(project?.name ?? "")",
                      detail: "Send your client the list of keys, check off each one once it's replaced, then remove their things from Slinky. The list has names only, never values.") {
                SymbolTile(symbol: "person")
            }
            VStack(alignment: .leading, spacing: 14) {
                progress(total: keys.count, left: left, handoff)
                list(groups, handoff: handoff, outside: outside, fits: ideal <= Self.maxHeight)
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
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 22)
        }
        .heroSheetFrame(width: 600, height: min(Self.maxHeight, ideal))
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

    /// As tall as the list needs. The sheet stops at `maxHeight`, a size that fits a small MacBook; longer lists scroll.
    private static let maxHeight: CGFloat = 680
    /// How much of a long list's bottom edge fades out.
    private static let fade: CGFloat = 28
    private func idealHeight(_ groups: [HandoffGroup], outside: Int) -> CGFloat {
        let rows = groups.reduce(CGFloat(0)) { h, g in
            h + CGFloat(g.toReplace.count) * 49 + (g.settings.isEmpty ? 0 : 50) + (g.entries.isEmpty ? 38 : 0)
        }
        let headers = groups.count > 1 ? CGFloat(groups.count) * 40 - 16 : 0
        return 298 + rows + headers + CGFloat(outside) * 18 + (message == nil ? 0 : 30)
    }

    /// How far along it is: the count, and a bar that fills as keys are checked off.
    private func progress(total: Int, left: Int, _ handoff: Handoff) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                if total > 0, left == 0 {
                    Image(systemName: "checkmark.circle").foregroundStyle(Color.done).drawOnTransition()
                }
                Text(total == 0 ? "No keys to replace" : left == 0 ? "Every key is replaced" : "\(total - left) of \(total) replaced")
                    .font(.headline)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(total - left)))
                Spacer()
                includeMenu(handoff)
            }
            if total > 0 {
                Capsule().fill(Color.secondary.opacity(0.14))
                    .overlay(alignment: .leading) {
                        GeometryReader { g in
                            Capsule().fill(Color.accentColor)
                                .frame(width: left == total ? 0 : max(6, g.size.width * CGFloat(total - left) / CGFloat(total)))
                        }
                    }
                    .frame(height: 6)
                    .accessibilityHidden(true)
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: left)
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: total)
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

    private func list(_ groups: [HandoffGroup], handoff: Handoff, outside: [UUID: [String]], fits: Bool) -> some View {
        let subjects = subjects(handoff)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        // With only this project in it, the sheet's title already says whose these are.
                        if groups.count > 1 { HStack {
                            Text(group.title).font(.headline).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                .accessibilityAddTraits(.isHeader)
                            Spacer()
                            if let id = group.project, id != projectID {
                                leaveOut(group.title) { $0.projects.remove(id) }.padding(.trailing, 12)
                            }
                        } }
                        FieldCard {
                            ForEach(Array(group.toReplace.enumerated()), id: \.element.id) { index, entry in
                                if index > 0 { Divider().padding(.leading, 78) }
                                row(entry, subject: subjects[entry.id], handoff: handoff, outside: outside[entry.id] ?? [], removable: group.project == nil)
                            }
                            if !group.settings.isEmpty {
                                if !group.toReplace.isEmpty { Divider().padding(.leading, 12) }
                                note("Public settings, nothing to replace: \(group.settings.map(\.name).joined(separator: ", "))")
                            }
                            if group.entries.isEmpty { note("No variables saved.") }
                        }
                    }
                }
            }
            .padding(1)   // the cards' hairline edge
            // Room to scroll the last row clear of the fade below.
            .padding(.bottom, fits ? 0 : Self.fade)
        }
        .scrollBounceBehavior(.basedOnSize)
        // A longer list fades out above the buttons instead of stopping mid-row.
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .black.opacity(fits ? 1 : 0)], startPoint: .top, endPoint: .bottom).frame(height: Self.fade)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 12)
    }

    /// What each row's icon is worked out from.
    private func subjects(_ handoff: Handoff) -> [UUID: IconSubject] {
        let doc = model.document
        var out: [UUID: IconSubject] = [:]
        for p in doc.projects where p.id == handoff.id || handoff.projects.contains(p.id) {
            for v in p.variables { out[v.id] = v.iconSubject }
        }
        for k in doc.keys where handoff.items.contains(k.id) { out[k.id] = k.iconSubject }
        for c in doc.codeSets where handoff.items.contains(c.id) { out[c.id] = c.iconSubject }
        for k in doc.kept where handoff.items.contains(k.id) { out[k.id] = k.iconSubject }
        for f in doc.secretFiles where handoff.items.contains(f.id) { out[f.id] = f.iconSubject }
        return out
    }

    private func row(_ entry: HandoffEntry, subject: IconSubject?, handoff: Handoff, outside: [String], removable: Bool) -> some View {
        let done = handoff.done.contains(entry.id)
        return HStack(spacing: 10) {
            Toggle("\(entry.name) is replaced", isOn: Binding(get: { done }, set: { on in
                model.updateHandoff(projectID) { if on { $0.done.insert(entry.id) } else { $0.done.remove(entry.id) } }
            }))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .help("Check this once it's been replaced")
            HStack(spacing: 10) {
                SheetRowIcon(subject: subject, symbol: "key")
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name).font(.body.monospaced().weight(.semibold)).lineLimit(1).truncationMode(.middle).help(entry.name)
                    Text([entry.service, entry.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    if !outside.isEmpty {
                        Text("The same value is also in \(outside.prefix(3).formatted(.list(type: .and)))\(outside.count > 3 ? " and more" : "").")
                            .font(.subheadline).foregroundStyle(Color.attention).lineLimit(2)
                    }
                }
            }
            .opacity(done ? 0.5 : 1)
            Spacer(minLength: 8)
            if !done, let page = entry.page, let url = URL(string: page), let service = entry.service {
                Button("Open \(service)") { NSWorkspace.shared.open(url) }
                    .controlSize(.small)
                    .help("Opens \(service), where a new one is made and the old one is turned off")
            }
            if removable { leaveOut(entry.name) { $0.items.remove(entry.id) } }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: done)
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
