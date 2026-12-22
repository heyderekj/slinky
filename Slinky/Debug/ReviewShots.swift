#if DEBUG
import AppKit
import SlinkyCoreShared
import SwiftUI

/// Debug builds: `Slinky --render-review <folder> [--dark] [--only name]` draws the screens `SnapshotRunner` leaves
/// out (lock, Settings, Help, People, Quick Access, menu bar, import and the smaller sheets) and the main screens in a
/// real window with its toolbar. Demo data only. With permission to record the screen the pictures come from the
/// window server, glass included; without it they're the window's own drawing, where glass is flat.
@MainActor
enum ReviewShots {
    enum Frame { case window, plain, sheet }
    struct Shot {
        let name: String
        var fixture: DemoFixture = .demo
        var size = CGSize(width: 1100, height: 680)
        var frame: Frame = .window
        var setup: @MainActor (AppModel) -> Void = { _ in }
        let view: @MainActor (AppModel) -> AnyView
    }

    private static func root(_ name: String, _ fixture: DemoFixture = .demo, _ setup: @escaping @MainActor (AppModel) -> Void = { _ in }) -> Shot {
        Shot(name: name, fixture: fixture, setup: setup) { _ in
            AnyView(RootView().toolbarBackgroundVisibility(.hidden, for: .windowToolbar).containerBackground(Color.surface, for: .window))
        }
    }

    private static func settings(_ pane: SettingsView.Pane) -> Shot {
        Shot(name: "settings-\(pane.rawValue)", size: CGSize(width: 760, height: 560), setup: { $0.settingsRequest = pane.rawValue }) { _ in
            AnyView(SettingsView())
        }
    }

    private static func sheet(_ name: String, _ fixture: DemoFixture = .demo, _ setup: @escaping @MainActor (AppModel) -> Void = { _ in },
                              _ view: @escaping @MainActor (AppModel) -> AnyView) -> Shot {
        Shot(name: "sheet-\(name)", fixture: fixture, frame: .sheet, setup: setup, view: view)
    }

    static func shareFirstProject(_ m: AppModel) {
        m.document.people = SnapshotRunner.demoPeople
        m.document.projects[0].sharing = ProjectSharing(members: SnapshotRunner.demoPeople.map { SharedMember(name: $0.name, cards: $0.cards) },
                                                        key: Data(repeating: 0x5A, count: 32), fileName: "harbor-app.slinkyproject")
    }

