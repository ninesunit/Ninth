import SwiftUI
import Charts

// MARK: - Anatomy figure

/// Front or back body with muscles filled by `fills` (slug → colour). Original Nyx styling:
/// plum outline, soft lavender skin, muscles light up in the app palette.
struct AnatomyFigure: View {
    enum Side { case front, back }
    var side: Side
    var fills: [String: Color] = [:]
    var lineWidth: CGFloat = 1.2

    private static let nonMuscle: Set<String> = ["head", "hair", "hands", "feet", "knees", "ankles", "neck"]

    var body: some View {
        let a = Anatomy.shared
        let parts = side == .front ? a.front : a.back
        let box = side == .front ? a.frontBox : a.backBox
        Canvas { ctx, size in
            guard box.width > 0 else { return }
            let s = min(size.width / box.width, size.height / box.height)
            let dx = (size.width - box.width * s) / 2 - box.minX * s
            let dy = (size.height - box.height * s) / 2 - box.minY * s
            let t = CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: dx, ty: dy)
            for p in parts {
                let path = p.path.applying(t)
                let base: Color = Self.nonMuscle.contains(p.slug) ? Theme.lavender.opacity(0.55) : Theme.lavender.opacity(0.28)
                ctx.fill(path, with: .color(fills[p.slug] ?? base))
                ctx.stroke(path, with: .color(Theme.black.opacity(0.55)), lineWidth: lineWidth)
            }
        }
        .aspectRatio(box.width > 0 ? box.width / box.height : 0.5, contentMode: .fit)
        .accessibilityHidden(true)
    }

    static func side(for group: MuscleMath.Group) -> Side {
        ["back", "triceps", "traps", "hamstrings", "glutes"].contains(group.id) ? .back : .front
    }
}

struct BodyPair: View {
    var fills: [String: Color]
    var body: some View {
        HStack(spacing: 12) {
            AnatomyFigure(side: .front, fills: fills)
            AnatomyFigure(side: .back, fills: fills)
        }
    }
}

// MARK: - Recovery

struct RecoveryRing: View {
    var pct: Double
    var size: CGFloat = 70
    var body: some View {
        ZStack {
            Circle().stroke(Theme.lavender.opacity(0.2), lineWidth: size * 0.1)
            Circle().trim(from: 0, to: pct / 100)
                .stroke(MuscleMath.color(pct), style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int(pct))%").font(.system(size: size * 0.24, weight: .heavy, design: .rounded).monospacedDigit())
        }
        .frame(width: size, height: size)
        .accessibilityLabel("\(Int(pct)) percent recovered")
    }
}

struct PctBadge: View {
    var pct: Double
    var body: some View {
        Text("\(Int(pct))%").font(.caption.weight(.heavy).monospacedDigit()).foregroundStyle(Theme.black)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Capsule().fill(MuscleMath.color(pct)))
    }
}

/// Lyfta-style card: overall ring + a scroll of muscle groups with mini bodies.
struct RecoveryCard: View {
    var recovery: [String: Double]
    var sets: [MuscleMath.WorkSet]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Muscle recovery").font(.title3.bold())
                    Text("Which muscles are ready to train").font(.caption).foregroundStyle(.secondary)
                    Text(nudge).font(.caption.weight(.semibold)).foregroundStyle(Theme.purple).padding(.top, 4)
                }
                Spacer()
                RecoveryRing(pct: MuscleMath.overall(recovery))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(MuscleMath.groups.sorted { (recovery[$0.id] ?? 100) < (recovery[$1.id] ?? 100) }) { g in
                        VStack(spacing: 6) {
                            AnatomyFigure(side: AnatomyFigure.side(for: g), fills: Dictionary(uniqueKeysWithValues: g.slugs.map { ($0, Theme.rose) }))
                                .frame(height: 86)
                            PctBadge(pct: recovery[g.id] ?? 100)
                            Text(g.name).font(.caption2.weight(.semibold))
                        }
                        .frame(width: 64)
                    }
                }
            }
            NavigationLink { MuscleRecoveryView(recovery: recovery, sets: sets) } label: {
                Text("View all").font(.subheadline.weight(.bold)).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .card()
    }

    /// One line from Nyx about what to train.
    private var nudge: String {
        let ready = MuscleMath.groups.filter { (recovery[$0.id] ?? 100) >= 85 }
        let sections = Dictionary(grouping: ready, by: \.section).filter { $0.value.count >= 2 }.keys.sorted()
        if ready.count == MuscleMath.groups.count { return "Everything's fresh. Pick anything — full send." }
        if let s = sections.first { return "\(s) muscles are ready. Today's a \(s.lowercased()) day?" }
        return "Lots still recovering — a run or a light day works."
    }
}

