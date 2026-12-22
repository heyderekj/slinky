import SlinkyCoreShared
import SwiftUI

/// Project › Share › Send to Host…: see exactly which names go where, then send after Touch ID.
struct HostPushSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let projectID: UUID
    @State private var host: HostPush.Host
    @State private var env: AppEnvironment = .production
    @State private var target = ""
    @State private var gitHubEnvironment = ""
    @State private var chosen: Set<String> = []
    @State private var remote: Set<String>?
    @State private var working = false
    @State private var message: String?

    init(projectID: UUID, host: HostPush.Host = .vercel) {
        self.projectID = projectID
        _host = State(initialValue: host)
    }

    private var project: Project? { model.document.projects.first { $0.id == projectID } }
    private var folder: String? { project?.folders.first }

    /// Variables with a value in the chosen environment.
    private var names: [String] {
        (project?.variables ?? []).filter { $0.value(in: env) != nil }.map(\.name).sorted()
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHero(project: project?.name ?? "", title: "Send \(project?.name ?? "") to \(host.title)",
                      detail: "Values go to \(host.title) through its own command-line tool, signed in as you. You choose which ones before anything is sent.") {
                ServiceIcon(subject: IconSubject(name: host.title, choice: .service(host.serviceID)), size: 52)
                    .id(host)
                    .transition(.opacity)
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: host)
            content
                .padding(.horizontal, 22)
                .padding(.top, 4)
                .padding(.bottom, 22)
        }
        .heroSheetFrame(width: 540, height: height)
        .onAppear {
            reset()
            hostChanged()
        }
        .onChange(of: env) { reset() }
        .onChange(of: host) { hostChanged() }
        // A comparison belongs to the place it was made with.
        .onChange(of: target) { remote = nil }
        .onChange(of: gitHubEnvironment) { remote = nil }
    }

    /// As tall as a short list needs, up to a size that fits a small MacBook; longer lists scroll.
    private var height: CGFloat {
        let form: CGFloat = host == .github ? 150 : host == .workers ? 76 : 113
        let list = folder == nil || names.isEmpty ? 34 : 38 + rowsHeight
        return min(680, 252 + form + list + (message == nil ? 0 : 44))
    }

    /// 44 points a row and a divider between; a name the host refuses has a second line.
    private var rowsHeight: CGFloat { CGFloat(names.count) * 45 - 1 + CGFloat(names.filter { !accepts($0) }.count) * 6 }

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            Form {
                Picker("Host", selection: $host) {
                    ForEach(HostPush.Host.allCases) { Text($0.title).tag($0) }
                }
                Picker("Slinky environment", selection: $env) {
                    ForEach(AppEnvironment.allCases) { Text($0.title).tag($0) }
                }
                if let label = host.targetLabel {
                    TextField(label, text: $target, prompt: Text(targetPrompt))
                }
                if host == .github {
                    TextField("GitHub environment", text: $gitHubEnvironment, prompt: Text("Optional"))
                        .help("Leave empty to save them for the whole repository. An environment has to exist on GitHub already.")
                }
                if host == .vercel {
                    LabeledContent("Vercel environment", value: HostPush.vercelTarget(env.rawValue).capitalized)
                }
                if host == .netlify {
                    Text("Netlify gets them for every deploy context.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .scrollContentBackground(.hidden)
            // As tall as its rows for this host, and without the form's own margins, so it lines up with the cards.
            .fixedSize(horizontal: false, vertical: true)
            .padding(-20)

            if folder == nil {
                Label("Link the project folder first (Add › Link Folder…): the host's tool reads its settings from there.", systemImage: "folder.badge.questionmark")
                    .foregroundStyle(Color.attention).font(.callout)
            } else if names.isEmpty {
                Text("No variables have a \(env.title) value.").foregroundStyle(.secondary)
            } else {
                HStack {
                    Text("\(sending.count) of \(names.count) will be sent").font(.headline)
                    Spacer()
                    if host.canCompare {
                        Button("Compare with \(host.title)") { compare() }.disabled(working || !targetReady).controlSize(.small)
                    }
                }
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(names.enumerated()), id: \.element) { index, name in
                            if index > 0 { Divider().padding(.leading, 78) }
                            row(name)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                // The card stays put and its rows scroll inside it (the same paper and edge as `FieldCard`).
                .background(Color.paper)
                .clipShape(.rect(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1))
                .frame(minHeight: min(120, rowsHeight), maxHeight: rowsHeight)
                if let remote {
                    let extra = remote.subtracting(names).sorted()
                    if !extra.isEmpty {
                        Text("Only on \(host.title): \(extra.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            if folder == nil || names.isEmpty { Spacer(minLength: 0) }
            if let message { Text(message).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }

            HStack {
                if working { ProgressView().controlSize(.small) }
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).glassButton()
                Button("Send \(sending.count)…") { send() }
                    .keyboardShortcut(.defaultAction)
                    .glassProminentButton()
                    .disabled(working || sending.isEmpty || folder == nil || !targetReady)
            }
            .dialogButtons()
        }
    }

    private func row(_ name: String) -> some View {
        let accepted = accepts(name)
        return HStack(spacing: 10) {
            Toggle(name, isOn: Binding(get: { accepted && chosen.contains(name) },
                                       set: { on in if on { chosen.insert(name) } else { chosen.remove(name) } }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(!accepted)
            SheetRowIcon(subject: project?.variables.first { $0.name == name }?.iconSubject, symbol: "key")
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.body.monospaced().weight(.semibold)).lineLimit(1).truncationMode(.middle).help(name)
                if !accepted {
                    Text(name.uppercased().hasPrefix("GITHUB_") ? "GitHub keeps names starting with GITHUB_ for itself" : "GitHub doesn't accept this name")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .opacity(accepted ? 1 : 0.6)
            Spacer(minLength: 8)
            if accepted, let remote {
                Text(remote.contains(name) ? "Replaces the host's" : "New on the host")
                    .font(.subheadline).foregroundStyle(remote.contains(name) ? Color.attention : Color.secondary)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    /// What will really go: the chosen names, without any the host refuses.
    private var sending: Set<String> { chosen.filter(accepts) }

    private func accepts(_ name: String) -> Bool { host != .github || GitHubActions.acceptsName(name) }

    private var targetPrompt: String {
        switch host {
        case .fly: "from fly.toml"
        case .github: "owner/name"
        default: "my-site"
        }
    }

    private var targetReady: Bool {
        let t = target.trimmingCharacters(in: .whitespaces)
        if host == .github { return GitHubActions.isRepository(t) }
        return host.targetLabel == nil || !t.isEmpty
    }

    /// Each host has its own kind of name, so one host's never carries over to the next.
    private func hostChanged() {
        remote = nil
        message = nil
        target = ""
        guard let folder else { return }
        switch host {
        case .fly: target = HostPush.flyApp(in: folder) ?? ""
        case .github:
            Task {
                let found = await Task.detached { HostPush.gitHubRepository(in: folder) }.value
                if host == .github, target.isEmpty { target = found ?? "" }
            }
        default: break
        }
    }

    private func reset() {
        chosen = Set((project?.variables ?? []).filter { $0.value(in: env) != nil }.map(\.name))
        remote = nil
        message = nil
    }

    private func compare() {
        guard let folder else { return }
        working = true
        let host = host, env = env.rawValue, target = target.trimmingCharacters(in: .whitespaces)
        let place = gitHubEnvironment.trimmingCharacters(in: .whitespaces)
        Task {
            let names = await Task.detached { HostPush.remoteNames(host, environment: env, folder: folder, target: target, gitHubEnvironment: place) }.value
            working = false
            remote = names
            if names == nil { message = "Couldn't read the list from \(host.title). Is \(host.tool) installed and signed in?" }
        }
    }

    private func send() {
        guard let project, let folder else { return }
        let values = Dictionary(uniqueKeysWithValues: project.variables.compactMap { v in
            sending.contains(v.name) ? v.value(in: env).map { (v.name, $0) } : nil
        })
        working = true
        let host = host, envName = env.rawValue, target = target.trimmingCharacters(in: .whitespaces)
        let place = gitHubEnvironment.trimmingCharacters(in: .whitespaces)
        let destination = host == .github ? "\(host.title), \(target)\(place.isEmpty ? "" : " (\(place))")" : host.title
        Task {
            guard await model.approve(reason: "send \(counted(values.count, "variable")) from \(project.name) (\(env.title)) to \(destination)") else {
                working = false
                return
            }
            let result = await Task.detached { HostPush.send(host, values: values, environment: envName, folder: folder, target: target, gitHubEnvironment: place) }.value
            working = false
            if !result.sent.isEmpty {
                model.record(ActivityEntry(action: .pushed, names: result.sent, detail: "\(project.name) (\(env.title)) to \(destination)"))
            }
            if result.failed.isEmpty {
                message = "Sent \(result.sent.count) to \(host.title)."
                model.show("Sent \(counted(result.sent.count, "variable")) to \(host.title).")
            } else {
                message = "Sent \(result.sent.count). Didn't send: " + result.failed.map { k, v in k == "*" ? v : "\(k) (\(v.split(separator: "\n").last ?? ""))" }.joined(separator: "; ")
            }
        }
    }
}
