import AppKit
import SwiftUI

/// One binary, two jobs: started with `--slinky-cli` (by the installed `slinky` script) it's the command-line tool
/// and never opens a window; otherwise it's the app.
@main
enum Entry {
    static func main() {
        let args = CommandLine.arguments
        if args.count > 1, args[1] == Command.marker {
            exit(Command.run(Array(args.dropFirst(2))))
        }
        #if DEBUG
        // Debug builds: draw the main screens with demo data to PNGs and quit (Debug/SnapshotRunner.swift).
        if let i = args.firstIndex(of: "--render-snapshots"), i + 1 < args.count {
            let only = args.firstIndex(of: "--only").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
            SnapshotRunner.run(folder: args[i + 1], only: only)
            exit(0)
        }
        if let i = args.firstIndex(of: "--render-review"), i + 1 < args.count {
            let only = args.firstIndex(of: "--only").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
            ReviewShots.run(folder: args[i + 1], only: only)
            exit(0)
        }
        #endif
        SlinkyApp.main()
    }
}

/// Files opened from Finder, AirDrop or Mail: shares, cards and shared projects. Held until Slinky is unlocked.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            let model = AppModel.shared
            model.openMainWindow?()
            if model.isUnlocked {
                model.open(urls, on: .window)
            } else {
                model.pendingOpen += urls
            }
        }
    }
}

struct SlinkyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    static var expandedStatusItem: Bool { if #available(macOS 27, *) { true } else { false } }
    @State private var model = AppModel.shared
    @State private var prefs = Preferences.shared

