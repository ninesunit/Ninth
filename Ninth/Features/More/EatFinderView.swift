import SwiftUI
import MapKit

/// "Find food near me": searches automatically when Eat opens — no typing places in.
struct EatFinderSection: View {
    @Environment(AppContainer.self) private var container
    @State private var filters: EatMath.Filters = {
        var f = EatMath.Filters()
        f.maxPrice = UserDefaults.standard.object(forKey: "eat.maxPrice") as? Int ?? 2
        f.radiusKm = UserDefaults.standard.object(forKey: "eat.radius") as? Double ?? 3
        return f
    }()
    @State private var pick: FoundPlace?
    @State private var showSetup = false
    @State private var savedIDs: Set<String> = []
    @State private var selected: FoundPlace?
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)

    var body: some View {
        let eat = container.eat
        let shown = EatMath.apply(filters, to: eat.results)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Food near you").font(.title2.bold())
                Spacer()
                Button { showSetup = true } label: { Image(systemName: "slider.horizontal.3") }
                    .accessibilityLabel("Food finder settings")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    chip("Any", selected: filters.cuisine == nil) { filters.cuisine = nil }
                    ForEach(EatMath.cuisines, id: \.self) { c in
                        chip(c, selected: filters.cuisine == c) { filters.cuisine = c }
                    }
                }
            }
            Picker("Budget", selection: $filters.maxPrice) {
                Text("$").tag(1); Text("$$").tag(2); Text("$$$").tag(3); Text("Any").tag(4)
            }
            .pickerStyle(.segmented)
            HStack {
                Menu {
                    ForEach([1.0, 2, 3, 5, 10], id: \.self) { km in Button("\(Int(km)) km") { filters.radiusKm = km } }
                } label: {
                    Label("\(Int(filters.radiusKm)) km", systemImage: "location.circle").font(.subheadline.weight(.semibold))
                }
                Spacer()
                Toggle("Hidden gems", isOn: $filters.hiddenGems).toggleStyle(.button).font(.caption.weight(.bold))
                if eat.hasGoogleKey {
                    Toggle("Open", isOn: $filters.openNowOnly).toggleStyle(.button).font(.caption.weight(.bold))
                }
            }
            HStack(spacing: 8) {
                Button(eat.searching ? "Looking…" : (eat.results.isEmpty ? "Find spots" : "Refresh")) {
                    Task { await eat.search(filters); SoundFX.shared.play(.whoosh) }
                }
                .buttonStyle(PixelButtonStyle(fill: Theme.orange, foreground: Theme.black))
                .disabled(eat.searching)
                Button("Pick one for us") {
                    pick = weightedPick(shown)
                    if let p = pick {
                        selected = p
                        withAnimation(.snappy) {
                            camera = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude),
                                                                latitudinalMeters: 900, longitudinalMeters: 900))
                        }
                    }
                    SoundFX.shared.play(.coin)
                }
                .buttonStyle(PixelButtonStyle(fill: Theme.butter, foreground: Theme.black))
                .disabled(shown.isEmpty)
            }
            if let status = eat.status { Text(status).font(.caption).foregroundStyle(.secondary) }
            if !shown.isEmpty {
                FoodMap(places: Array(shown.prefix(40)), selected: $selected, camera: $camera)
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
                if let p = selected {
                    selectedCard(p)
                }
            }
            if let p = pick {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ninth says: \(p.name)").font(.headline)
                    Text(pickReason(p)).font(.subheadline).foregroundStyle(.secondary)
                    HStack {
                        Button("Directions") { openMaps(p) }
                        Button("Save") { Task { _ = await eat.save(p); savedIDs.insert(p.id) } }
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.orange.opacity(0.15)))
            }
            ForEach(shown.prefix(25)) { p in row(p) }
            if !eat.results.isEmpty && shown.isEmpty {
                Text("Nothing matches — loosen the budget or distance.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .card(tint: Theme.orange)
        .task {
            if eat.results.isEmpty || (eat.lastSearch.map { Date().timeIntervalSince($0) > 1800 } ?? true) {
                await eat.search(filters)
            }
        }
        .onChange(of: filters.maxPrice) { _, v in UserDefaults.standard.set(v, forKey: "eat.maxPrice") }
        .onChange(of: filters.radiusKm) { _, v in
            UserDefaults.standard.set(v, forKey: "eat.radius")
            Task { await eat.search(filters) }
        }
        .onChange(of: filters.cuisine) { _, _ in Task { await eat.search(filters) } }
        .sheet(isPresented: $showSetup) { NavigationStack { EatSetupView() } }
    }

    private func selectedCard(_ p: FoundPlace) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(p.name).font(.headline)
                Text([p.cuisine, EatMath.priceLabel(p.price), distanceText(p.distance)].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
                if let a = p.address { Text(a).font(.caption2).foregroundStyle(.tertiary).lineLimit(2) }
            }
            Spacer()
            Button { openMaps(p) } label: { Label("Go", systemImage: "figure.walk") }
                .buttonStyle(PixelButtonStyle(fill: Theme.orange, foreground: Theme.black))
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.orange.opacity(0.15)))
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { action(); SoundFX.shared.play(.select) }) {
            Text(title).font(.caption.weight(.bold))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(selected ? Theme.orange : Theme.orange.opacity(0.12)))
                .foregroundStyle(selected ? Theme.black : .primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row(_ p: FoundPlace) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(p.name).font(.headline).lineLimit(2)
                    if p.gemScore > 1.5 {
                        Text("GEM").font(.system(size: 9, weight: .heavy)).padding(.horizontal, 4).padding(.vertical, 1)
                            .background(Capsule().fill(Theme.purple.opacity(0.3)))
                    }
                }
                Text([p.cuisine, p.price.map { String(repeating: "$", count: $0) }, distanceText(p.distance),
                      p.rating.map { String(format: "%.1f★", $0) + (p.ratingCount.map { " (\($0))" } ?? "") },
                      p.openNow.map { $0 ? "open" : "closed" }].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
                Text(p.sources.sorted().joined(separator: " + ")).font(.system(size: 10)).foregroundStyle(.tertiary)
            }
            Spacer()
            VStack(spacing: 8) {
                Button { openMaps(p) } label: { Image(systemName: "arrow.triangle.turn.up.right.circle.fill").font(.title2) }
                    .accessibilityLabel("Directions to \(p.name)")
                Button {
                    Task { _ = await container.eat.save(p); savedIDs.insert(p.id); SoundFX.shared.play(.success) }
                } label: {
                    Image(systemName: savedIDs.contains(p.id) || isSaved(p) ? "bookmark.fill" : "bookmark").font(.title3)
                }
                .accessibilityLabel("Save \(p.name) to my places")
            }
            .foregroundStyle(Theme.orange)
        }
        .padding(.vertical, 4)
    }

    private func isSaved(_ p: FoundPlace) -> Bool {
        container.life.places.contains { EatMath.normalise($0.name) == EatMath.normalise(p.name) }
    }

    private func distanceText(_ m: Double) -> String {
        m < 1000 ? "\(Int(m / 10) * 10) m" : String(format: "%.1f km", m / 1000)
    }

    private func weightedPick(_ list: [FoundPlace]) -> FoundPlace? {
        let top = Array(list.prefix(12))
        guard !top.isEmpty else { return nil }
        let weights = top.enumerated().map { 1.0 / Double($0.offset + 2) }
        var r = Double.random(in: 0..<weights.reduce(0, +))
        for (i, w) in weights.enumerated() { r -= w; if r < 0 { return top[i] } }
        return top.first
    }

    private func pickReason(_ p: FoundPlace) -> String {
        var bits: [String] = []
        if p.gemScore > 1.5 { bits.append("a proper hidden gem") }
        if let r = p.rating, r >= 4.4 { bits.append(String(format: "%.1f stars", r)) }
        if p.distance < 800 { bits.append("walkable") }
        if let c = p.cuisine { bits.append(c.lowercased()) }
        if isSaved(p) { bits.append("you've saved it before") }
        return bits.isEmpty ? "Feels like a vibe. Trust me." : "It's " + bits.joined(separator: ", ") + "."
    }

    private func openMaps(_ p: FoundPlace) {
        if let s = p.mapsURL, let url = URL(string: s) {
            UIApplication.shared.open(url)
            return
        }
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude)))
        item.name = p.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }
}

