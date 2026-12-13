import SwiftUI

/// Phase 0 "hello" Home: a placeholder creature egg, a greeting, and the build's
/// health at a glance. Becomes the real Ninth screen in Phase 1.
struct HomeView: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                CreatureEggView()
                    .padding(.top, 24)

                VStack(spacing: 6) {
                    Text(Greeting.line(for: Date()))
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text("I'm Ninth. Still an egg — Phase 0 is me checking what this phone lets me do.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal)

                statusCard

                VStack(spacing: 12) {
                    NavigationLink { ProbeView(isFirstRunOfBuild: false) } label: {
                        HomeActionRow(symbol: "checklist", title: "Capability check", subtitle: "What works on this build")
                    }
                    NavigationLink { ModelLabView() } label: {
                        HomeActionRow(symbol: "brain", title: "AI Lab", subtitle: "Download + test the on-device model")
                    }
                    NavigationLink { BugReportView() } label: {
                        HomeActionRow(symbol: "ladybug", title: "Report a bug", subtitle: "Copies a report for Claude Code")
                    }
                }
                .buttonStyle(.plain)
            }
            .padding()
        }
        .navigationTitle("Ninth")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { SettingsView() } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("This build", systemImage: "shippingbox")
                .font(.headline)
            Text(BuildInfo.current.display)
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)
            if let run = container.probe.lastRun {
                Text(run.oneLineSummary)
                    .font(.subheadline)
            } else if container.probe.isRunning {
                ProgressView("Checking…")
            } else {
                Text("Capability check not run yet")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let info = container.models.loadedInfo {
                Text("Brain: \(info.description)")
                    .font(.subheadline)
            }
            if let note = CrashBreadcrumbs.shared.previousSessionNote {
                Label(note, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
        .card()
    }
}

struct HomeActionRow: View {
    var symbol: String
    var title: String
    var subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 36, height: 36)
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .card()
        .contentShape(Rectangle())
    }
}

/// Placeholder creature until starters + art land (Phase 1 / Phase 5).
struct CreatureEggView: View {
    @State private var wobble = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(colors: [Theme.accent.opacity(0.35), .clear], center: .center, startRadius: 10, endRadius: 120)
                )
                .frame(width: 220, height: 220)
            Image(systemName: "oval.portrait.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 110, height: 140)
                .foregroundStyle(
                    LinearGradient(colors: [Theme.mind, Theme.body, Theme.spark], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .rotationEffect(.degrees(wobble ? 4 : -4))
                .shadow(color: Theme.accent.opacity(0.4), radius: 16)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { wobble = true }
        }
        .accessibilityElement()
        .accessibilityLabel("Ninth's egg, waiting to hatch")
    }
}

enum Greeting {
    /// Ninth's voice. Malaysia time.
    static func line(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kuala_Lumpur") ?? .current
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 5..<12: return "Morning, Nines ☀️"
        case 12..<17: return "Afternoon, Nines"
        case 17..<22: return "Evening, Nines 🌙"
        default: return "Still up, Nines? 👀"
        }
    }
}