    static var shots: [Shot] {
        [
            root("library") { m in m.librarySelection = m.document.keys.first.map { .key($0.id) } },
            root("library-codes") { m in m.selection = .library(.codes); m.librarySelection = m.document.codeSets.first.map { .codes($0.id) } },
            root("library-recovery") { m in m.selection = .library(.recoveryKeys); m.librarySelection = m.document.kept.first.map { .kept($0.id) } },
            root("library-nothing-selected"),
            root("project") { m in
                m.selection = m.document.projects.first.map { .project($0.id) }
                m.revealVariable = (m.document.projects.first?.variables.first?.id, .local)
            },
            root("project-shared") { m in shareFirstProject(m); m.selection = m.document.projects.first.map { .project($0.id) } },
            root("project-empty", .worst) { m in m.selection = m.document.projects.last.map { .project($0.id) } },
            root("health") { m in m.selection = .attention },
            root("health-worst", .worst) { m in m.selection = .attention },
            root("activity") { m in m.selection = .activity },
            root("trash-empty") { m in m.selection = .trash },
            root("trash", .worst) { m in m.selection = .trash },
            root("people") { m in m.document.people = SnapshotRunner.demoPeople; m.selection = .people },
            root("people-empty") { m in m.document.people = []; m.selection = .people },
            root("search") { m in m.searchText = "stripe" },
            root("search-none") { m in m.searchText = "zebra" },
            root("empty", .empty),
            root("lock") { m in m.document = VaultDocument(); m.hasVault = true; m.lockNote = "Locked after 5 minutes away"; m.phase = .locked },
            root("panel-add-empty") { m in m.openAddItem() },
            root("panel-add-key") { m in m.openAddItem(prefill: "sk_live_EXAMPLE4f2aXX") },
            root("panel-edit") { m in m.editing = m.document.keys.first.map { .key($0.id) } },
            root("panel-edit-project") { m in m.editing = m.document.projects.first.map { .project($0.id) } },
            root("panel-new-project") { m in m.review = FolderReview(target: .newProject) },
            root("panel-import") { m in
                var r = Importer.Result()
                r.candidates = [
                    .init(name: "Stripe secret key", kind: .key(provider: "Stripe", isLive: true, expires: nil), value: "sk_live_EXAMPLE0000004f2a", source: "1Password · Work"),
                    .init(name: "GitHub backup codes", kind: .codes(["ex000-mpl00", "ex001-mpl01"]), value: "ex000-mpl00\nex001-mpl01", source: "1Password · Personal"),
                    .init(name: "Resend", kind: .key(provider: "Resend", isLive: false, expires: nil), value: "re_EXAMPLE00000000", source: "1Password · Work"),
                    .init(name: "Apple Account recovery key", kind: .recoveryKey(.recoveryKey), value: "R7KQ-EXAM-PLE0-1111", source: "1Password · Personal"),
                ]
                r.skippedPasswords = 214
                m.importing = r
            },
            root("panel-share") { m in
                m.document.people = SnapshotRunner.demoPeople
                m.sharing = ShareDraft(items: m.sharedItems(m.document.keys.prefix(3).map { .key($0.id) }))
            },
            root("panel-add-person") { m in m.addingPerson = AddPersonDraft(card: SnapshotRunner.demoCard("Ana")) },
            sheet("choose-icon") { m in AnyView(ChooseIconView(ref: .key(m.document.keys[0].id))) },
            sheet("restore") { _ in AnyView(RestoreBackupView()) },
            sheet("recovery-key") { _ in AnyView(RecoveryKeySheet(key: "EXAM-PLE0-0000-0000-0000-0000-0000-0000")) },
            sheet("team-start", .demo, { m in m.document.people = SnapshotRunner.demoPeople }) { m in AnyView(SharedProjectSheet(projectID: m.document.projects[0].id)) },
            sheet("team-members", .demo, shareFirstProject) { m in AnyView(SharedProjectSheet(projectID: m.document.projects[0].id)) },
            sheet("rotation") { m in
                let p = m.document.projects[0]
                return AnyView(RotationChecklistSheet(checklist: RotationChecklist(projectID: p.id, person: "Ana", variables: p.variables.map(\.id))))
            },
            sheet("handoff") { m in AnyView(HandoffSheet(projectID: m.document.projects[0].id)) },
            Shot(name: "help", size: CGSize(width: 560, height: 640)) { _ in AnyView(HelpView()) },
            Shot(name: "quick-access", size: CGSize(width: 720, height: 430), frame: .plain) { _ in AnyView(QuickAccessView()) },
            Shot(name: "menu-bar", size: CGSize(width: 300, height: 420), frame: .plain) { _ in
                AnyView(MenuBarStack().frame(maxHeight: .infinity, alignment: .top).background(.regularMaterial))
            },
        ] + SettingsView.Pane.allCases.map(settings)
    }

    static func run(folder: String, only: String?) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.finishLaunching()
        let dark = CommandLine.arguments.contains("--dark")
        app.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let out = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let model = AppModel.shared
        let live = CGPreflightScreenCaptureAccess()
        print("live capture: \(live)")
        for shot in shots where only == nil || shot.name.contains(only!) {
            model.startDemo(shot.fixture)
            model.searchText = ""
            model.importing = nil
            model.review = nil
            model.sharing = nil
            model.addingPerson = nil
            model.lockNote = nil
            shot.setup(model)
            let content = AnyView(shot.view(model).symbolVariant(.fill).environment(model).environment(Preferences.shared))
            let window = NSWindow(contentRect: NSRect(origin: CGPoint(x: -20_000, y: -20_000), size: shot.size),
                                  styleMask: shot.frame == .plain ? [.borderless] : [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.toolbarStyle = .unified
            window.contentViewController = shot.frame == .sheet
                ? NSHostingController(rootView: AnyView(Color.surface.sheet(isPresented: .constant(true)) { content }))
                : NSHostingController(rootView: content)
            window.setContentSize(shot.size)
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(shot.fixture == .empty ? 14 : 2))   // the empty state plays, then rests
            let target = shot.frame == .sheet ? window.attachedSheet : window
            guard let target, let view = target.contentView?.superview ?? target.contentView else { print("\(shot.name): nothing to draw"); continue }
            let file = out.appendingPathComponent("\(shot.name)\(dark ? "-dark" : "").png")
            if live {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                p.arguments = ["-x", "-o", "-l\(target.windowNumber)", file.path]
                try? p.run()
                p.waitUntilExit()
            } else if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: file)
            }
            window.orderOut(nil)
        }
    }
}
#endif
