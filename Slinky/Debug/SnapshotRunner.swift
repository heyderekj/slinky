#if DEBUG
import AppKit
import SlinkyCoreShared
import SwiftUI

/// Debug builds: `Slinky --render-snapshots <folder>` draws the main screens with the demo vaults at a few window
/// sizes and saves PNGs, then quits. It never opens the real vault. Glass and materials come out flat (they're drawn
/// by the window server), so these are for layout: overflow, truncation, wrapping, counts.
@MainActor
enum SnapshotRunner {
    struct Shot {
        let name: String
        let fixture: DemoFixture
        let setup: @MainActor (AppModel) -> Void
        /// A sheet to draw by itself: sheets open in their own window, so the main window's picture leaves them out.
        var sheet: (@MainActor (AppModel) -> AnyView)?
    }

    static let sizes: [CGSize] = [CGSize(width: 880, height: 560), CGSize(width: 1100, height: 680), CGSize(width: 1440, height: 900)]

    static var shots: [Shot] {
        // Every host: each has its own form rows.
        HostPush.Host.allCases.map { host in
            Shot(name: "host-\(host.rawValue)", fixture: .worst) { _ in } sheet: { m in AnyView(HostPushSheet(projectID: m.document.projects[0].id, host: host)) }
        } + [
            Shot(name: "host-small", fixture: .one) { m in
                m.document.projects[0].folders = ["/tmp/harbor-app"]
                m.document.projects[0].variables[0].values["production"] = "EXAMPLE"
            } sheet: { m in AnyView(HostPushSheet(projectID: m.document.projects[0].id, host: .github)) },
            Shot(name: "library", fixture: .worst) { m in m.librarySelection = m.document.keys.first.map { .key($0.id) } },
            Shot(name: "plain-library", fixture: .worst) { _ in },
            Shot(name: "library-codes", fixture: .worst) { m in m.librarySelection = m.document.codeSets.first.map { .codes($0.id) } },
            Shot(name: "library-file", fixture: .worst) { m in m.librarySelection = m.document.secretFiles.first.map { .file($0.id) } },
            Shot(name: "library-short-key", fixture: .worst) { m in m.librarySelection = m.document.keys.first { $0.name == "SHORT_TOKEN" }.map { .key($0.id) } },
            Shot(name: "add-verum", fixture: .worst) { m in m.openAddItem(prefill: "VERUM_SETUP_TEST=placeholder") },
            Shot(name: "add-verum-hidden-chars", fixture: .empty) { m in m.openAddItem(prefill: "\u{200B}`VERUM_SETUP_TEST=placeholder`") },
            Shot(name: "add-key", fixture: .worst) { m in m.openAddItem(prefill: "sk_live_EXAMPLE4f2aXX") },
            Shot(name: "add-codes", fixture: .worst) { m in m.openAddItem(prefill: (0..<10).map { "ex\($0)00-mpl\($0)0" }.joined(separator: "\n")) },
            Shot(name: "add-env", fixture: .worst) { m in m.openAddItem(prefill: (0..<8).map { "SERVICE_\($0)_API_KEY=EXAMPLE\($0)" }.joined(separator: "\n")) },
            Shot(name: "edit-key", fixture: .worst) { m in m.editing = m.document.keys.first.map { .key($0.id) } },
            Shot(name: "edit-codes", fixture: .worst) { m in m.editing = m.document.codeSets.first.map { .codes($0.id) } },
            Shot(name: "review-update", fixture: .worst) { m in
                guard let p = m.document.projects.first else { return }
                m.selection = .project(p.id)
                m.review = FolderReview(target: .project(p.id), scans: DemoFixture.reviewScans(for: p))
            },
            Shot(name: "review-new", fixture: .worst) { m in m.review = FolderReview(target: .newProject, scans: DemoFixture.reviewScans(for: nil)) },
            Shot(name: "project", fixture: .worst) { m in m.selection = m.document.projects.first.map { .project($0.id) } },
            Shot(name: "handoff", fixture: .worst) { m in
                guard let p = m.document.projects.first else { return }
                m.updateHandoff(p.id) { h in
                    h.projects = Set(m.document.projects.dropFirst().prefix(1).map(\.id))
                    h.items = Set(m.document.keys.prefix(2).map(\.id) + m.document.codeSets.prefix(1).map(\.id))
                    h.done = Set(p.variables.prefix(2).map(\.id))
                }
            } sheet: { m in AnyView(HandoffSheet(projectID: m.document.projects[0].id)) },
            Shot(name: "handoff-small", fixture: .one) { _ in } sheet: { m in AnyView(HandoffSheet(projectID: m.document.projects[0].id)) },
            Shot(name: "handoff-items", fixture: .worst) { m in
                guard let p = m.document.projects.last else { return }
                m.updateHandoff(p.id) { h in
                    h.items = Set(m.document.keys.prefix(3).map(\.id) + m.document.codeSets.prefix(1).map(\.id) + m.document.kept.prefix(1).map(\.id))
                }
            } sheet: { m in AnyView(HandoffSheet(projectID: m.document.projects.last!.id)) },
            Shot(name: "health", fixture: .worst) { m in m.selection = .attention },
            Shot(name: "activity", fixture: .worst) { m in m.selection = .activity },
            Shot(name: "trash", fixture: .worst) { m in m.selection = .trash },
            Shot(name: "empty", fixture: .empty) { _ in },
            Shot(name: "one-library", fixture: .one) { m in m.librarySelection = m.document.codeSets.first.map { .codes($0.id) } },
            Shot(name: "one-health", fixture: .one) { m in m.selection = .attention },
            Shot(name: "one-project", fixture: .one) { m in m.selection = m.document.projects.first.map { .project($0.id) } },
            Shot(name: "thousand", fixture: .thousand) { _ in },
            Shot(name: "share", fixture: .worst) { m in
                m.document.people = demoPeople
                m.sharing = ShareDraft(items: m.sharedItems(m.document.keys.prefix(3).map { .key($0.id) }))
            },
            Shot(name: "share-nobody", fixture: .worst) { m in
                m.sharing = ShareDraft(items: m.sharedItems(m.document.keys.prefix(1).map { .key($0.id) }))
            },
            Shot(name: "receive-stranger", fixture: .worst) { m in
                m.receiving = ReceivedShare(from: demoCard("Ana"), made: .now,
                                            items: SharedItems(keys: Array(m.document.keys.prefix(2)),
                                                               variables: m.document.projects.first?.variables.prefix(3).map { $0 } ?? [],
                                                               projectName: m.document.projects.first?.name),
                                            known: nil)
            },
            Shot(name: "receive-known", fixture: .worst) { m in
                m.document.people = demoPeople
                m.receiving = ReceivedShare(from: demoPeople[0].cards[0], made: .now,
                                            items: SharedItems(keys: Array(m.document.keys.prefix(4))), known: demoPeople[0])
            },
        ]
    }

