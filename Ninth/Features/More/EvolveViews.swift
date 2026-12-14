import SwiftUI
import GRDB

/// Rules + add-ons (CLAUDE.md §9).
struct EvolveView: View {
    @Environment(AppContainer.self) private var container
    @State private var sentence = ""
    @State private var learning = false
    @State private var learned: String?

    var body: some View {
        Dashboard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Teach Ninth a rule").font(.title3.bold())
                TextField("e.g. remind me to stretch after every jog", text: $sentence, axis: .vertical)
                    .padding(10).background(RoundedRectangle(cornerRadius: 8).fill(Theme.background))
                Button(learning ? "Learning…" : "Teach") {
                    Task {
                        learning = true
                        if let rule = await container.rules.learn(sentence) {
                            learned = "Got it: \(rule.summary)"
                            sentence = ""
                        } else {
                            learned = "Couldn't turn that into a rule. Try: “every day at 9pm remind me to pack my bag” or “remind me to stretch after every workout”."
                        }
                        learning = false
                    }
                }
                .buttonStyle(PixelButtonStyle(fill: Theme.grape))
                .disabled(sentence.isEmpty || learning)
                if let learned { Text(learned).font(.caption) }
                Text("Rules live in Ninth/Brain/Rules.md — edit them in Obsidian too.").font(.caption2).foregroundStyle(.secondary)
            }
            .card(tint: Theme.grape)

            SectionHeader("Rules", symbol: "list.bullet.rectangle")
            if container.rules.rules.isEmpty { Text("No rules yet.").foregroundStyle(.secondary).card() }
            ForEach(container.rules.rules) { r in
                Text(r.summary).font(.subheadline).card()
            }
            ForEach(container.rules.errors, id: \.self) { e in
                Text(e).font(.caption).foregroundStyle(Theme.rose)
            }

            SectionHeader("Add-ons", symbol: "puzzlepiece.extension")
            AddonStoreSection()
            if container.addons.addons.isEmpty {
                Text("Nothing installed yet — grab one from the store above. Add-ons live in your vault's Ninth/Addons/.")
                    .font(.subheadline).foregroundStyle(.secondary).card()
            }
            ForEach(container.addons.addons) { addon in
                AddonRow(addon: addon)
            }
        }
        .navigationTitle("Rules & add-ons")
        .refreshable { await container.rules.reload(); await container.addons.reload() }
    }
}

struct AddonRow: View {
    @Environment(AppContainer.self) private var container
    var addon: Addon

    var body: some View {
        let store = container.addons
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(addon.manifest.name).font(.headline)
                Text(addon.manifest.version).font(.caption).foregroundStyle(.secondary)
                Spacer()
                if store.isApproved(addon) {
                    Menu { Button("Revoke", role: .destructive) { store.revoke(addon) } } label: { Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.green) }
                }
            }
            if let d = addon.manifest.description { Text(d).font(.caption).foregroundStyle(.secondary) }
            if store.isApproved(addon) {
                if let card = store.cards[addon.id] {
                    AddonCardView(card: card) { id in Task { await store.action(addon, id) } }
                } else {
                    ProgressView().task { await store.render(addon) }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("This add-on wants to:").font(.caption.weight(.semibold))
                    ForEach(addon.manifest.permissions, id: \.self) { p in
                        Label(AddonManifest.knownPermissions[p] ?? "Unknown permission “\(p)” (ignored)", systemImage: "checkmark.shield")
                            .font(.caption)
                    }
                    Button("Allow and run") { store.approve(addon); Task { await store.render(addon) } }
                        .buttonStyle(PixelButtonStyle(fill: Theme.grape))
                }
            }
            if let p = store.problems[addon.id] { Text(p).font(.caption2).foregroundStyle(Theme.rose) }
        }
        .card()
    }
}