struct MuscleRecoveryView: View {
    var recovery: [String: Double]
    var sets: [MuscleMath.WorkSet]

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    RecoveryRing(pct: MuscleMath.overall(recovery), size: 110)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Overall recovery").font(.headline)
                        Text("Average across muscle groups, based on your last 7 days of training.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }
            ForEach(["Push", "Pull", "Legs", "Core"], id: \.self) { section in
                Section(section) {
                    ForEach(MuscleMath.groups.filter { $0.section == section }) { g in
                        HStack(spacing: 14) {
                            AnatomyFigure(side: AnatomyFigure.side(for: g), fills: Dictionary(uniqueKeysWithValues: g.slugs.map { ($0, Theme.rose) }))
                                .frame(width: 44, height: 70)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(g.name).font(.headline)
                                Text(MuscleMath.lastTrained(sets, group: g).map { "Trained \($0.formatted(.relative(presentation: .named)))" } ?? "No recent exercises")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            PctBadge(pct: recovery[g.id] ?? 100)
                        }
                    }
                }
            }
        }
        .navigationTitle("Muscle recovery")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// "This week": which muscles got work (purple → rose as sets add up).
struct WeekBodyCard: View {
    var load: [String: Double]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This week").font(.title3.bold())
            Text(load.isEmpty ? "Muscles you train light up here." : "Muscles you worked in the last 7 days.").font(.caption).foregroundStyle(.secondary)
            BodyPair(fills: load.mapValues { v in v >= 10 ? Theme.rose : (v >= 5 ? Theme.purple : Theme.purple.opacity(0.55)) })
                .frame(height: 260)
            HStack(spacing: 12) {
                legend(Theme.purple.opacity(0.55), "1–4 sets"); legend(Theme.purple, "5–9"); legend(Theme.rose, "10+")
            }
            .font(.caption2)
        }
        .card()
    }
    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 12, height: 12); Text(t).foregroundStyle(.secondary) }
    }
}

// MARK: - Calendar

/// Month calendar: gym days (purple), runs (orange), other Health workouts (green).
struct WorkoutCalendar: View {
    @Environment(AppContainer.self) private var container
    @State private var month = Date()

    var body: some View {
        let cal = HeroMath.calendar
        let start = cal.dateInterval(of: .month, for: month)?.start ?? month
        let days = cal.range(of: .day, in: .month, for: start)?.count ?? 30
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let gym = Set(container.gym.sessions.map { NoteDate.format($0.start, includeTime: false) })
        let runs = Set(container.runs.runs.map { NoteDate.format($0.start, includeTime: false) }
                       + container.body.workouts.filter { $0.kind == "Run" }.map { NoteDate.format($0.start, includeTime: false) })
        let other = Set(container.body.workouts.filter { $0.kind != "Run" }.map { NoteDate.format($0.start, includeTime: false) })
        let count = (1...days).filter { d in
            let k = NoteDate.format(cal.date(byAdding: .day, value: d - 1, to: start) ?? start, includeTime: false)
            return gym.contains(k) || runs.contains(k) || other.contains(k)
        }.count
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { month = cal.date(byAdding: .month, value: -1, to: month) ?? month } label: { Image(systemName: "chevron.left") }
                Spacer()
                VStack(spacing: 0) {
                    Text(start.formatted(.dateTime.month(.wide).year())).font(.headline)
                    Text("\(count) active day\(count == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { month = cal.date(byAdding: .month, value: 1, to: month) ?? month } label: { Image(systemName: "chevron.right") }
            }
            let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(["M", "T", "W", "T", "F", "S", "S"].indices, id: \.self) { i in
                    Text(["M", "T", "W", "T", "F", "S", "S"][i]).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                }
                ForEach(0..<(lead + days), id: \.self) { i in
                    if i < lead {
                        Color.clear.frame(height: 34)
                    } else {
                        let date = cal.date(byAdding: .day, value: i - lead, to: start) ?? start
                        let k = NoteDate.format(date, includeTime: false)
                        let isToday = cal.isDateInToday(date)
                        VStack(spacing: 2) {
                            Text("\(i - lead + 1)").font(.caption.monospacedDigit().weight(isToday ? .heavy : .regular))
                            HStack(spacing: 2) {
                                if gym.contains(k) { Circle().fill(Theme.purple).frame(width: 5, height: 5) }
                                if runs.contains(k) { Circle().fill(Theme.orange).frame(width: 5, height: 5) }
                                if other.contains(k) { Circle().fill(Theme.green).frame(width: 5, height: 5) }
                            }
                            .frame(height: 5)
                        }
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(RoundedRectangle(cornerRadius: 6).fill(gym.contains(k) || runs.contains(k) || other.contains(k) ? Theme.purple.opacity(0.15) : .clear))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(isToday ? Theme.gold : .clear, lineWidth: 1.5))
                    }
                }
            }
            HStack(spacing: 12) {
                dot(Theme.purple, "Gym"); dot(Theme.orange, "Run"); dot(Theme.green, "Other")
            }
            .font(.caption2)
        }
        .card()
    }
    private func dot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Circle().fill(c).frame(width: 7, height: 7); Text(t).foregroundStyle(.secondary) }
    }
}