    /// Made-up public keys, so the codes look real and mean nothing.
    static func demoCard(_ name: String) -> PersonCard {
        var bytes = Data([0x04]) + Data(name.utf8)
        bytes += Data(repeating: 0x5A, count: 65 - bytes.count)
        return PersonCard(id: UUID(), name: name, agreement: bytes, signing: Data(bytes.reversed()))
    }

    static var demoPeople: [Person] {
        [Person(name: "Ana", cards: [demoCard("Ana")], checked: true),
         Person(name: "Ben Okafor-Lindqvist", cards: [demoCard("Ben"), demoCard("Ben2")], checked: false)]
    }

    /// `--real-sheets`: opens each sheet on a window far off screen and draws the sheet's own window, with the safe
    /// area, corners and ground macOS gives it. With permission to record the screen it's what the window server
    /// shows, glass included; without, it's the window's own drawing, where glass is flat.
    static func realSheets(to out: URL, only: String?, dark: Bool, _ model: AppModel) {
        let live = CGPreflightScreenCaptureAccess()
        print("live capture: \(live)")
        for shot in shots where shot.sheet != nil && (only == nil || shot.name.contains(only!)) {
            model.startDemo(shot.fixture)
            shot.setup(model)
            let content = shot.sheet!(model).symbolVariant(.fill).environment(model)
            let window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 1100, height: 800),
                                  styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            // The main window's own chrome: SwiftUI's toolbar over full-height content.
            window.contentViewController = NSHostingController(rootView: NavigationStack {
                Color.surface.toolbar { Button("Add", systemImage: "plus") {} }.sheet(isPresented: .constant(true)) { content }
            })
            window.toolbarStyle = .unified
            window.setContentSize(NSSize(width: 1100, height: 800))
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(2))
            // `--sheet-inset 32`: the title bar's height some sheets keep clear at their top, when this one doesn't.
            if let i = CommandLine.arguments.firstIndex(of: "--sheet-inset"), i + 1 < CommandLine.arguments.count,
               let inset = Double(CommandLine.arguments[i + 1]) {
                window.attachedSheet?.contentView?.additionalSafeAreaInsets.top = inset
                RunLoop.main.run(until: Date().addingTimeInterval(1))
            }
            guard let sheet = window.attachedSheet, let frame = sheet.contentView?.superview else { print("\(shot.name): no sheet"); continue }
            print("\(shot.name): sheet \(sheet.frame.size), top inset \(sheet.contentView?.safeAreaInsets.top ?? 0), style \(sheet.styleMask.rawValue), \(type(of: sheet)), toolbar \(window.toolbar != nil)")
            let file = out.appendingPathComponent("\(shot.name)-sheet\(dark ? "-dark" : "").png")
            if live {
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
                p.arguments = ["-x", "-o", "-l\(sheet.windowNumber)", file.path]
                try? p.run()
                p.waitUntilExit()
            } else if let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
                frame.cacheDisplay(in: frame.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: file)
            }
            window.orderOut(nil)
        }
    }

    static func run(folder: String, only: String?) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.finishLaunching()
        // `--dark` draws them in dark mode, beside the light ones.
        let dark = CommandLine.arguments.contains("--dark")
        app.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let out = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let model = AppModel.shared
        if CommandLine.arguments.contains("--real-sheets") { return realSheets(to: out, only: only, dark: dark, model) }
        for shot in shots where only == nil || shot.name.contains(only!) {
            for size in shot.sheet == nil ? sizes : [CGSize(width: 600, height: 680)] {
                model.startDemo(shot.fixture)
                shot.setup(model)
                // A sheet's window paints its own ground, which a picture of the view alone would leave out.
                let content = shot.sheet.map { AnyView($0(model).background(Color(nsColor: .windowBackgroundColor))) } ?? AnyView(RootView())
                let window = OffscreenWindow(contentRect: NSRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
                                      styleMask: shot.sheet == nil ? [.titled, .fullSizeContentView] : [.borderless],   // sheets have no title bar
                                      backing: .buffered, defer: false)
                window.titlebarAppearsTransparent = true
                let host = NSHostingView(rootView: content.symbolVariant(.fill).environment(model))
                host.frame = NSRect(origin: .zero, size: size)
                window.contentView = host
                window.setFrameOrigin(OffscreenWindow.origin)
                window.ignoresMouseEvents = true
                window.orderFrontRegardless()
                RunLoop.main.run(until: Date().addingTimeInterval(1.2))
                host.layoutSubtreeIfNeeded()
                if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                    host.cacheDisplay(in: host.bounds, to: rep)
                    if shot.sheet == nil, !model.panelOpen { ReviewShots.drawSidebar(of: host, into: rep) }
                    app.appearance?.performAsCurrentDrawingAppearance { ReviewShots.fillBehind(rep) }
                    let file = out.appendingPathComponent("\(shot.name)-\(Int(size.width))\(dark ? "-dark" : "").png")
                    try? rep.representation(using: .png, properties: [:])?.write(to: file)
                }
                window.orderOut(nil)
                window.contentView = nil
            }
        }
    }
}
#endif
