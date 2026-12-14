import SwiftUI
import UniformTypeIdentifiers

/// Link the Obsidian vault in iCloud Drive (CLAUDE.md §3 "Vault access").
struct VaultSettingsView: View {
    @Environment(AppContainer.self) private var container
    @State private var picking = false
    @State private var copyResult: Int?
    @State private var confirmUnlink = false
    @State private var pickError: String?
    @State private var hasBackup = false

    var body: some View {
        List {
            Section {
                LabeledContent("Vault", value: container.vault.displayName)
                if let error = container.vault.lastError ?? pickError {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            } footer: {
                Text(container.vault.isLinked
                     ? "Ninth reads and writes plain Markdown here. Your own notes are never deleted or rewritten."
                     : "Until you link your Obsidian vault, notes are kept in Files › On My iPhone › Ninth › NinthVault.")
            }

            Section("Link") {
                Button(container.vault.isLinked ? "Pick a different folder…" : "Link my Obsidian vault…") { picking = true }
                if container.vault.isLinked {
                    if container.vault.localNoteCount > 0 {
                        Button("Copy \(container.vault.localNoteCount) on-phone note(s) into the vault") {
                            Task { copyResult = await container.vault.copyLocalNotesToLinked(); await container.refresh() }
                        }
                    }
                    if let copyResult { Text("Copied \(copyResult) note(s). Anything already there was left alone.").font(.footnote) }
                    if hasBackup {
                        Button("Restore from vault backup") {
                            Task { await container.persistence.restoreIfNeeded(force: true); await container.refresh(force: true) }
                        }
                    }
                    if let msg = container.persistence.lastRestore { Text(msg).font(.footnote) }
                    if let last = container.persistence.lastBackup {
                        Text("Last backup: \(last.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Back up now") { Task { await container.persistence.backupIfDue(force: true); hasBackup = true } }
                    Button("Unlink", role: .destructive) { confirmUnlink = true }
                }
            }

            Section("How to link") {
                Text("""
                1. Tap **Link my Obsidian vault…**
                2. Go to **iCloud Drive › Obsidian**.
                3. Tap your vault folder once so you're **inside** it, then tap **Open** (top right).
                Ninth adds its folders (Ninth/, Tasks/, Uni/…) only where they're missing.
                """)
                .font(.footnote)
            }
        }
        .navigationTitle("Vault")
        .task { hasBackup = await container.persistence.backupExists() }
        .sheet(isPresented: $picking) {
            FolderPicker { result in
                picking = false
                switch result {
                case .success(let url):
                    Task {
                        await container.vault.link(url)
                        await container.refresh(force: true)
                        if container.vault.isLinked { await container.persistence.restoreIfNeeded() }
                    }
                case .failure(let error):
                    pickError = error.localizedDescription
                }
            }
            .ignoresSafeArea()
        }
        .confirmationDialog("Unlink the vault?", isPresented: $confirmUnlink, titleVisibility: .visible) {
            Button("Unlink", role: .destructive) { container.vault.unlink(); Task { await container.refresh() } }
        } message: {
            Text("Nothing is deleted. New notes go to the on-phone vault until you link again.")
        }
    }
}

struct CalendarSettingsView: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        @Bindable var calendar = container.calendar
        List {
            Section {
                LabeledContent("Status", value: calendar.statusText)
                if !calendar.authorized {
                    Button("Connect calendar") { Task { if await calendar.requestAccess() { await container.refresh() } } }
                    if let message = calendar.connectMessage {
                        Text(message).font(.footnote).foregroundStyle(Theme.orange)
                    }
                    Button("Open iPhone Settings for Ninth") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } footer: {
                Text("Ninth reads the iPhone Calendar, which already includes your eBwise, Outlook and Google calendars. Nothing is sent anywhere.")
            }

            Section {
                TextField("Calendar name", text: $calendar.bridgeCalendarName)
                    .autocorrectionDisabled()
                Toggle("Import deadlines from it", isOn: Binding(
                    get: { container.flags.isOn(.calendarBridge) },
                    set: { container.flags.set(.calendarBridge, $0) }
                ))
                if !calendar.calendarNames.isEmpty {
                    let found = calendar.calendarNames.contains { $0.caseInsensitiveCompare(calendar.bridgeCalendarName) == .orderedSame }
                    Label(found ? "Found it" : "No calendar with that name yet", systemImage: found ? "checkmark.circle" : "questionmark.circle")
                        .foregroundStyle(found ? .green : .secondary)
                }
            } header: {
                Text("Bridge calendar")
            } footer: {
                Text("Make a Google Calendar called “\(calendar.bridgeCalendarName)” and let your assistant (or you) add deadlines to it. Each new event becomes a deadline note with reminders.")
            }

            if !calendar.calendarNames.isEmpty {
                Section("Calendars on this phone") {
                    ForEach(calendar.calendarNames, id: \.self) { Text($0) }
                }
            }
        }
        .navigationTitle("Calendar")
    }
}
