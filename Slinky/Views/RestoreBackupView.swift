import AppKit
import SwiftUI

/// Restore from Backup…: pick the file, type the Recovery Key it was made with, restore.
struct RestoreBackupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var file: URL?
    @State private var recovery = ""
    @State private var message: String?
    @State private var working = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHero(title: "Restore from Backup", detail: "A backup opens with the Recovery Key you had when you made it.") {
                SymbolTile(symbol: "externaldrive")
            } destination: {
                KeyholeMark(size: 52)
            }
            content
                .padding(.horizontal, 22)
                .padding(.top, 6)
                .padding(.bottom, 22)
        }
        .frame(width: 500)
        .onDisappear { recovery = "" }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            FieldCard {
                HStack(spacing: 10) {
                    Text("Backup").foregroundStyle(.secondary).frame(width: 96, alignment: .leading)
                    Text(file?.lastPathComponent ?? "No file chosen").foregroundStyle(file == nil ? .secondary : .primary)
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    Button("Choose…", action: choose)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                Divider().padding(.leading, 14)
                HStack(spacing: 10) {
                    Text("Recovery Key").foregroundStyle(.secondary).frame(width: 96, alignment: .leading)
                    // Small enough that the whole key shows on one line.
                    TextField("Recovery Key", text: $recovery, prompt: Text("XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX"))
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                }
                .padding(.horizontal, 14).padding(.vertical, 13)
            }
            if model.hasVault {
                Label("This replaces the vault on this Mac. Slinky keeps one copy of it next to the vault file, but to be safe, export it first.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(Color.attention)
                    .fixedSize(horizontal: false, vertical: true)
                if model.canExportBackup {
                    Button("Export Current Vault First…") { Task { await model.exportBackup() } }
                        .textLink()
                }
            }
            if let message, !message.isEmpty {
                Text(message).font(.callout).foregroundStyle(Color.danger)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).glassButton()
                Button(working ? "Restoring…" : "Restore") {
                    guard let file else { return }
                    working = true
                    Task {
                        message = await model.restoreBackup(from: file, recoveryText: recovery)
                        working = false
                        if message == nil { dismiss() }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .glassProminentButton()
                .disabled(file == nil || recovery.trimmingCharacters(in: .whitespaces).isEmpty || working)
            }
            .dialogButtons()
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.title = "Choose a Slinky Backup"
        panel.allowedContentTypes = [AppModel.backupType, .data]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK { file = panel.url }
    }
}
