import SwiftUI
import Charts
import PhotosUI

struct MoreView: View {
    @Environment(AppContainer.self) private var container
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        Dashboard {
            LazyVGrid(columns: columns, spacing: 12) {
                NavigationLink { FoodView() } label: { Tile(symbol: "fork.knife", title: "Eat", subtitle: "Where should we eat?", color: Theme.orange) }
                NavigationLink { MoneyView() } label: {
                    Tile(symbol: "creditcard", title: "Money", subtitle: "RM\(MoneyMath.format(container.life.safeToSpendToday)) safe today", color: Theme.gold)
                }
                NavigationLink { FocusView() } label: { Tile(symbol: "timer", title: "Focus", subtitle: container.focus.running == nil ? "Timer + creature" : "Running…", color: Theme.mind) }
                NavigationLink { MusicCornerView() } label: { Tile(symbol: "guitars", title: "Music", subtitle: "Riffs, hums, lyrics", color: Theme.pink) }
                NavigationLink { GamesView() } label: { Tile(symbol: "gamecontroller", title: "Games", subtitle: "Mini-games with your creature", color: Theme.spark) }
                NavigationLink { PrankKitView() } label: { Tile(symbol: "theatermasks", title: "Prank kit", subtitle: "Harmless, local, Vexel-approved", color: Theme.purple) }
                NavigationLink { RecapsView() } label: { Tile(symbol: "sparkles.rectangle.stack", title: "Recaps", subtitle: "Month + season stories, creature card", color: Theme.sky) }
                NavigationLink { EvolveView() } label: { Tile(symbol: "wand.and.stars", title: "Rules & add-ons", subtitle: "Teach Ninth new tricks", color: Theme.grape) }
                NavigationLink { PlacesRemindersView() } label: { Tile(symbol: "location", title: "Place reminders", subtitle: "“When I get home…”", color: Theme.green) }
                NavigationLink { SettingsView() } label: { Tile(symbol: "gearshape", title: "Settings", subtitle: "Vault, calendar, AI, debug", color: Theme.stone) }
            }
            .buttonStyle(.plain)
        }
        .navigationTitle("More")
    }
}

// MARK: - Food

struct FoodView: View {
    @Environment(AppContainer.self) private var container
    @State private var filters = FoodMoneyStore.PickFilters()
    @State private var mood = ""
    @State private var pick: (Place, String)?
    @State private var picking = false
    @State private var editing: Place?
    @State private var spin = false
    @State private var ingredients = ""
    @State private var meals: String?
    @State private var cooking = false

