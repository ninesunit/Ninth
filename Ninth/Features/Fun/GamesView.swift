import SwiftUI
import GRDB

/// Mini-games (CLAUDE.md §7.9). Original, tiny, starring the creature. Spark XP capped daily.
struct GamesView: View {
    @Environment(AppContainer.self) private var container
    @State private var bests: [String: Int] = [:]

    var body: some View {
        Dashboard {
            Text("Daily best scores give Spark XP (once per game per day).").font(.caption).foregroundStyle(.secondary)
            NavigationLink { HopRunGame { await finish("hop", $0) } } label: {
                Tile(symbol: "figure.run", title: "Hop Run", subtitle: "Tap to jump. Best: \(bests["hop"] ?? 0)", color: Theme.green)
            }
            NavigationLink { QuickDrawGame { await finish("draw", $0) } } label: {
                Tile(symbol: "bolt.fill", title: "Quick Draw", subtitle: "Reaction test. Best: \(bests["draw"].map { "\($0) pts" } ?? "—")", color: Theme.gold)
            }
            NavigationLink { EchoGame { await finish("echo", $0) } } label: {
                Tile(symbol: "square.grid.2x2.fill", title: "Echo", subtitle: "Repeat the pattern. Best: \(bests["echo"] ?? 0)", color: Theme.purple)
            }
        }
        .buttonStyle(.plain)
        .navigationTitle("Games")
        .task { await loadBests() }
    }

    private func loadBests() async {
        bests = (try? await container.db.reader.read { db in
            try Dictionary(uniqueKeysWithValues: Row.fetchAll(db, sql: "SELECT game, MAX(score) AS best FROM gameScore GROUP BY game").map { ($0["game"] as String, $0["best"] as Int) })
        }) ?? [:]
    }

    private func finish(_ game: String, _ score: Int) async {
        let entry = GameScore(game: game, date: Date(), score: score)
        _ = try? await container.db.writer.write { db in var e = entry; try e.insert(db) }
        let key = "game.xp.\(game).\(NoteDate.format(Date(), includeTime: false))"
        if !UserDefaults.standard.bool(forKey: key), score > 0 {
            UserDefaults.standard.set(true, forKey: key)
            container.creature.award([.spark: 5, .bond: 1], reason: "played \(game)")
        }
        await loadBests()
    }
}

// MARK: - Hop Run (endless runner)

@MainActor
@Observable
final class HopRunModel {
    var y: Double = 0          // height above ground (points)
    var vy: Double = 0
    var obstacles: [Double] = [] // x positions
    var speed: Double = 220
    var distance: Double = 0
    var over = false
    var started = false
    private var last: Date?
    private var nextSpawn: Double = 1.2

    func reset() { y = 0; vy = 0; obstacles = []; speed = 220; distance = 0; over = false; started = true; last = nil; nextSpawn = 1.2 }

