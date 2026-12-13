import SwiftUI

/// "Report a bug": builds a Markdown report, copies it to the clipboard and saves it to
/// Files › On My iPhone › Ninth › Logs (moves to the vault's Ninth/System/Logs in Phase 1).
struct BugReportView: View {
    @Environment(AppContainer.self) private var container
    @State private var whatHappened = ""
    @State private var feature = ""
    @State private var steps = ""
    @State private var generated: String?
    @State private var savedFile: URL?
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section("What happened?") {
                TextField("e.g. app closed when I tapped Load", text: $whatHappened, axis: .vertical)
                    .lineLimit(2...6)
            }
            Section("Which part of Ninth?") {
                TextField("e.g. AI Lab", text: $feature)
            }
            Section("Steps (optional)") {
                TextField("1. Open AI Lab  2. Tap Load …", text: $steps, axis: .vertical)
                    .lineLimit(2...6)
            }
            Section {
                Button {
                    generate()
                } label: {
                    Label("Create report + copy", systemImage: "doc.on.clipboard")
                }
            } footer: {
                Text("Includes device, build, capability check, AI status and the last 200 log lines. Nothing is sent anywhere — paste it into Claude Code yourself.")
            }

            if let generated {
                Section {
                    Label("Copied! Paste it into Claude Code.", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    if let savedFile {
                        Text("Also saved: Files › On My iPhone › Ninth › Logs › \(savedFile.lastPathComponent)")
                            .font(.footnote)
                    }
                    ShareLink(item: generated) { Label("Share…", systemImage: "square.and.arrow.up") }
                }
                Section("Preview") {
                    Text(generated)
                        .font(.caption2.monospaced())
                        .textSelection(.enabled)
                }
            }
            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Report a bug")
    }

    private func generate() {
        Log.notice("Bug report created for feature: \(feature.isEmpty ? "-" : feature)", category: "bug")
        let report = container.makeBugReport(whatHappened: whatHappened, feature: feature, steps: steps)
        let markdown = report.markdown()
        UIPasteboard.general.string = markdown
        generated = markdown
        let url = Paths.logs.appendingPathComponent(report.fileName)
        do {
            try markdown.write(to: url, atomically: true, encoding: .utf8)
            savedFile = url
        } catch {
            errorMessage = "Copied, but couldn't save the file: \(error.localizedDescription)"
        }
    }
}