    var body: some View {
        let life = container.life
        Dashboard {
            EatFinderSection()
            VStack(alignment: .leading, spacing: 10) {
                Text("From your places").font(.title2.bold())
                TextField("Mood (spicy, comfort, cheap, fancy…)", text: $mood)
                    .padding(10).background(RoundedRectangle(cornerRadius: 8).fill(Theme.background))
                Stepper("Budget up to \(String(repeating: "$", count: filters.maxPrice))", value: $filters.maxPrice, in: 1...4)
                Stepper("Not been in \(filters.notWithinDays) days", value: $filters.notWithinDays, in: 0...60, step: 7)
                HStack(spacing: 8) {
                    Button(picking ? "Thinking…" : "Ninth, pick!") {
                        Task { picking = true; pick = await life.pick(filters, mood: mood); picking = false }
                    }
                    .buttonStyle(PixelButtonStyle(fill: Theme.orange, foreground: Theme.black))
                    .disabled(life.places.isEmpty || picking)
                    Button("Spin") { spin = true }
                        .buttonStyle(PixelButtonStyle(fill: Theme.butter, foreground: Theme.black))
                        .disabled(life.candidates(filters).count < 2)
                }
                NavigationLink("Swipe mode (pass the phone) →") { SwipeModeView(filters: filters) }
                    .font(.subheadline.weight(.semibold))
                    .disabled(life.candidates(filters).count < 2)
                if let chosen = pick {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(chosen.0.name).font(.title3.bold())
                        Text(chosen.1).font(.subheadline).foregroundStyle(.secondary)
                        Button("We're going! (log visit)") { Task { await life.visited(chosen.0); pick = nil } }
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(.top, 4)
                }
                if life.places.isEmpty {
                    Text("Tap the bookmark on any spot above — or just visit places; Ninth saves them by itself.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .card(tint: Theme.orange)

            SectionHeader("Places", symbol: "mappin.and.ellipse") {
                Button { editing = Place(name: "") } label: { Image(systemName: "plus.circle.fill") }.accessibilityLabel("Add place")
            }
            ForEach(life.places) { p in
                Button { editing = p } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(p.name).font(.headline)
                            Text([p.cuisine, p.area, String(repeating: "$", count: p.price)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(p.lastVisited.map { "\(Int(Date().timeIntervalSince($0) / 86_400))d ago" } ?? "new").font(.caption).foregroundStyle(.secondary)
                    }
                    .card()
                }
                .buttonStyle(.plain)
            }

            SectionHeader("Fridge → meal", symbol: "refrigerator")
            VStack(alignment: .leading, spacing: 8) {
                TextField("What's in the fridge? (eggs, rice, chicken…)", text: $ingredients, axis: .vertical)
                Button(cooking ? "Thinking…" : "Give me ideas") { Task { cooking = true; meals = await life.mealIdeas(ingredients: ingredients); cooking = false } }
                    .buttonStyle(PixelButtonStyle(fill: Theme.green, foreground: Theme.black))
                    .disabled(ingredients.isEmpty || cooking)
                if let meals { Text(meals).font(.subheadline).textSelection(.enabled) }
            }
            .card()
        }
        .navigationTitle("Eat")
        .sheet(item: $editing) { p in PlaceEditor(place: p) }
        .sheet(isPresented: $spin) { SpinWheelView(places: life.candidates(filters)) }
    }
}

struct PlaceEditor: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State var place: Place

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $place.name)
                TextField("Area (e.g. Cyberjaya)", text: Binding($place.area, default: ""))
                TextField("Cuisine (e.g. Japanese, mamak)", text: Binding($place.cuisine, default: ""))
                Stepper("Price \(String(repeating: "$", count: place.price))", value: $place.price, in: 1...4)
                Picker("Who liked it", selection: Binding($place.likedBy, default: "")) {
                    Text("—").tag(""); Text("Me").tag("me"); Text("Her").tag("her"); Text("Both").tag("both")
                }
                TextField("Notes", text: Binding($place.notes, default: ""), axis: .vertical)
                if place.id != nil {
                    Button("We ate here today") { Task { await container.life.visited(place); dismiss() } }
                    Button("Delete", role: .destructive) { Task { await container.life.deletePlace(place); dismiss() } }
                }
            }
            .navigationTitle(place.id == nil ? "New place" : place.name)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await container.life.savePlace(place); dismiss() } }.disabled(place.name.isEmpty)
                }
            }
        }
    }
}

extension Binding where Value == String {
    /// Bridges an optional String to a TextField, treating "" as nil.
    init(_ source: Binding<String?>, default fallback: String) {
        self.init(get: { source.wrappedValue ?? fallback }, set: { source.wrappedValue = $0.isEmpty ? nil : $0 })
    }
}

struct SpinWheelView: View {
    @Environment(\.dismiss) private var dismiss
    var places: [Place]
    @State private var angle = 0.0
    @State private var result: Place?

