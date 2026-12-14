import SwiftUI
import GRDB
import UserNotifications

// MARK: - Prank kit (Vexel spirit): purely local visuals, always exit-able.

struct PrankKitView: View {
    @State private var active: Prank?
    @State private var notifTitle = "Ninth"
    @State private var notifBody = ""
    @State private var delay = 10.0
    @State private var scheduled = false

    enum Prank: String, Identifiable, CaseIterable { case hacked, glitch, battery; var id: String { rawValue } }

    var body: some View {
        Dashboard {
            Text("Hand your phone to a friend, start a prank, enjoy. Everything is local — nothing is sent anywhere. **Exit any prank: long-press for 1 second or triple-tap.**")
                .font(.subheadline).card(tint: Theme.purple)
            Button { active = .hacked } label: { Tile(symbol: "lock.trianglebadge.exclamationmark", title: "“Phone hacked”", subtitle: "Green terminal text, fake countdown", color: Theme.green) }
            Button { active = .glitch } label: { Tile(symbol: "waveform.path.ecg.rectangle", title: "Glitch", subtitle: "Screen shakes and tears", color: Theme.rose) }
            Button { active = .battery } label: { Tile(symbol: "battery.0percent", title: "1% battery", subtitle: "Panic-inducing low battery screen", color: Theme.gold) }

            SectionHeader("Fake notification", symbol: "bell.badge")
            VStack(alignment: .leading, spacing: 8) {
                TextField("Title", text: $notifTitle)
                TextField("Message (keep it harmless)", text: $notifBody, axis: .vertical)
                Stepper("Arrives in \(Int(delay)) s", value: $delay, in: 5...120, step: 5)
                Button(scheduled ? "Scheduled ✓ — lock the phone" : "Schedule") {
                    Task {
                        let c = UNMutableNotificationContent()
                        c.title = notifTitle; c.body = notifBody; c.sound = .default
                        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "prank.\(UUID().uuidString)", content: c,
                                                                                                trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)))
                        scheduled = true
                    }
                }
                .buttonStyle(PixelButtonStyle(fill: Theme.purple))
                .disabled(notifBody.isEmpty)
                Text("It shows as a notification from Ninth with your text. Don't impersonate banks or real people.").font(.caption2).foregroundStyle(.secondary)
            }
            .card()
        }
        .buttonStyle(.plain)
        .navigationTitle("Prank kit")
        .fullScreenCover(item: $active) { prank in
            PrankScreen(prank: prank) { active = nil }
        }
    }
}

struct PrankScreen: View {
    var prank: PrankKitView.Prank
    var exit: () -> Void
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSince(start)
            ZStack {
                switch prank {
                case .hacked: hacked(t)
                case .glitch: glitch(t)
                case .battery: battery
                }
            }
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .onLongPressGesture(minimumDuration: 1) { exit() }
        .onTapGesture(count: 3) { exit() }
        .onAppear { UINotificationFeedbackGenerator().notificationOccurred(.error) }
        .accessibilityAction(named: "Exit prank") { exit() }
    }

    private func hacked(_ t: Double) -> some View {
        let lines = Int(t * 9)
        return ZStack(alignment: .topLeading) {
            Color.black
            VStack(alignment: .leading, spacing: 2) {
                ForEach(0..<min(lines, 38), id: \.self) { i in
                    Text(Self.fakeLines[(i + lines / 38 * 7) % Self.fakeLines.count])
                        .font(.system(size: 12, design: .monospaced)).foregroundStyle(.green)
                }
            }
            .padding(.top, 60).padding(.horizontal, 12)
            VStack(spacing: 10) {
                Spacer()
                Text("⚠ DEVICE COMPROMISED ⚠").font(.system(size: 22, weight: .heavy, design: .monospaced)).foregroundStyle(.red)
                Text("Uploading photos… \(min(100, Int(t * 7)))%").font(.system(size: 16, design: .monospaced)).foregroundStyle(.green)
                Text("Self-destruct in 00:\(String(format: "%02d", max(0, 30 - Int(t))))").font(.system(size: 16, design: .monospaced)).foregroundStyle(.red)
                Spacer().frame(height: 80)
            }
            .frame(maxWidth: .infinity)
            .opacity(Int(t * 2) % 2 == 0 ? 1 : 0.6)
        }
    }

    static let fakeLines = [
        "> ssh root@192.168.0.69", "> bypassing faceid.......... OK", "> dumping /var/mobile/Photos", "> injecting payload [██████░░░░]",
        "> decrypting keychain... 42%", "> sudo rm -rf /memes --force", "> uploading to darkweb.local", "> spoofing GPS → Antarctica",
        "> reading WhatsApp... wow.", "> disabling alarm for tomorrow", "> ordering 400 nasi lemak", "> kernel_task: lol",
    ]

    private func glitch(_ t: Double) -> some View {
        ZStack {
            Color.white
            ForEach(0..<12, id: \.self) { i in
                let seed = Double(i) * 7.3 + floor(t * 12)
                Rectangle()
                    .fill([Color.red, .green, .blue, .black, .white, .purple][Int(seed) % 6].opacity(0.85))
                    .frame(height: CGFloat(10 + Int(seed * 13) % 60))
                    .offset(x: CGFloat(sin(seed) * 40), y: CGFloat(Int(seed * 97) % 900) - 450)
            }
            Text("ERR_0x\(String(Int(t * 1000) % 65535, radix: 16).uppercased())")
                .font(.system(size: 30, weight: .black, design: .monospaced))
                .foregroundStyle(.black)
                .offset(x: CGFloat(sin(t * 50) * 8))
        }
        .offset(x: CGFloat(sin(t * 40) * 6), y: CGFloat(cos(t * 33) * 6))
    }

    private var battery: some View {
        ZStack {
            Color.black
            VStack(spacing: 18) {
                Image(systemName: "battery.0percent").font(.system(size: 90)).foregroundStyle(.red)
                Text("1% Battery Remaining").font(.title2.weight(.semibold)).foregroundStyle(.white)
                Text("Your iPhone will shut down soon.").foregroundStyle(.gray)
            }
        }
    }
}

