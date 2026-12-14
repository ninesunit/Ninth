import SwiftUI
import Charts
import UniformTypeIdentifiers

/// Train tab: Gym · Run · Health.
struct TrainView: View {
    @Environment(AppContainer.self) private var container
    @State private var section = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $section) {
                Text("Gym").tag(0); Text("Run").tag(1); Text("Health").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)
            switch section {
            case 0: GymHomeView()
            case 1: RunHomeView()
            default: BodyView()
            }
        }
        .background(Theme.background)
        .navigationTitle("Train")
        .fullScreenCover(isPresented: Binding(get: { container.gym.active != nil }, set: { _ in })) {
            ActiveWorkoutView()
        }
        .fullScreenCover(isPresented: Binding(get: { container.runs.state != .idle }, set: { _ in })) {
            LiveRunView()
        }
    }
}

struct GymHomeView: View {
    @Environment(AppContainer.self) private var container
    @State private var importing = false
    @State private var importResult: String?
    @State private var muscles: [(muscle: String, sets: Int)] = []
    @State private var prs: [(exercise: String, e1rm: Double, best: String)] = []
    @State private var workSets: [MuscleMath.WorkSet] = []
    @State private var recovery: [String: Double] = [:]

    var body: some View {
        let gym = container.gym
        Dashboard {
            RecoveryCard(recovery: recovery, sets: workSets)
            if let summary = gym.lastPRs.isEmpty ? nil : gym.lastPRs {
                VStack(alignment: .leading, spacing: 4) {
                    Label("New PRs last session", systemImage: "trophy.fill").font(.headline).foregroundStyle(Theme.gold)
                    ForEach(summary.prefix(5), id: \.self) { Text($0).font(.caption) }
                }
                .card(tint: Theme.gold)
            }
            if let today = gym.todaysRoutine {
                VStack(alignment: .leading, spacing: 8) {
                    Text("TODAY'S PLAN").font(.caption.weight(.heavy)).foregroundStyle(Theme.body)
                    Text(today.name).font(.largeTitle.bold())
                    Text(today.decoded.compactMap { gym.exercise($0.exerciseID)?.name }.joined(separator: " · "))
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let d = gym.daysSinceLastSession { Text(d == 0 ? "You trained today already — bonus round?" : "Last session \(d) day\(d == 1 ? "" : "s") ago.").font(.caption) }
                    Button { Task { await gym.start(today) } } label: { Label("Start \(today.name)", systemImage: "play.fill") }
                        .buttonStyle(PixelButtonStyle(fill: Theme.body, foreground: Theme.black))
                    Text("Weights are pre-filled from last time, with a bump when you earned it.").font(.caption2).foregroundStyle(.secondary)
                }
                .card(tint: Theme.body)
            }
            HStack(spacing: 10) {
                Button { Task { await gym.start(nil) } } label: { Tile(symbol: "plus", title: "Empty workout", subtitle: "Add exercises as you go", color: Theme.sky) }
                Menu {
                    ForEach(TrainMath.Program.allCases) { p in
                        Button { Task { await gym.setProgram(p) } } label: { Label(p.rawValue, systemImage: gym.program == p ? "checkmark" : "") }
                    }
                } label: { Tile(symbol: "list.bullet.rectangle", title: "Program", subtitle: gym.program?.rawValue ?? "Pick one", color: Theme.purple) }
            }
            .buttonStyle(.plain)

            SectionHeader("Routines", symbol: "rectangle.stack")
            ForEach(gym.routines) { r in
                NavigationLink { RoutineDetailView(routine: r) } label: {
                    HStack(spacing: 12) {
                        HStack(spacing: -18) {
                            ForEach(Array(r.decoded.prefix(3).enumerated()), id: \.offset) { _, i in ExerciseThumb(exerciseID: i.exerciseID, size: 44) }
                        }
                        VStack(alignment: .leading) {
                            Text(r.name).font(.headline)
                            Text("\(r.decoded.count) exercises · ~\(MuscleMath.estimatedMinutes(r.decoded)) min").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button { Task { await gym.start(r) } } label: {
                            Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Theme.body)
                        }
                        .accessibilityLabel("Start \(r.name)")
                    }
                    .card()
                }
                .buttonStyle(.plain)
            }

            WeekBodyCard(load: MuscleMath.load(workSets))
            WorkoutCalendar()

            if !muscles.isEmpty {
                SectionHeader("Sets per muscle · 7 days", symbol: "chart.bar")
                Chart(muscles, id: \.muscle) { m in
                    BarMark(x: .value("Sets", m.sets), y: .value("Muscle", m.muscle.capitalized))
                        .foregroundStyle(Theme.body.gradient)
                        .annotation(position: .trailing) { Text("\(m.sets)").font(.caption2) }
                }
                .frame(height: CGFloat(muscles.count) * 26 + 20)
                .card()
            }
            if !prs.isEmpty {
                SectionHeader("Personal records", symbol: "trophy")
                VStack(spacing: 6) {
                    ForEach(prs, id: \.exercise) { p in
                        HStack {
                            Text(p.exercise).font(.subheadline)
                            Spacer()
                            Text(p.best).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            Text("\(Int(p.e1rm)) kg").font(.subheadline.bold().monospacedDigit())
                        }
                    }
                }
                .card()
            }
            SectionHeader("History", symbol: "clock")
            if gym.sessions.isEmpty { Text("No sessions yet. Import your Lyfta/Hevy history below.").font(.subheadline).foregroundStyle(.secondary).card() }
            ForEach(gym.sessions.prefix(15)) { s in
                NavigationLink { SessionDetailView(session: s) } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(s.name).font(.headline)
                            Text(s.start.formatted(.dateTime.weekday(.abbreviated).day().month())).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Int(s.volume)) kg").font(.subheadline.monospacedDigit())
                    }
                    .card()
                }
                .buttonStyle(.plain)
            }
            Button { importing = true } label: { Label("Import history (Lyfta / Hevy / Strong CSV)", systemImage: "square.and.arrow.down") }
            if let importResult { Text(importResult).font(.caption) }
        }
        .task {
            await gym.reload()
            workSets = await gym.recentWorkSets(days: 7)
            recovery = MuscleMath.recovery(workSets)
            muscles = await gym.weeklySetsPerMuscle()
            prs = await gym.personalRecords()
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText, .plainText, .data]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            if scoped { url.stopAccessingSecurityScopedResource() }
            Task { importResult = await gym.importCSV(text); prs = await gym.personalRecords() }
        }
    }
}