    var body: some View {
        VStack(spacing: 24) {
            Text(result.map { "→ \($0.name)!" } ?? "Spin it!").font(.title.bold())
            ZStack {
                ForEach(Array(places.prefix(10).enumerated()), id: \.offset) { i, p in
                    let n = Double(min(10, places.count))
                    WheelSlice(start: .degrees(Double(i) / n * 360), end: .degrees(Double(i + 1) / n * 360))
                        .fill([Theme.orange, Theme.butter, Theme.pink, Theme.sky, Theme.mint, Theme.lavender][i % 6])
                        .overlay(WheelSlice(start: .degrees(Double(i) / n * 360), end: .degrees(Double(i + 1) / n * 360)).stroke(Theme.black, lineWidth: 2))
                    Text(p.name).font(.caption.bold()).foregroundStyle(Theme.black)
                        .offset(x: 85).rotationEffect(.degrees((Double(i) + 0.5) / n * 360))
                }
            }
            .frame(width: 280, height: 280)
            .rotationEffect(.degrees(angle))
            .overlay(alignment: .trailing) { Image(systemName: "arrowtriangle.left.fill").font(.title).offset(x: 14) }
            Button("SPIN") {
                let n = Double(min(10, places.count))
                let target = Double.random(in: 0..<n).rounded(.down)
                result = nil
                withAnimation(.timingCurve(0.1, 0.8, 0.2, 1, duration: 3)) { angle += 360 * 5 + (360 - (target + 0.5) / n * 360) - angle.truncatingRemainder(dividingBy: 360) }
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    result = places[Int(target)]
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
            .buttonStyle(PixelButtonStyle(fill: Theme.orange, foreground: Theme.black))
            .padding(.horizontal, 40)
            Button("Close") { dismiss() }
        }
        .padding()
    }
}

struct WheelSlice: Shape {
    var start: Angle
    var end: Angle
    func path(in rect: CGRect) -> Path {
        Path { p in
            let c = CGPoint(x: rect.midX, y: rect.midY)
            p.move(to: c)
            p.addArc(center: c, radius: rect.width / 2, startAngle: start, endAngle: end, clockwise: false)
            p.closeSubpath()
        }
    }
}

/// Two people, one phone: each swipes through the same list; matches are where you both said yes.
struct SwipeModeView: View {
    @Environment(AppContainer.self) private var container
    var filters: FoodMoneyStore.PickFilters
    @State private var player = 0
    @State private var index = 0
    @State private var likes: [Set<Int64>] = [[], []]
    @State private var deck: [Place] = []
    @State private var drag: CGSize = .zero

    var body: some View {
        VStack(spacing: 20) {
            if player < 2 {
                Text(player == 0 ? "Player 1 — swipe!" : "Pass the phone 📱 Player 2!").font(.title2.bold())
                if index < deck.count {
                    let p = deck[index]
                    VStack(spacing: 8) {
                        Text(p.name).font(.largeTitle.bold()).multilineTextAlignment(.center)
                        Text([p.cuisine, p.area].compactMap { $0 }.joined(separator: " · ")).foregroundStyle(.secondary)
                        Text(String(repeating: "$", count: p.price))
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                    .card(tint: drag.width > 40 ? Theme.green : (drag.width < -40 ? Theme.rose : nil))
                    .offset(drag)
                    .rotationEffect(.degrees(Double(drag.width) / 20))
                    .gesture(DragGesture().onChanged { drag = $0.translation }.onEnded { v in
                        if abs(v.translation.width) > 100 { decide(v.translation.width > 0) } else { withAnimation { drag = .zero } }
                    })
                    HStack(spacing: 30) {
                        Button { decide(false) } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 54)).foregroundStyle(Theme.rose) }
                        Button { decide(true) } label: { Image(systemName: "heart.circle.fill").font(.system(size: 54)).foregroundStyle(Theme.green) }
                    }
                }
            } else {
                let matches = deck.filter { $0.id.map { likes[0].contains($0) && likes[1].contains($0) } ?? false }
                Text(matches.isEmpty ? "No matches 😅 Spin the wheel?" : "It's a match!").font(.title.bold())
                ForEach(matches) { m in Text(m.name).font(.title2).card(tint: Theme.green) }
                Button("Again") { player = 0; index = 0; likes = [[], []]; deck.shuffle() }.buttonStyle(PixelButtonStyle())
            }
            Spacer()
        }
        .padding()
        .navigationTitle("Swipe mode")
        .onAppear { deck = container.life.candidates(filters).shuffled().prefix(12).map { $0 } }
    }

    private func decide(_ yes: Bool) {
        if yes, let id = deck[index].id { likes[player].insert(id) }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        drag = .zero
        index += 1
        if index >= deck.count { player += 1; index = 0 }
    }
}

// MARK: - Money

