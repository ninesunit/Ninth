import SwiftUI
import Charts
import LocalAuthentication

struct BodyView: View {
    @Environment(AppContainer.self) private var container
    @State private var weightUnlocked = false

    var body: some View {
        let body = container.body
        Dashboard {
            if !body.authorized {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Connect Apple Health").font(.title2.bold())
                    Text("Lyfta and Strava already write your workouts to Health. Ninth reads them (plus steps and sleep) so your creature grows when you move. Nothing leaves your phone.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("Connect") { Task { await body.connect() } }.buttonStyle(PixelButtonStyle(fill: Theme.body, foreground: Theme.black))
                    if let e = body.lastError { Text(e).font(.footnote).foregroundStyle(Theme.rose) }
                }
                .card(tint: Theme.body)
            } else {
                readinessCard
                missionCard
                if let jog = body.jogWindow { jogCard(jog) }
                stepsCard
                workoutsCard
                weightCard
            }
            NavigationLink { FocusView() } label: {
                Tile(symbol: "timer", title: "Focus timer", subtitle: "Study or make stuff; your creature waits with you", color: Theme.mind)
            }
            .buttonStyle(.plain)
        }
        .navigationTitle("Body")
        .refreshable { await body.sync() }
        .task { if body.authorized && body.lastSync == nil { await body.sync() } }
    }

    private var readinessCard: some View {
        let r = container.body.readiness
        let color: Color = switch r.level { case .rest: Theme.lavender; case .light: Theme.sky; case .full: Theme.green }
        let title: String = switch r.level { case .rest: "Recovery day"; case .light: "Light day"; case .full: "Go for it" }
        return HStack(spacing: 16) {
            ZStack {
                Circle().stroke(color.opacity(0.25), lineWidth: 10)
                Circle().trim(from: 0, to: Double(r.score) / 100).stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .butt)).rotationEffect(.degrees(-90))
                Text("\(r.score)").font(.title2.bold().monospacedDigit())
            }
            .frame(width: 78, height: 78)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.title3.bold())
                Text(r.reason.prefix(1).uppercased() + r.reason.dropFirst()).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .card(tint: color)
        .accessibilityElement(children: .combine)
    }

    private var missionCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader("Tiny mission", symbol: "flag")
            Text(container.body.mission).font(.headline)
            Text("Showing up is the whole point. Even 5 minutes counts.").font(.caption).foregroundStyle(.secondary)
        }
        .card()
    }

    private func jogCard(_ jog: BodyStore.JogWindow) -> some View {
        HStack {
            Image(systemName: "figure.run").font(.title).foregroundStyle(Theme.body)
            VStack(alignment: .leading) {
                Text("Good jog window: \(jog.start.formatted(date: .omitted, time: .shortened))").font(.headline)
                Text("\(jog.reason), and you're free then.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .card(tint: Theme.body)
    }

    private var stepsCard: some View {
        let days = container.body.days.prefix(14).reversed()
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Steps", symbol: "shoeprints.fill") {
                Text("\(container.body.today?.steps ?? 0) today").font(.caption.weight(.semibold))
            }
            Chart(Array(days)) { d in
                BarMark(x: .value("Day", NoteDate.parse(d.day) ?? Date(), unit: .day), y: .value("Steps", d.steps ?? 0))
                    .foregroundStyle(Theme.body.gradient)
            }
            .frame(height: 120)
            if let s = container.body.days.first(where: { $0.sleepHours != nil })?.sleepHours {
                Label(String(format: "Last night: %.1f h sleep", s), systemImage: "bed.double.fill").font(.subheadline)
            }
        }
        .card()
    }

    private var workoutsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Workouts", symbol: "dumbbell") {
                Text("\(container.body.workoutsThisWeek) this week").font(.caption.weight(.semibold))
            }
            if container.body.workouts.isEmpty {
                Text("No workouts in Health yet. Log one in Lyfta or Strava and pull to refresh.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(container.body.workouts.prefix(6)) { w in
                HStack {
                    Text(w.kind).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Int(w.minutes)) min\(w.distanceKm.map { String(format: " · %.1f km", $0) } ?? "")").font(.caption).foregroundStyle(.secondary)
                    Text(w.start.formatted(.dateTime.weekday(.abbreviated).day())).font(.caption2).foregroundStyle(.tertiary)
                }
            }
        }
        .card()
    }

    @ViewBuilder
    private var weightCard: some View {
        let body = container.body
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { body.showWeight }, set: { body.showWeight = $0 })) {
                Label("Weekly weight trend", systemImage: "scalemass")
            }
            if body.showWeight {
                if weightUnlocked || !container.flags.isOn(.faceIDPrivate) {
                    let trend = body.weeklyWeightTrend
                    if trend.count < 2 {
                        Text("Needs a couple of weeks of weigh-ins in Health. Only weekly averages are shown — no daily numbers.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Chart(trend, id: \.week) { p in
                            LineMark(x: .value("Week", p.week), y: .value("kg", p.kg)).interpolationMethod(.catmullRom)
                            PointMark(x: .value("Week", p.week), y: .value("kg", p.kg))
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 120)
                        Text("Weekly average. Trends matter, single days don't. You're doing fine.").font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Button("Unlock with Face ID") { Task { weightUnlocked = await PrivacyLock.authenticate(reason: "Show your weight trend") } }
                }
            }
        }
        .card()
    }
}

/// Face ID gate for private sections (CLAUDE.md §12).
enum PrivacyLock {
    static func authenticate(reason: String) async -> Bool {
        let ctx = LAContext()
        var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        return (try? await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

struct FocusView: View {
    @Environment(AppContainer.self) private var container
    @State private var minutes = 25
    @State private var kind: FocusService.Kind = .study
    @State private var subject: String?

    var body: some View {
        let focus = container.focus
        Dashboard {
            if let r = focus.running {
                VStack(spacing: 16) {
                    if let stage = container.creature.currentStage, let line = container.creature.line {
                        LivingCreatureView(sprite: stage.sprite, lineID: line.id, lineColor: Theme.lineColor(line.color), mood: .studying, size: 140)
                    }
                    Text(timerInterval: Date()...max(Date(), r.end), countsDown: true)
                        .font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit())
                    Text("\(r.kind.label)\(r.subject.map { " · \($0)" } ?? "")").foregroundStyle(.secondary)
                    Button("I'm done") { Task { await focus.finish() } }.buttonStyle(PixelButtonStyle())
                }
                .frame(maxWidth: .infinity)
                .card(tint: Theme.mind)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Kind", selection: $kind) {
                        ForEach(FocusService.Kind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Stepper("\(minutes) minutes", value: $minutes, in: 5...120, step: 5)
                    if kind == .study, !container.uni.activeSubjects.isEmpty {
                        Picker("Subject", selection: $subject) {
                            Text("None").tag(String?.none)
                            ForEach(container.uni.activeSubjects) { Text($0.code).tag(String?.some($0.code)) }
                        }
                    }
                    Button("Start focus") { Task { await focus.start(minutes: minutes, kind: kind, subject: subject) } }
                        .buttonStyle(PixelButtonStyle(fill: Theme.mind))
                    if let last = focus.lastCompleted {
                        Text("Last session: \(Int(last)) min. Nice.").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Shows a countdown on your lock screen. Study focus damages exam bosses.").font(.caption).foregroundStyle(.secondary)
                }
                .card()
            }
        }
        .navigationTitle("Focus")
    }
}