// MARK: - Recaps + creature card

struct RecapsView: View {
    @Environment(AppContainer.self) private var container
    @State private var month: MonthStats?

    var body: some View {
        Dashboard {
            SectionHeader("This month", symbol: "calendar")
            if let month {
                let card = MonthCard(stats: month, sprite: container.creature.currentStage?.sprite ?? "", name: container.creature.displayName,
                                     color: Theme.lineColor(container.creature.line?.color ?? ""))
                card
                if let image = ImageRenderer(content: card.frame(width: 360).padding().background(Theme.background)).uiImage {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview("My month with Ninth", image: Image(uiImage: image))) {
                        Label("Share month card", systemImage: "square.and.arrow.up")
                    }
                }
            } else { ProgressView() }

            SectionHeader("Creature card", symbol: "person.crop.square")
            if container.creature.state != nil {
                let cc = CreatureCard()
                cc
                if let image = ImageRenderer(content: cc.environment(container).frame(width: 340).padding().background(Theme.background)).uiImage {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview("My creature", image: Image(uiImage: image))) {
                        Label("Share creature card", systemImage: "square.and.arrow.up")
                    }
                }
            }

            NavigationLink { SeasonRecapView() } label: {
                Tile(symbol: "sparkles", title: "Season recap", subtitle: "Your trimester as a story", color: Theme.purple)
            }
            .buttonStyle(.plain)
        }
        .navigationTitle("Recaps")
        .task { month = await MonthStats.load(db: container.db, since: ReminderPlanner.calendar.dateInterval(of: .month, for: Date())?.start ?? Date()) }
    }
}

struct MonthStats: Sendable {
    var xp: Int, captures: Int, workouts: Int, steps: Int, focusMinutes: Int, spent: Double, topPlace: String?, deadlinesDone: Int

    static func load(db: AppDatabase, since: Date) async -> MonthStats {
        (try? await db.reader.read { db in
            let xp = try Int.fetchOne(db, sql: "SELECT COALESCE(SUM(amount),0) FROM xpEvent WHERE date >= ?", arguments: [since]) ?? 0
            let caps = try NoteRecord.filter(Column("created") >= since).fetchCount(db)
            let w = try WorkoutRecord.filter(Column("start") >= since).fetchCount(db)
            let day = NoteDate.format(since, includeTime: false)
            let steps = try Int.fetchOne(db, sql: "SELECT COALESCE(SUM(steps),0) FROM healthDay WHERE day >= ?", arguments: [day]) ?? 0
            let focus = try Double.fetchOne(db, sql: "SELECT COALESCE(SUM(minutes),0) FROM focusSession WHERE start >= ?", arguments: [since]) ?? 0
            let spent = try Double.fetchOne(db, sql: "SELECT COALESCE(SUM(amount),0) FROM spend WHERE date >= ?", arguments: [since]) ?? 0
            let top = try String.fetchOne(db, sql: "SELECT name FROM place WHERE lastVisited >= ? ORDER BY visits DESC LIMIT 1", arguments: [since])
            let done = try NoteRecord.filter(Column("status") == "done" && Column("type") == "deadline" && Column("modified") >= since.timeIntervalSince1970).fetchCount(db)
            return MonthStats(xp: xp, captures: caps, workouts: w, steps: steps, focusMinutes: Int(focus), spent: spent, topPlace: top, deadlinesDone: done)
        }) ?? MonthStats(xp: 0, captures: 0, workouts: 0, steps: 0, focusMinutes: 0, spent: 0, topPlace: nil, deadlinesDone: 0)
    }
}