    func jump() {
        if !started || over { reset(); return }
        if y <= 0.5 { vy = 520; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    }

    func step(_ now: Date, width: Double) {
        guard started, !over else { last = now; return }
        let dt = min(0.05, now.timeIntervalSince(last ?? now))
        last = now
        vy -= 1500 * dt
        y = max(0, y + vy * dt)
        if y == 0 { vy = max(0, vy) }
        speed += 6 * dt
        distance += speed * dt
        obstacles = obstacles.map { $0 - speed * dt }.filter { $0 > -40 }
        nextSpawn -= dt
        if nextSpawn <= 0 {
            obstacles.append(width + 20)
            nextSpawn = Double.random(in: 0.8...1.8) * (220 / speed)
        }
        // creature occupies x 50...90, obstacle is 24 wide x 30 tall
        if obstacles.contains(where: { $0 < 90 && $0 + 24 > 56 }) && y < 30 {
            over = true
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    var score: Int { Int(distance / 10) }
}

struct HopRunGame: View {
    @Environment(AppContainer.self) private var container
    var onFinish: (Int) async -> Void
    @State private var model = HopRunModel()
    @State private var reported = false

    @State private var width: Double = 390

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                Theme.background
                Rectangle().fill(Theme.outline).frame(height: 4).offset(y: -60)
                ForEach(Array(model.obstacles.enumerated()), id: \.offset) { _, x in
                    Rectangle().fill(Theme.rose).frame(width: 24, height: 30)
                        .overlay(Rectangle().strokeBorder(Theme.black, lineWidth: 2))
                        .offset(x: x, y: -64)
                }
                if let stage = container.creature.currentStage {
                    CreatureSpriteView(sprite: stage.sprite, lineColor: Theme.lineColor(container.creature.line?.color ?? ""), size: 64, animated: false)
                        .frame(width: 64, height: 64)
                        .offset(x: 40, y: -64 - model.y)
                }
                VStack {
                    Text("\(model.score)").font(.system(size: 40, weight: .heavy, design: .rounded).monospacedDigit())
                    if !model.started { Text("Tap to start, tap to jump").font(.headline) }
                    if model.over { Text("Bonk! Tap to retry").font(.headline).foregroundStyle(Theme.rose) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 40)
            }
            .onAppear { width = geo.size.width }
        }
        .task {
            // ~60 fps game loop, outside of view updates.
            while !Task.isCancelled {
                model.step(Date(), width: width)
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { reported = false; model.jump() }
        .onChange(of: model.over) { _, over in
            if over && !reported { reported = true; Task { await onFinish(model.score) } }
        }
        .navigationTitle("Hop Run")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Quick Draw (reaction)

struct QuickDrawGame: View {
    var onFinish: (Int) async -> Void
    enum Phase { case idle, waiting, now(Date), result(Int), early }
    @State private var phase: Phase = .idle
    @State private var round = 0
    @State private var times: [Int] = []
    @State private var task: Task<Void, Never>?

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            VStack(spacing: 12) {
                switch phase {
                case .idle: Text("Tap when the screen turns gold.\n5 rounds.").multilineTextAlignment(.center)
                case .waiting: Text("Wait for it…")
                case .now: Text("NOW!").font(.system(size: 64, weight: .heavy))
                case .result(let ms): Text("\(ms) ms").font(.system(size: 48, weight: .heavy)); Text(round < 5 ? "Tap for next" : "Done! Avg \(avg) ms")
                case .early: Text("Too early 😅").font(.largeTitle.bold()); Text("Tap to retry this round")
                }
                if !times.isEmpty { Text("Round \(min(round, 5))/5").font(.caption) }
            }
            .font(.title2.weight(.semibold))
            .foregroundStyle(Theme.black)
        }
        .contentShape(Rectangle())
        .onTapGesture { tap() }
        .navigationTitle("Quick Draw")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var avg: Int { times.isEmpty ? 0 : times.reduce(0, +) / times.count }

    private var background: Color {
        switch phase {
        case .now: Theme.gold
        case .early: Theme.rose
        case .waiting: Theme.lavender
        default: Theme.paper
        }
    }

    private func tap() {
        switch phase {
        case .idle, .early:
            start()
        case .result:
            if round >= 5 { round = 0; times = []; phase = .idle } else { start() }
        case .waiting:
            task?.cancel()
            phase = .early
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .now(let t):
            let ms = Int(Date().timeIntervalSince(t) * 1000)
            times.append(ms)
            round += 1
            phase = .result(ms)
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            if round >= 5 { Task { await onFinish(max(0, 1000 - avg)) } }
        }
    }

    private func start() {
        phase = .waiting
        task = Task {
            try? await Task.sleep(for: .seconds(Double.random(in: 1.5...4)))
            guard !Task.isCancelled else { return }
            phase = .now(Date())
        }
    }
}

// MARK: - Echo (memory sequence)

struct EchoGame: View {
    var onFinish: (Int) async -> Void
    @State private var sequence: [Int] = []
    @State private var input: [Int] = []
    @State private var lit: Int?
    @State private var showing = false
    @State private var message = "Tap Start"
    private let colors: [Color] = [Theme.rose, Theme.gold, Theme.green, Theme.blue]

    var body: some View {
        VStack(spacing: 20) {
            Text(message).font(.title2.bold())
            Text("Score: \(max(0, sequence.count - 1))").font(.headline.monospacedDigit())
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                ForEach(0..<4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 14)
                        .fill(colors[i].opacity(lit == i ? 1 : 0.35))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.black, lineWidth: 3))
                        .frame(height: 130)
                        .scaleEffect(lit == i ? 1.05 : 1)
                        .onTapGesture { press(i) }
                        .accessibilityLabel("Pad \(i + 1)")
                }
            }
            Button(sequence.isEmpty ? "Start" : "Restart") { sequence = []; next() }
                .buttonStyle(PixelButtonStyle(fill: Theme.purple))
        }
        .padding()
        .navigationTitle("Echo")
    }

    private func next() {
        sequence.append(Int.random(in: 0..<4))
        input = []
        showing = true
        message = "Watch…"
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            for s in sequence {
                withAnimation(.easeOut(duration: 0.12)) { lit = s }
                try? await Task.sleep(for: .milliseconds(420))
                withAnimation { lit = nil }
                try? await Task.sleep(for: .milliseconds(160))
            }
            showing = false
            message = "Your turn"
        }
    }

    private func press(_ i: Int) {
        guard !showing, !sequence.isEmpty else { return }
        withAnimation(.easeOut(duration: 0.1)) { lit = i }
        Task { try? await Task.sleep(for: .milliseconds(150)); withAnimation { lit = nil } }
        input.append(i)
        if input[input.count - 1] != sequence[input.count - 1] {
            message = "Oops! Score \(sequence.count - 1)"
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            let score = sequence.count - 1
            sequence = []
            Task { await onFinish(score) }
        } else if input.count == sequence.count {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            next()
        }
    }
}