/// Optional Google key + automatic visit logging.
struct EatSetupView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""

    var body: some View {
        let eat = container.eat
        Form {
            Section {
                Toggle("Log food visits automatically", isOn: Binding(get: { eat.autoVisits }, set: { eat.autoVisits = $0 }))
                Text(eat.visitStatus).font(.caption).foregroundStyle(.secondary)
                Button("Allow “Always” location") { eat.enableAutoVisits() }
            } header: {
                Text("Automatic")
            } footer: {
                Text("When you stay 15+ minutes at a restaurant or cafe, Ninth logs the visit (and saves the spot) by itself. Uses iOS visit detection — light on battery. Nothing leaves your phone.")
            }
            Section {
                SecureField(eat.hasGoogleKey ? "Key saved — paste to replace" : "Paste Google Places API key", text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                HStack {
                    Button("Save key") { eat.setGoogleKey(key); key = "" }.disabled(key.isEmpty)
                    Spacer()
                    if eat.hasGoogleKey { Button("Remove", role: .destructive) { eat.setGoogleKey(nil) } }
                }
            } header: {
                Text("Google (optional — most reviews + prices)")
            } footer: {
                Text("Without a key Ninth uses Apple Maps + OpenStreetMap (free, good for niche spots). With a key it also asks Google Places for ratings, price levels and opening hours. The key is stored only in your iPhone's Keychain — never in the vault or the app's code. Google's free monthly credit easily covers personal use; set a budget cap in Google Cloud to be safe.")
            }
            Section {
                Text("Searching sends your approximate location (to about 100 m) to Apple Maps, OpenStreetMap's Overpass server and, if you added a key, Google. Nothing else about you is sent.")
                    .font(.caption)
            } header: { Text("Privacy") }
        }
        .navigationTitle("Food finder")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}


/// The food map: your spot, pixel-style pins coloured by kind (gem = purple, saved = gold), tap a pin
/// to see the place. Muted map style so the pins pop.
struct FoodMap: View {
    var places: [FoundPlace]
    @Binding var selected: FoundPlace?
    @Binding var camera: MapCameraPosition
    @Environment(AppContainer.self) private var container

    var body: some View {
        Map(position: $camera, selection: Binding(get: { selected?.id }, set: { id in
            selected = places.first { $0.id == id }
            if id != nil { SoundFX.shared.play(.pop) }
        })) {
            UserAnnotation()
            ForEach(places) { p in
                Annotation(p.name, coordinate: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude), anchor: .bottom) {
                    PixelPin(color: color(p), symbol: symbol(p), big: selected?.id == p.id)
                }
                .tag(p.id)
                .annotationTitles(selected?.id == p.id ? .visible : .hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
            MapScaleView()
        }
    }

    private func color(_ p: FoundPlace) -> Color {
        if container.life.places.contains(where: { EatMath.normalise($0.name) == EatMath.normalise(p.name) }) { return Theme.gold }
        if p.gemScore > 1.5 { return Theme.purple }
        return Theme.orange
    }

    private func symbol(_ p: FoundPlace) -> String {
        switch p.cuisine {
        case "Cafe": "cup.and.saucer.fill"
        case "Dessert": "birthday.cake.fill"
        case "Fast food": "takeoutbag.and.cup.and.straw.fill"
        case "Japanese", "Korean", "Chinese": "fork.knife"
        default: "fork.knife"
        }
    }
}

/// Chunky pixel map pin (square head + stem), in Nyx's palette.
struct PixelPin: View {
    var color: Color
    var symbol: String
    var big = false

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: symbol)
                .font(.system(size: big ? 15 : 11, weight: .bold))
                .foregroundStyle(Theme.black)
                .frame(width: big ? 34 : 24, height: big ? 34 : 24)
                .background(Rectangle().fill(color))
                .overlay(Rectangle().strokeBorder(Theme.black, lineWidth: 2))
            Rectangle().fill(Theme.black).frame(width: 4, height: big ? 10 : 7)
        }
        .animation(.spring(duration: 0.25), value: big)
        .shadow(color: .black.opacity(0.35), radius: 1, x: 1, y: 1)
    }
}