struct AddonCardView: View {
    var card: AddonCard
    var action: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(card.title).font(.title3.bold())
            if let s = card.subtitle { Text(s).font(.subheadline).foregroundStyle(.secondary) }
            if let p = card.progress { PixelProgressBar(value: p, color: Theme.sky) }
            if let t = card.text { Text(t).font(.subheadline) }
            ForEach(card.items, id: \.self) { Text("• \($0)").font(.subheadline) }
            if !card.buttons.isEmpty {
                HStack {
                    ForEach(card.buttons) { b in
                        Button(b.label) { action(b.id) }.buttonStyle(PixelButtonStyle(fill: Theme.sky, foreground: Theme.black))
                    }
                }
            }
        }
    }
}

struct MusicCornerView: View {
    @Environment(AppContainer.self) private var container
    @State private var title = ""
    @State private var tags = ""
    @State private var ideas: [NoteRecord] = []

    var body: some View {
        let rec = container.riffs
        Dashboard {
            VStack(spacing: 14) {
                Button {
                    Task { if rec.isRecording { await rec.stop(title: title, tags: tags); title = ""; await load() } else { await rec.start() } }
                } label: {
                    ZStack {
                        Circle().fill(rec.isRecording ? Theme.rose : Theme.pink).frame(width: 120, height: 120)
                            .scaleEffect(1 + CGFloat(rec.level) * 0.25)
                            .animation(.easeOut(duration: 0.08), value: rec.level)
                        Image(systemName: rec.isRecording ? "stop.fill" : "mic.fill").font(.system(size: 40)).foregroundStyle(.white)
                    }
                    .overlay(Circle().strokeBorder(Theme.black, lineWidth: 3))
                }
                .accessibilityLabel(rec.isRecording ? "Stop recording" : "Record a riff")
                Text(rec.isRecording ? "Recording… hum it, play it, say it." : "Tap to record a riff or hum").font(.subheadline)
                TextField("Title (optional)", text: $title)
                TextField("Tags: shoegaze, drop D, chorus…", text: $tags)
                if let saved = rec.lastSaved { Text("Saved to \(saved)").font(.caption).foregroundStyle(.secondary) }
            }
            .card(tint: Theme.pink)

            SectionHeader("Song ideas", symbol: "music.note.list")
            if ideas.isEmpty { Text("Riffs and song-idea captures show up here.").foregroundStyle(.secondary).card() }
            ForEach(ideas) { n in
                NavigationLink { NoteView(path: n.path) } label: {
                    VStack(alignment: .leading) {
                        Text(n.title).font(.headline)
                        Text(n.body.prefix(80)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .card()
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Music corner")
        .task { await load() }
    }

    private func load() async {
        _ = await container.indexer.sync(io: container.vault.io)
        ideas = (try? await container.db.reader.read { db in
            try NoteRecord.filter(Column("type") == "song_idea").order(Column("created").desc).limit(30).fetchAll(db)
        }) ?? []
    }
}

struct PlacesRemindersView: View {
    @Environment(AppContainer.self) private var container
    @State private var name = "home"
    @State private var status: String?

    var body: some View {
        let places = container.places
        Dashboard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Save where you are").font(.title3.bold())
                Picker("Place", selection: $name) {
                    Text("Home").tag("home"); Text("Campus").tag("campus"); Text("Gym").tag("gym"); Text("Work").tag("work")
                }
                .pickerStyle(.segmented)
                Button("I'm at \(name) now — save it") {
                    Task { status = await places.saveCurrent(as: name) ? "Saved \(name)." : "Couldn't get your location (check Settings › Ninth › Location)." }
                }
                .buttonStyle(PixelButtonStyle(fill: Theme.green, foreground: Theme.black))
                if let status { Text(status).font(.caption) }
            }
            .card(tint: Theme.green)

            SectionHeader("Saved places", symbol: "mappin")
            ForEach(places.savedPlaces, id: \.name) { p in
                Label(p.name.capitalized, systemImage: "mappin.circle.fill").card()
            }
            Text("Then just capture: “when I get home remind me to charge my laptop”. Ninth reminds you when you arrive.")
                .font(.subheadline).foregroundStyle(.secondary).card()
        }
        .navigationTitle("Place reminders")
    }
}