struct SessionDetailView: View {
    @Environment(AppContainer.self) private var container
    var session: GymSession
    @State private var sets: [GymSet] = []

    var body: some View {
        List {
            ForEach(Dictionary(grouping: sets, by: \.exerciseID).sorted { $0.key < $1.key }, id: \.key) { id, group in
                Section(container.gym.exercise(id)?.name ?? id) {
                    ForEach(group) { s in
                        HStack {
                            Text("\(s.idx + 1)").foregroundStyle(.secondary).frame(width: 24)
                            Text(s.weight > 0 ? "\(MoneyMath.format(s.weight)) kg × \(s.reps)" : "\(s.reps) reps")
                            Spacer()
                            if s.isPR { Image(systemName: "trophy.fill").foregroundStyle(Theme.gold) }
                        }
                    }
                }
            }
        }
        .navigationTitle(session.name)
        .task { sets = await container.gym.sets(for: session) }
    }
}

/// The live workout screen.
struct ActiveWorkoutView: View {
    @Environment(AppContainer.self) private var container
    @State private var addingExercise = false
    @State private var summary: String?
    @State private var confirmDiscard = false

    var body: some View {
        let gym = container.gym
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let a = gym.active {
                        HStack {
                            Text(timerInterval: a.start...Date.distantFuture, countsDown: false).font(.title3.monospacedDigit().bold())
                            Spacer()
                            let done = a.exercises.flatMap(\.sets).filter(\.done)
                            Text("\(done.count) sets · \(Int(done.reduce(0) { $0 + $1.weight * Double($1.reps) })) kg").font(.subheadline).foregroundStyle(.secondary)
                        }
                        ForEach(Array(a.exercises.enumerated()), id: \.element.id) { i, ex in
                            ExerciseCard(index: i, item: ex)
                        }
                        Button { addingExercise = true } label: { Label("Add exercise", systemImage: "plus") }
                            .buttonStyle(PixelButtonStyle(fill: Theme.sky, foreground: Theme.black))
                    }
                }
                .padding()
                .padding(.bottom, 80)
            }
            .background(Theme.background)
            .overlay(alignment: .bottom) { restBar }
            .navigationTitle(gym.active?.name ?? "Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Discard", role: .destructive) { confirmDiscard = true } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Finish") { Task { summary = await gym.finish() ?? "Nothing logged — no sets ticked." } }.bold()
                }
            }
            .sheet(isPresented: $addingExercise) { ExercisePicker { id in Task { await gym.addExercise(id) } } }
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive) { gym.discard() }
            }
            .alert("Workout saved 💪", isPresented: Binding(get: { summary != nil }, set: { if !$0 { summary = nil } })) {
                Button("Nice") { summary = nil }
            } message: { Text(summary ?? "") }
        }
    }

    @ViewBuilder
    private var restBar: some View {
        if let end = container.gym.restEndsAt, end > Date() {
            HStack {
                Image(systemName: "timer")
                Text("Rest")
                Text(timerInterval: Date()...end, countsDown: true).monospacedDigit().bold()
                Spacer()
                Button("+30s") { container.gym.startRest(Int(end.timeIntervalSinceNow) + 30) }
                Button("Skip") { container.gym.skipRest() }.bold()
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(Theme.body))
            .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).strokeBorder(Theme.black, lineWidth: 2))
            .foregroundStyle(Theme.black)
            .padding()
        }
    }
}

struct ExerciseCard: View {
    @Environment(AppContainer.self) private var container
    var index: Int
    var item: GymStore.ActiveExercise
    @State private var showGuide = false