struct MoneyView: View {
    @Environment(AppContainer.self) private var container
    @State private var amount = ""
    @State private var label = ""
    @State private var receiptItem: PhotosPickerItem?
    @State private var receiptMessage: String?
    @State private var unlocked = false

    var body: some View {
        let life = container.life
        Dashboard {
            if container.flags.isOn(.faceIDPrivate) && !unlocked {
                Button("Unlock Money with Face ID") { Task { unlocked = await PrivacyLock.authenticate(reason: "Show your spending") } }
                    .buttonStyle(PixelButtonStyle(fill: Theme.gold, foreground: Theme.black))
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Safe to spend today").font(.caption.weight(.heavy)).foregroundStyle(.secondary)
                    Text("RM\(MoneyMath.format(life.safeToSpendToday.rounded()))").font(.system(size: 44, weight: .heavy, design: .rounded))
                    Text("RM\(MoneyMath.format(life.spentThisWeek)) of RM\(MoneyMath.format(life.weeklyBudget)) used this week")
                        .font(.subheadline).foregroundStyle(.secondary)
                    PixelProgressBar(value: min(1, life.spentThisWeek / max(1, life.weeklyBudget)), color: life.spentThisWeek > life.weeklyBudget ? Theme.rose : Theme.gold)
                }
                .card(tint: Theme.gold)

                SectionHeader("Quick log", symbol: "bolt")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    ForEach(life.quickBuys) { q in
                        Button("\(q.label)\nRM\(MoneyMath.format(q.amount))") { Task { await life.logSpend(amount: q.amount, label: q.label, category: q.category) } }
                            .buttonStyle(PixelButtonStyle(fill: Theme.butter, foreground: Theme.black))
                            .font(.caption)
                    }
                }
                HStack {
                    TextField("RM", text: $amount).keyboardType(.decimalPad).frame(width: 70)
                    TextField("What for?", text: $label)
                    Button("Log") {
                        if let a = Double(amount.replacingOccurrences(of: ",", with: ".")) {
                            Task { await life.logSpend(amount: a, label: label.isEmpty ? "Spend" : label); amount = ""; label = "" }
                        }
                    }
                    .disabled(Double(amount.replacingOccurrences(of: ",", with: ".")) == nil)
                }
                .card()
                PhotosPicker(selection: $receiptItem, matching: .images) {
                    Label("Scan a receipt", systemImage: "doc.text.viewfinder")
                }
                if let receiptMessage { Text(receiptMessage).font(.caption) }

                if !life.byCategoryThisWeek.isEmpty {
                    SectionHeader("This week", symbol: "chart.pie")
                    Chart(life.byCategoryThisWeek, id: \.0) { c in
                        SectorMark(angle: .value("RM", c.1), innerRadius: .ratio(0.55))
                            .foregroundStyle(by: .value("Category", c.0))
                    }
                    .frame(height: 180)
                    .card()
                }

                SectionHeader("Recent", symbol: "list.bullet")
                ForEach(life.spends.prefix(15)) { s in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(s.label).font(.subheadline)
                            Text("\(s.category) · \(s.date.formatted(.dateTime.weekday(.abbreviated).day().hour().minute()))").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("RM\(MoneyMath.format(s.amount))").font(.subheadline.monospacedDigit())
                    }
                    .contextMenu { Button("Delete", role: .destructive) { Task { await life.deleteSpend(s) } } }
                }
                .card()

                Stepper("Weekly budget RM\(Int(life.weeklyBudget))",
                        value: Binding(get: { life.weeklyBudget }, set: { life.weeklyBudget = $0 }), in: 20...2000, step: 10)
                    .card()
            }
        }
        .navigationTitle("Money")
        .onChange(of: receiptItem) { _, item in
            guard let item else { return }
            Task {
                defer { receiptItem = nil }
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
                   let found = await FoodMoneyStore.receiptTotal(from: img) {
                    await life.logSpend(amount: found.0, label: found.1)
                    receiptMessage = "Logged RM\(MoneyMath.format(found.0)) at \(found.1)."
                } else {
                    receiptMessage = "Couldn't find a total on that receipt."
                }
            }
        }
    }
}