    var body: some Scene {
        Window("Slinky", id: "main") {
            RootView()
                .symbolVariant(.fill)   // filled SF Symbols everywhere (Derek, 2026-10-17)
                .frame(minWidth: 880, minHeight: 560)
                .task {
                    model.start()
                    IconResolver.shared.warmUp()
                    guard !model.isDemoMode else { return }
                    QuickAccess.shared.configure(model)
                    Updater.shared.checkOnLaunch()
                    if #available(macOS 27, *) { StatusItemController.shared.start(model: model, prefs: prefs) }
                }
                .background(WindowOpenerBridge())
                .background(TransparentTitlebar())
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
                .containerBackground(Color.surface, for: .window)
                .environment(model)
        }
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 1100, height: 680)   // room for both sidebars and the list; it can shrink to 880 × 560
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Item…") {
                    if case let .project(id)? = model.selection { model.openAddItem(project: id) } else { model.openAddItem() }
                }
                    .keyboardShortcut("n")
                    .disabled(!model.isUnlocked || model.panelOpen)
                Button("New Project…") { model.review = FolderReview(target: .newProject) }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(!model.isUnlocked || model.panelOpen)
                Divider()
                Button("Import…") { model.beginImport() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(!model.isUnlocked || model.panelOpen)
                Button("Add Secret File…") { addSecretFile() }
                    .disabled(!model.isUnlocked || model.panelOpen)
                Divider()
                Button("Export Backup…") { Task { await model.exportBackup() } }
                    .disabled(!model.canExportBackup)
                Button("Restore from Backup…") { model.showRestore = true }
                    .disabled(!model.canRestoreBackup)
            }
            CommandGroup(after: .newItem) {
                Button("Quick Access") { QuickAccess.shared.show() }
                    .keyboardShortcut("k", modifiers: [.command, .option])
            }
            CommandGroup(replacing: .appInfo) {
                Button("About Slinky") { AboutPanel.show() }
                Button("Check for Updates…") { Updater.shared.checkManually() }
            }
            CommandGroup(replacing: .appSettings) {
                SettingsCommand()
            }
            SidebarCommands()
            SelectionCommands(model: model)
            CommandGroup(replacing: .help) {
                WindowCommand(title: "Slinky Help", id: "help")
            }
            CommandGroup(after: .appInfo) {
                Button("Lock Slinky") { model.lockAnimated() }
                    .keyboardShortcut("l", modifiers: [.command, .control])
                    .disabled(!model.isUnlocked)
            }
            #if DEBUG
            // Debug builds started with --demo-data: switch between fake vaults while looking at a screen.
            // Only in demo mode, so it can never replace a real vault's contents in memory.
            CommandMenu("Demo") {
                ForEach(DemoFixture.allCases) { fixture in
                    Button(fixture.title) { model.startDemo(fixture) }
                        .disabled(!model.isDemoMode)
                }
                Divider()
                Button("Review: Update from Folder") {
                    guard let project = model.document.projects.first else { return }
                    model.selection = .project(project.id)
                    model.review = FolderReview(target: .project(project.id), scans: DemoFixture.reviewScans(for: project))
                }
                .disabled(!model.isDemoMode || model.panelOpen)
                Button("Review: New Project") {
                    model.review = FolderReview(target: .newProject, scans: DemoFixture.reviewScans(for: nil))
                }
                .disabled(!model.isDemoMode || model.panelOpen)
            }
            #endif
        }
        Window("Slinky Settings", id: "settings") {
            SettingsView()
                .symbolVariant(.fill)
                .environment(model)
                .environment(prefs)
                .background(TransparentTitlebar(autosaveName: "SlinkySettingsWindow"))
        }
        // Same chrome as Dinky's Settings: a Window scene with a unified title bar showing the pane's name.
        .windowToolbarStyle(.unified(showsTitle: true))
        .defaultSize(width: 760, height: 560)
        .windowResizability(.contentMinSize)
        .restorationBehavior(.disabled)

        Window("Slinky Help", id: "help") {
            HelpView()
                .symbolVariant(.fill)
                .background(TransparentTitlebar(autosaveName: "SlinkyHelpWindow"))
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)

        // On macOS 27 the AppKit status item takes over (StatusItemController), for menu bar keyboard navigation.
        // This one stays hidden there, and SwiftUI writes that back through the binding: ignore it, or the setting
        // turns itself off (#12).
        MenuBarExtra(isInserted: Binding(get: { prefs.showInMenuBar && !Self.expandedStatusItem },
                                         set: { if !Self.expandedStatusItem { prefs.showInMenuBar = $0 } })) {
            MenuBarStack().symbolVariant(.fill).environment(model)
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Content runs under a see-through title bar, Tahoe style (same idea as Binky's TransparentWindow).
struct TransparentTitlebar: NSViewRepresentable {
    var autosaveName = "SlinkyMainWindow"

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { Self.apply(view.window, autosaveName) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) { Self.apply(nsView.window, autosaveName) }

    private static func apply(_ window: NSWindow?, _ autosaveName: String) {
        guard let window else { return }
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        if window.frameAutosaveName != autosaveName { window.setFrameAutosaveName(autosaveName) }
    }
}

/// Settings… (⌘,) opens Slinky's own Settings window (a Window scene, like Binky's).
struct SettingsCommand: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("Settings…") {
            openWindow(id: "settings")
            NSApp.activate()
        }
        .keyboardShortcut(",")
    }
}

struct WindowCommand: View {
    let title: String
    let id: String
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button(title) {
            openWindow(id: id)
            NSApp.activate()
        }
    }
}

/// Lets non-SwiftUI code (Quick Access) bring the main window back.
struct WindowOpenerBridge: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Color.clear.onAppear {
            model.openMainWindow = {
                openWindow(id: "main")
                NSApp.activate()
            }
            model.openSettingsWindow = {
                openWindow(id: "settings")
                NSApp.activate()
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            switch model.phase {
            // Loading is a split second; show the locked window's shape rather than a spinner.
            case .loading: LockView(autoUnlock: false)
            case .locked: LockView()
            case .unlocked: MainView()
            }
        }
        .overlay { LockCurtain() }
        // While unlocked, toasts live over the detail column (MainView) so they center on the content.
        .overlay(alignment: .bottom) { if model.phase != .unlocked { ToastView() } }
        // The lock switch lives in the title bar, not the toolbar, so it never slides into the
        // toolbar's overflow menu while the sidebar opens or closes.
        .background(LockSwitchAccessory(model: model))
    }
}

/// File › Add Secret File…: a .p8, .pem, .p12 or service-account JSON goes into the vault.
@MainActor
func addSecretFile() {
    let panel = NSOpenPanel()
    panel.title = "Add a Secret File"
    panel.message = "Choose a key file, like a .p8 or .pem, up to 256 KB."
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = false
    guard panel.runModal() == .OK else { return }
    for url in panel.urls { AppModel.shared.addFile(url) }
}