// MARK: - Exercise visuals

/// Square thumbnail of an exercise (first guide photo), or a muscle figure if there's no photo.
struct ExerciseThumb: View {
    var exerciseID: String
    var size: CGFloat = 56

    var body: some View {
        Group {
            if let img = ExerciseGuide.image(exerciseID, 1) ?? ExerciseGuide.image(exerciseID, 0) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                let t = MuscleMath.targets(nil, guide: ExerciseGuide.all[exerciseID])
                AnatomyFigure(side: .front, fills: Dictionary(uniqueKeysWithValues: t.primary.map { ($0, Theme.rose) })).padding(4)
            }
        }
        .frame(width: size, height: size)
        .background(Theme.cream)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.outline, lineWidth: 1.5))
    }
}

/// Exercise guide: looping start/end photos, target muscles on the body, numbered steps, your progress.
struct ExerciseGuideView: View {
    @Environment(AppContainer.self) private var container
    var exerciseID: String
    @State private var progress: [(date: Date, e1rm: Double)] = []

    var body: some View {
        let ex = container.gym.exercise(exerciseID)
        let guide = ExerciseGuide.all[exerciseID]
        let t = MuscleMath.targets(ex, guide: guide)
        var fills: [String: Color] = [:]
        for s in t.secondary { fills[s] = Theme.purple.opacity(0.6) }
        for p in t.primary { fills[p] = Theme.rose }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if (guide?.images ?? 0) > 0 {
                    TimelineView(.periodic(from: .now, by: 1.1)) { ctx in
                        let frame = (guide?.images ?? 1) > 1 ? Int(ctx.date.timeIntervalSinceReferenceDate / 1.1) % 2 : 0
                        if let img = ExerciseGuide.image(exerciseID, frame) {
                            Image(uiImage: img).resizable().scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(alignment: .bottomTrailing) {
                                    Text(frame == 0 ? "START" : "FINISH").font(.caption2.weight(.heavy)).padding(6)
                                        .background(Capsule().fill(Theme.black.opacity(0.7))).foregroundStyle(.white).padding(8)
                                }
                                .animation(.easeInOut(duration: 0.25), value: frame)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(ex?.name ?? exerciseID).font(.title.bold())
                    HStack(spacing: 6) {
                        ForEach([ex?.equipment.capitalized, guide?.level?.capitalized, guide?.mechanic?.capitalized, guide?.force?.capitalized].compactMap { $0 }, id: \.self) {
                            Text($0).font(.caption.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(Theme.purple.opacity(0.18)))
                        }
                    }
                }
                HStack(alignment: .center, spacing: 16) {
                    BodyPair(fills: fills).frame(height: 200)
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Main", systemImage: "circle.fill").foregroundStyle(Theme.rose).font(.caption.weight(.bold))
                        Text(names(t.primary)).font(.caption)
                        if !t.secondary.isEmpty {
                            Label("Also", systemImage: "circle.fill").foregroundStyle(Theme.purple).font(.caption.weight(.bold))
                            Text(names(t.secondary)).font(.caption)
                        }
                    }
                }
                .card()
                if let steps = guide?.instructions, !steps.isEmpty {
                    SectionHeader("How to do it", symbol: "list.number")
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(i + 1)").font(.caption.weight(.heavy)).foregroundStyle(Theme.black)
                                    .frame(width: 22, height: 22).background(Circle().fill(Theme.gold))
                                Text(s).font(.subheadline)
                            }
                        }
                    }
                    .card()
                }
                if progress.count > 1 {
                    SectionHeader("Your strength (est. 1RM)", symbol: "chart.line.uptrend.xyaxis")
                    Chart(progress, id: \.date) { p in
                        LineMark(x: .value("Date", p.date), y: .value("kg", p.e1rm)).foregroundStyle(Theme.purple)
                        PointMark(x: .value("Date", p.date), y: .value("kg", p.e1rm)).foregroundStyle(Theme.rose)
                    }
                    .frame(height: 160)
                    .card()
                }
                Text("Photos + steps: free-exercise-db (public domain).").font(.caption2).foregroundStyle(.tertiary)
            }
            .padding()
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .task { progress = await container.gym.progress(for: exerciseID) }
    }

    private func names(_ slugs: [String]) -> String {
        slugs.map { $0.replacingOccurrences(of: "-", with: " ").capitalized }.joined(separator: ", ")
    }
}