struct MonthCard: View {
    var stats: MonthStats
    var sprite: String
    var name: String
    var color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading) {
                    Text(Date().formatted(.dateTime.month(.wide).year())).font(.caption.weight(.heavy)).foregroundStyle(color)
                    Text("\(name)'s month").font(.title2.bold())
                }
                Spacer()
                CreatureSpriteView(sprite: sprite, lineColor: color, size: 64, animated: false)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 10) {
                stat("\(stats.xp)", "XP earned")
                stat("\(stats.captures)", "things remembered")
                stat("\(stats.deadlinesDone)", "deadlines crushed")
                stat("\(stats.workouts)", "workouts")
                stat(stats.steps >= 1000 ? "\(stats.steps / 1000)k" : "\(stats.steps)", "steps")
                stat("\(stats.focusMinutes)", "focus minutes")
            }
            if let top = stats.topPlace { Text("Most-visited spot: **\(top)**").font(.subheadline) }
        }
        .card(tint: color)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.title3.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct CreatureCard: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        let creature = container.creature
        if let state = creature.state, let stage = creature.currentStage, let line = creature.line {
            let color = Theme.lineColor(line.color)
            VStack(spacing: 10) {
                HStack {
                    Text(creature.displayName).font(.title2.weight(.heavy))
                    Spacer()
                    Text("No. \(String(format: "%03d", (creature.catalog.lines.firstIndex { $0.id == line.id } ?? 0) * 4 + state.stage))")
                        .font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                CreatureSpriteView(sprite: stage.sprite, lineColor: color, size: 140, animated: false)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 8).fill(color.opacity(0.18)))
                Text("\(stage.name) · \(line.theme) · Stage \(state.stage)").font(.caption.weight(.heavy)).foregroundStyle(color)
                Text(stage.dex).font(.caption).multilineTextAlignment(.center)
                HStack { ForEach(CreatureStat.allCases, id: \.self) { StatChip(stat: $0, value: state.xp($0)) } }
                if !state.evolutionLog.isEmpty {
                    Text(state.evolutionLog.map { "\($0.from) → \($0.to)" }.joined(separator: " · ")).font(.caption2).foregroundStyle(.secondary)
                }
                Text("Hatched \(state.hatchedAt.formatted(date: .abbreviated, time: .omitted))").font(.caption2).foregroundStyle(.tertiary)
            }
            .card(tint: color)
        }
    }
}

/// Wrapped-style story of the current chapter.
struct SeasonRecapView: View {
    @Environment(AppContainer.self) private var container
    @State private var stats: MonthStats?
    @State private var page = 0

    var body: some View {
        let chapter = container.uni.currentChapter
        TabView(selection: $page) {
            slide(Theme.purple) {
                Text(chapter?.name ?? "This season").font(.largeTitle.bold())
                Text("Your season, by Ninth").font(.title3)
            }.tag(0)
            slide(Theme.mind) {
                Text("\(stats?.captures ?? 0)").font(.system(size: 80, weight: .heavy))
                Text("things you told me. I remembered all of them.")
            }.tag(1)
            slide(Theme.rose) {
                Text("\(stats?.deadlinesDone ?? 0)").font(.system(size: 80, weight: .heavy))
                Text("deadlines crushed.")
            }.tag(2)
            slide(Theme.green) {
                Text("\(stats?.workouts ?? 0) workouts").font(.system(size: 44, weight: .heavy))
                Text("\((stats?.steps ?? 0) / 1000)k steps. Every one counted.")
            }.tag(3)
            slide(Theme.gold) {
                Text("\(stats?.focusMinutes ?? 0)").font(.system(size: 80, weight: .heavy))
                Text("minutes of focus.")
            }.tag(4)
            slide(Theme.lineColor(container.creature.line?.color ?? "")) {
                if let stage = container.creature.currentStage {
                    CreatureSpriteView(sprite: stage.sprite, lineColor: .white, size: 160)
                    Text("\(container.creature.displayName) is now \(stage.name).").font(.title2.bold())
                }
                Text("+\(stats?.xp ?? 0) XP this season. Onto the next chapter.")
            }.tag(5)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .ignoresSafeArea()
        .task { stats = await MonthStats.load(db: container.db, since: chapter?.start ?? Date().addingTimeInterval(-100 * 86_400)) }
    }

    private func slide<C: View>(_ color: Color, @ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 16) { content() }
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LinearGradient(colors: [color, Theme.black], startPoint: .top, endPoint: .bottom))
    }
}