    var body: some View {
        let gym = container.gym
        let ex = gym.exercise(item.exerciseID)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { showGuide = true } label: { ExerciseThumb(exerciseID: item.exerciseID, size: 48) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("How to do \(ex?.name ?? "this")")
                VStack(alignment: .leading) {
                    Text(ex?.name ?? item.exerciseID).font(.headline)
                    Text("\(ex?.muscle.capitalized ?? "") · rest \(item.restSeconds)s").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    if ex?.equipment == "barbell", let w = item.sets.first?.weight, w > 20 {
                        Text("Plates per side: " + TrainMath.plates(total: w).map { MoneyMath.format($0) }.joined(separator: " + "))
                    }
                    Button("Remove", role: .destructive) { gym.removeExercise(at: index) }
                } label: { Image(systemName: "ellipsis").padding(8) }
            }
            if let note = item.note { Label(note, systemImage: "arrow.up.right").font(.caption).foregroundStyle(Theme.green) }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                GridRow {
                    Text("SET").gridColumnAlignment(.center); Text("PREVIOUS"); Text(ex?.usesWeight == false ? "" : "KG"); Text(ex?.isTimed == true ? "SEC" : "REPS"); Text("")
                }
                .font(.caption2.weight(.heavy)).foregroundStyle(.secondary)
                ForEach(Array(item.sets.enumerated()), id: \.element.id) { si, s in
                    GridRow {
                        Text(s.isWarmup ? "W" : "\(si + 1)").font(.subheadline.bold()).foregroundStyle(s.isWarmup ? Theme.orange : .primary)
                            .onTapGesture { toggleWarmup(si) }
                        Text(s.previous ?? "—").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        if ex?.usesWeight == false { Text("") } else {
                            NumberField(value: Binding(get: { s.weight }, set: { v in update(si, { set, val in set.weight = val })(v) }), decimals: true)
                        }
                        NumberField(value: Binding(get: { Double(s.reps) }, set: { v in update(si, { set, val in set.reps = Int(val) })(v) }), decimals: false)
                        Button { Task { await gym.toggle(index, si) } } label: {
                            Image(systemName: s.done ? "checkmark.square.fill" : "square").font(.title2)
                                .foregroundStyle(s.done ? Theme.green : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 2)
                    .background(s.done ? Theme.green.opacity(0.12) : .clear)
                    if !s.prs.isEmpty {
                        GridRow { Text(""); Label(s.prs.joined(separator: " · "), systemImage: "trophy.fill").font(.caption2).foregroundStyle(Theme.gold).gridCellColumns(4) }
                    }
                }
            }
            Button { gym.addSet(to: index) } label: { Label("Add set", systemImage: "plus").font(.subheadline) }
        }
        .card()
        .sheet(isPresented: $showGuide) {
            NavigationStack {
                ExerciseGuideView(exerciseID: item.exerciseID)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showGuide = false } } }
            }
        }
    }

    private func update(_ si: Int, _ change: @escaping (inout GymStore.ActiveSet, Double) -> Void) -> (Double) -> Void {
        { v in
            guard var a = container.gym.active, index < a.exercises.count, si < a.exercises[index].sets.count else { return }
            change(&a.exercises[index].sets[si], v)
            container.gym.active = a
        }
    }

    private func toggleWarmup(_ si: Int) {
        guard var a = container.gym.active else { return }
        a.exercises[index].sets[si].isWarmup.toggle()
        container.gym.active = a
    }
}

/// Compact numeric field for the set grid.
struct NumberField: View {
    @Binding var value: Double
    var decimals: Bool
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("0", text: $text)
            .keyboardType(decimals ? .decimalPad : .numberPad)
            .multilineTextAlignment(.center)
            .font(.subheadline.monospacedDigit().bold())
            .frame(width: 56)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.background))
            .focused($focused)
            .onAppear { text = format(value) }
            .onChange(of: value) { _, v in if !focused { text = format(v) } }
            .onChange(of: focused) { _, f in if !f { value = Double(text.replacingOccurrences(of: ",", with: ".")) ?? value; text = format(value) } }
    }

    private func format(_ v: Double) -> String { decimals ? MoneyMath.format(v) : String(Int(v)) }
}

struct ExercisePicker: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    var onPick: (String) -> Void
    @State private var query = ""

    var body: some View {
        NavigationStack {
            let list = container.gym.library.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.muscle.localizedCaseInsensitiveContains(query) }
            List {
                ForEach(Dictionary(grouping: list, by: \.muscle).sorted { $0.key < $1.key }, id: \.key) { muscle, items in
                    Section(muscle.capitalized) {
                        ForEach(items) { e in
                            Button { onPick(e.id); dismiss() } label: {
                                HStack(spacing: 12) {
                                    ExerciseThumb(exerciseID: e.id, size: 48)
                                    VStack(alignment: .leading) {
                                        Text(e.name)
                                        Text(e.equipment.capitalized).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Search exercises or muscles")
            .navigationTitle("Add exercise")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}