// MARK: - Routine detail (Lyfta-style)

struct RoutineDetailView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    var routine: RoutineRecord

    var body: some View {
        let gym = container.gym
        let items = routine.decoded
        let last = gym.sessions.first { $0.routineID == routine.id && routine.id != nil }
        var fills: [String: Color] = [:]
        for i in items {
            let t = MuscleMath.targets(gym.exercise(i.exerciseID), guide: ExerciseGuide.all[i.exerciseID])
            for s in t.secondary where fills[s] == nil { fills[s] = Theme.purple.opacity(0.6) }
            for p in t.primary { fills[p] = Theme.rose }
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(routine.name).font(.largeTitle.bold())
                Text(last.map { "Last performed \($0.start.formatted(.relative(presentation: .named))) · \($0.start.formatted(date: .abbreviated, time: .shortened))" } ?? "Not done yet")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 0) {
                    stat("\(items.reduce(0) { $0 + $1.sets })", "Sets")
                    Divider().frame(height: 40)
                    stat("~\(MuscleMath.estimatedMinutes(items)) min", "Duration")
                    Divider().frame(height: 40)
                    HStack(spacing: 4) {
                        AnatomyFigure(side: .front, fills: fills, lineWidth: 0.6)
                        AnatomyFigure(side: .back, fills: fills, lineWidth: 0.6)
                    }
                    .frame(height: 64).frame(maxWidth: .infinity)
                }
                .padding(.vertical, 8)
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.outline, lineWidth: 1.5))
                ForEach(Array(items.enumerated()), id: \.offset) { _, i in
                    NavigationLink { ExerciseGuideView(exerciseID: i.exerciseID) } label: {
                        HStack(spacing: 14) {
                            ExerciseThumb(exerciseID: i.exerciseID, size: 70)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(gym.exercise(i.exerciseID)?.name ?? i.exerciseID).font(.headline)
                                Text("\(i.sets) sets • \(i.reps) reps • rest \(i.restSeconds)s").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "info.circle").foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
            .padding(.bottom, 80)
        }
        .background(Theme.background)
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await gym.start(routine); SoundFX.shared.play(.whoosh) }
            } label: {
                Text("Start workout").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(PixelButtonStyle(fill: Theme.cream, foreground: Theme.black))
            .padding(.horizontal).padding(.bottom, 8)
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 2) {
            Text(l).font(.caption).foregroundStyle(.secondary)
            Text(v).font(.title3.bold())
        }
        .frame(maxWidth: .infinity)
    }
}
