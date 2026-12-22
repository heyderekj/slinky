import AppKit
import SwiftUI

/// Shown once, as a sheet, right after the first save creates the vault. Not a welcome screen.
struct RecoveryKeySheet: View {
    @Environment(AppModel.self) private var model
    let key: String
    /// True when this replaces an older key from Settings.
    var isReplacement = false
    /// Where Done goes. By default, it closes the first-save sheet.
    var onDone: (() -> Void)?
    @State private var saved = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHero(title: isReplacement ? "Save Your New Recovery Key" : "Save Your Recovery Key",
                      detail: isReplacement ? "Your old Recovery Key no longer works. Keep this one somewhere safe." : "Your vault is ready. Keep this key somewhere safe.") {
                TurningMark(size: 52, onAppear: true)   // a vault was just made: the mark turns once
            } destination: {
                SymbolTile(symbol: "printer")
            }
            content
                .padding(.horizontal, 24)
                .padding(.top, 6)
                .padding(.bottom, 24)
        }
        .frame(width: 520)
        .interactiveDismissDisabled()
    }

    /// Two even lines of four groups, so it's easy to copy by hand and check back. The hyphen at the end of the
    /// first line says it goes on.
    private var lines: String {
        let groups = key.split(separator: "-")
        guard groups.count == 8 else { return key }
        return groups.prefix(4).joined(separator: "-") + "-\n" + groups.suffix(4).joined(separator: "-")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(lines)
                .font(.system(size: 22, weight: .semibold, design: .monospaced))
                .tracking(1)
                .lineSpacing(6)
                .multilineTextAlignment(.leading)
                .accessibilityLabel(key)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(.paper, in: .rect(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator.opacity(0.6), lineWidth: 0.5))
            Text("You need this key to open your vault on another Mac, or if Touch ID stops working. Slinky doesn't keep a copy, so print it or store it in Apple Passwords.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Print…") { RecoveryPrinter.print(key) }
                Button("Copy") { model.copy(key, label: "your Recovery Key", remember: false) }
                Spacer()
            }
            .glassButton()
            Divider()
            HStack {
                Toggle("I've saved my Recovery Key", isOn: $saved)
                    .toggleStyle(.checkbox)
                Spacer()
                Button("Done") {
                    if let onDone { onDone() } else { model.recoveryKeyToShow = nil }
                }
                    .glassProminentButton()
                    .keyboardShortcut(.defaultAction)
                    .disabled(!saved)
            }
            .dialogButtons()
        }
    }
}

enum RecoveryPrinter {
    /// With no title, prints Slinky's own Recovery Key. With a title, prints a saved account recovery key.
    static func print(_ key: String, title: String? = nil) {
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 468, height: 300))
        let date = Date.now.formatted(date: .long, time: .omitted)
        if let title {
            text.string = """
            \(title)

            \(key)

            Printed from Slinky on \(date). Keep this somewhere safe and offline.
            """
        } else {
            text.string = """
            Slinky Recovery Key

            \(key)

            Opens your Slinky vault on any Mac. Keep this somewhere safe and offline.
            Printed \(date).
            """
        }
        text.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        NSPrintOperation(view: text).run()
    }
}

/// The locked window is the app's window with the vault closed: the same toolbar and surface as when it's open,
/// no sidebar, and the app icon as the lock in the middle (LockStage). Touch ID is usually already asking.
struct LockView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var autoUnlock = true
    @State private var showRecovery = false
    @State private var recoveryText = ""
    @State private var recoveryError: String?

    var body: some View {
        // The ring scrambles while Touch ID waits; with Reduce Motion it stays still (the button's pulse says it's waiting).
        LockStage(showFace: model.phase == .locked, scramble: model.busy && !reduceMotion ? 0.09 : nil) {
            LockControls(note: model.lockNote, busy: model.busy, error: model.errorMessage, unlockLabel: model.unlockLabel,
                         unlock: { model.unlock() }, useRecoveryKey: { showRecovery = true })
        }
        .navigationTitle("Slinky")
        .navigationSubtitle(model.phase == .locked ? "Locked" : "")
        .toolbar {
            // The same toolbar as the open window, resting: nothing to show or add while locked.
            ToolbarItem(placement: .navigation) {
                Button {} label: { Label("Sidebar", systemImage: "sidebar.left") }
                    .disabled(true)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {} label: { Label("Add Item", systemImage: "plus") }
                    .disabled(true)
                    .help("Unlock Slinky to add items")
            }
        }
        .sheet(isPresented: $showRecovery) {
            VStack(spacing: 0) {
                SheetHero(title: "Unlock with Your Recovery Key",
                          detail: "For a new Mac, a restored backup, or if Touch ID stopped working. Slinky sets up Touch ID again afterwards.") {
                    SymbolTile(symbol: "key")
                } destination: {
                    KeyholeMark(size: 52)
                }
                VStack(alignment: .leading, spacing: 14) {
                    TextField("Recovery Key", text: $recoveryText, prompt: Text("XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX"))
                        .labelsHidden()
                        .font(.body.monospaced())
                        .textFieldStyle(.plain)
                        .padding(12)
                        .background(Color.paper, in: .rect(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1))
                        .onChange(of: recoveryText) { recoveryError = nil }
                    // Here, not behind the sheet on the lock screen where it couldn't be seen.
                    if let recoveryError {
                        Text(recoveryError).font(.callout).foregroundStyle(Color.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Spacer()
                        Button("Cancel") { showRecovery = false }
                            .keyboardShortcut(.cancelAction)
                            .glassButton()
                        Button("Unlock") {
                            if model.unlock(recoveryText: recoveryText) { showRecovery = false } else { recoveryError = model.errorMessage }
                        }
                        .glassProminentButton()
                        .keyboardShortcut(.defaultAction)
                        .disabled(recoveryText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .dialogButtons()
                }
                .padding(.horizontal, 22)
                .padding(.top, 6)
                .padding(.bottom, 22)
            }
            .frame(width: 460)
        }
        .task {
            // Ask straight away on open; the button is there if they cancel.
            if autoUnlock, model.phase == .locked, model.lockNote == nil, model.errorMessage == nil { model.unlock() }
        }
    }
}
