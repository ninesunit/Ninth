import SwiftUI
import MapKit
import Charts

/// One run in the feed — tracked in Nyx, or imported from Strava / Apple Workout via Health.
struct RunActivity: Identifiable, Hashable {
    var id: String
    var start: Date
    var meters: Double
    var seconds: Double
    var elevation: Double
    var source: String          // "Nyx", "Strava", "Health"…
    var record: RunRecord?
    var healthUUID: String?

    var km: Double { meters / 1000 }
    var pace: Double { meters > 0 ? seconds / km : 0 }

    var title: String {
        let h = HeroMath.calendar.component(.hour, from: start)
        let part = switch h { case 4..<11: "Morning"; case 11..<14: "Lunch"; case 14..<18: "Afternoon"; case 18..<22: "Evening"; default: "Night" }
        return "\(part) Run"
    }
}

@MainActor
func allRuns(_ c: AppContainer) -> [RunActivity] {
    var out = c.runs.runs.map {
        RunActivity(id: "n\($0.id ?? 0)", start: $0.start, meters: $0.meters, seconds: $0.seconds, elevation: $0.elevationGain,
                    source: "Nyx", record: $0)
    }
    let mine = out.map(\.start)
    for w in c.body.workouts where w.kind == "Run" && w.source?.contains("Ninth") != true && w.source?.contains("Nyx") != true {
        if mine.contains(where: { abs($0.timeIntervalSince(w.start)) < 300 }) { continue }   // our own run, saved to Health
        out.append(RunActivity(id: "h\(w.uuid)", start: w.start, meters: (w.distanceKm ?? 0) * 1000, seconds: w.minutes * 60, elevation: 0,
                               source: w.source ?? "Health", healthUUID: w.uuid))
    }
    return out.sorted { $0.start > $1.start }
}

/// Loads a run's GPS points (own runs instantly; Health runs from the route cache / HealthKit).
struct RoutePoints {
    static func load(_ r: RunActivity) async -> [TrainMath.RunPoint] {
        if let rec = r.record { return rec.points }
        if let u = r.healthUUID { return await HealthRoutes.route(for: u) }
        return []
    }
}

struct RunHomeView: View {
    @Environment(AppContainer.self) private var container
    @State private var mode = 0   // 0 run, 1 run-walk 1:1, 2 run-walk 3:1
    @State private var heat: [[TrainMath.RunPoint]] = []

    var body: some View {
        let runs = container.runs
        let feed = allRuns(container)
        Dashboard {
            VStack(spacing: 12) {
                Picker("Mode", selection: $mode) {
                    Text("Run").tag(0); Text("Run-walk 1:1").tag(1); Text("Run-walk 3:1").tag(2)
                }
                .pickerStyle(.segmented)
                Button {
                    runs.intervals = mode == 1 ? (run: 60, walk: 60) : (mode == 2 ? (run: 180, walk: 60) : nil)
                    runs.start()
                    SoundFX.shared.play(.whoosh)
                } label: {
                    Label("Start run", systemImage: "figure.run").font(.title2.bold()).padding(.vertical, 8)
                }
                .buttonStyle(PixelButtonStyle(fill: Theme.orange, foreground: Theme.black))
                Toggle("Voice cues every km", isOn: Binding(get: { runs.voiceCues }, set: { runs.voiceCues = $0 }))
                if let jog = container.body.jogWindow {
                    Label("Good window today: \(jog.start.formatted(date: .omitted, time: .shortened)) (\(jog.reason))", systemImage: "sun.max").font(.caption)
                }
                if let s = runs.lastSummary { Text(s).font(.subheadline.bold()) }
            }
            .card(tint: Theme.orange)

            weekCard(feed)

            if !heat.isEmpty {
                SectionHeader("Your map", symbol: "map")
                HeatMap(routes: heat)
                    .frame(height: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.outline, lineWidth: Theme.outlineWidth))
                Text("Every route you've run, stacked. Brighter = more often.").font(.caption).foregroundStyle(.secondary)
            }

            let pbs = runs.personalBests()
            if !pbs.isEmpty {
                SectionHeader("Personal bests", symbol: "trophy")
                HStack(spacing: 8) {
                    ForEach(pbs) { pb in
                        VStack {
                            Text(TrainMath.duration(pb.seconds)).font(.headline.monospacedDigit())
                            Text(pb.label).font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .card()
                    }
                }
            }

            SectionHeader("Activities", symbol: "figure.run")
            if feed.isEmpty {
                Text("Your runs show up here with their maps — tracked in Nyx, or from Strava via Apple Health (connect it in the Health tab).")
                    .font(.subheadline).foregroundStyle(.secondary).card()
            }
            ForEach(feed.prefix(25)) { r in
                NavigationLink { RunDetailView(run: r) } label: { RunFeedCard(run: r) }.buttonStyle(.plain)
            }
        }
        .task {
            await runs.reload()
            var all: [[TrainMath.RunPoint]] = []
            for r in allRuns(container).prefix(40) {
                let p = await RoutePoints.load(r)
                if p.count > 1 { all.append(TrainMath.thin(p, maxPoints: 300)) }
            }
            heat = all
        }
    }

    private func weekCard(_ feed: [RunActivity]) -> some View {
        let cal = HeroMath.calendar
        let weekStart = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let week = feed.filter { $0.start >= weekStart }
        let km = week.reduce(0) { $0 + $1.km }
        let secs = week.reduce(0) { $0 + $1.seconds }
        let weeks: [(label: String, km: Double)] = (0..<8).reversed().map { back in
            let s = cal.date(byAdding: .weekOfYear, value: -back, to: weekStart) ?? weekStart
            let e = cal.date(byAdding: .weekOfYear, value: 1, to: s) ?? s
            return (s.formatted(.dateTime.day().month(.abbreviated)), feed.filter { $0.start >= s && $0.start < e }.reduce(0) { $0 + $1.km })
        }
        return VStack(alignment: .leading, spacing: 10) {
            Text("This week").font(.headline)
            HStack {
                stat(String(format: "%.1f km", km), "Distance")
                stat(TrainMath.duration(secs), "Time")
                stat("\(week.count)", "Runs")
            }
            Chart(weeks, id: \.label) { w in
                BarMark(x: .value("Week", w.label), y: .value("km", w.km))
                    .foregroundStyle(w.label == weeks.last?.label ? Theme.orange : Theme.orange.opacity(0.45))
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 110)
        }
        .card()
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(.title3.bold().monospacedDigit())
            Text(l).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Strava-style feed card: title, date + source, stats row, then a big route map.
struct RunFeedCard: View {
    var run: RunActivity
    @State private var points: [TrainMath.RunPoint] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "figure.run").font(.title3).foregroundStyle(Theme.orange)
                    .frame(width: 36, height: 36).background(Circle().fill(Theme.orange.opacity(0.18)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(run.title).font(.headline)
                    Text("\(run.start.formatted(.dateTime.weekday(.wide).day().month().hour().minute())) · \(run.source)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                metric(String(format: "%.2f km", run.km), "Distance")
                metric("\(TrainMath.pace(secondsPerKm: run.pace)) /km", "Pace")
                metric(TrainMath.duration(run.seconds), "Time")
            }
            if points.count > 1 {
                RouteMap(points: points, interactive: false)
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .allowsHitTesting(false)
            }
        }
        .card()
        .task(id: run.id) { points = await RoutePoints.load(run) }
    }

    private func metric(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(l).font(.caption2).foregroundStyle(.secondary)
            Text(v).font(.subheadline.bold().monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Route drawn Strava-style: coloured by pace (slow → fast), with start and finish markers.
struct RouteMap: View {
    var points: [TrainMath.RunPoint]
    var interactive = true
    var showKmMarkers = false

    var body: some View {
        let segs = TrainMath.paceSegments(points)
        let start = points.first.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
        let end = points.last.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
        Map(initialPosition: .automatic, interactionModes: interactive ? .all : []) {
            ForEach(Array(segs.enumerated()), id: \.offset) { _, s in
                MapPolyline(coordinates: s.coords.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) })
                    .stroke(Self.bandColor(s.band), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let start {
                Annotation("Start", coordinate: start) {
                    Circle().fill(Theme.green).frame(width: 14, height: 14).overlay(Circle().stroke(.white, lineWidth: 2))
                }
                .annotationTitles(.hidden)
            }
            if let end, points.count > 2 {
                Annotation("Finish", coordinate: end) {
                    Image(systemName: "flag.checkered").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 20, height: 20).background(Circle().fill(Theme.black)).overlay(Circle().stroke(.white, lineWidth: 2))
                }
                .annotationTitles(.hidden)
            }
            if showKmMarkers {
                ForEach(Array(Self.kmMarkers(points).enumerated()), id: \.offset) { i, c in
                    Annotation("\(i + 1) km", coordinate: c) {
                        Text("\(i + 1)").font(.system(size: 10, weight: .heavy)).foregroundStyle(Theme.black)
                            .frame(width: 18, height: 18).background(Rectangle().fill(.white)).overlay(Rectangle().stroke(Theme.black, lineWidth: 1.5))
                    }
                    .annotationTitles(.hidden)
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
    }

    static func bandColor(_ b: Int) -> Color {
        switch b { case 0: Theme.sky; case 2: Theme.rose; default: Theme.orange }
    }

    static func kmMarkers(_ pts: [TrainMath.RunPoint]) -> [CLLocationCoordinate2D] {
        var out: [CLLocationCoordinate2D] = []
        var acc = 0.0, next = 1000.0
        for (a, b) in zip(pts, pts.dropFirst()) {
            acc += TrainMath.distance(a, b)
            if acc >= next { out.append(CLLocationCoordinate2D(latitude: b.lat, longitude: b.lon)); next += 1000 }
        }
        return out
    }
}

/// All routes stacked with low opacity — places you run often glow brighter.
struct HeatMap: View {
    var routes: [[TrainMath.RunPoint]]
    var body: some View {
        Map(initialPosition: .automatic) {
            ForEach(Array(routes.enumerated()), id: \.offset) { _, r in
                MapPolyline(coordinates: r.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) })
                    .stroke(Theme.orange.opacity(0.45), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
        }
        .mapStyle(.imagery(elevation: .flat))
        .overlay(Color.black.opacity(0.25).allowsHitTesting(false))
    }
}

/// Run detail: big pace-coloured map with km markers, stats grid, splits bars, pace + elevation charts.
struct RunDetailView: View {
    var run: RunActivity
    @State private var points: [TrainMath.RunPoint] = []

    var body: some View {
        let splits = run.record?.splitTimes.isEmpty == false ? run.record!.splitTimes : TrainMath.splits(points)
        let elevation = run.elevation > 0 ? run.elevation : TrainMath.elevationGain(points)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if points.count > 1 {
                    RouteMap(points: points, showKmMarkers: true)
                        .frame(height: 340)
                    HStack(spacing: 12) {
                        legend(Theme.sky, "Slower"); legend(Theme.orange, "Steady"); legend(Theme.rose, "Faster")
                    }
                    .font(.caption2).padding(.horizontal)
                } else {
                    Text(run.healthUUID == nil ? "No GPS for this run." : "No route in Health for this run (Strava shares routes only if “Workout routes” is allowed in Health → Sources → Strava).")
                        .font(.caption).foregroundStyle(.secondary).padding()
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(run.title).font(.title.bold())
                    Text("\(run.start.formatted(date: .complete, time: .shortened)) · \(run.source)").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 14) {
                    big(String(format: "%.2f", run.km), "km")
                    big(TrainMath.pace(secondsPerKm: run.pace), "Avg pace /km")
                    big(TrainMath.duration(run.seconds), "Moving time")
                    big("\(Int(elevation)) m", "Elevation gain")
                    big(String(format: "%.1f", run.seconds > 0 ? run.km / (run.seconds / 3600) : 0), "km/h")
                    big("\(splits.count)", "Splits")
                }
                .padding(.horizontal)
                if !splits.isEmpty {
                    SectionHeader("Splits", symbol: "list.number").padding(.horizontal)
                    let fastest = splits.min() ?? 1, slowest = splits.max() ?? 1
                    VStack(spacing: 6) {
                        ForEach(Array(splits.enumerated()), id: \.offset) { i, s in
                            HStack(spacing: 10) {
                                Text("\(i + 1)").font(.caption.monospacedDigit()).frame(width: 22, alignment: .leading)
                                Text(TrainMath.pace(secondsPerKm: s)).font(.caption.monospacedDigit()).frame(width: 48, alignment: .leading)
                                GeometryReader { g in
                                    let f = slowest > fastest ? 1 - (s - fastest) / (slowest - fastest) * 0.6 : 1
                                    Rectangle().fill(s == fastest ? Theme.rose : Theme.orange).frame(width: g.size.width * f)
                                }
                                .frame(height: 12)
                            }
                        }
                    }
                    .padding(.horizontal)
                }
                if points.count > 10 {
                    SectionHeader("Pace", symbol: "speedometer").padding(.horizontal)
                    Chart(paceSeries(points), id: \.km) { p in
                        LineMark(x: .value("km", p.km), y: .value("min/km", p.pace)).foregroundStyle(Theme.orange)
                        AreaMark(x: .value("km", p.km), y: .value("min/km", p.pace)).foregroundStyle(Theme.orange.opacity(0.15))
                    }
                    .chartYScale(domain: .automatic(includesZero: false, reversed: true))
                    .frame(height: 140).padding(.horizontal)
                    SectionHeader("Elevation", symbol: "mountain.2").padding(.horizontal)
                    Chart(elevationSeries(points), id: \.km) { p in
                        AreaMark(x: .value("km", p.km), y: .value("m", p.alt)).foregroundStyle(Theme.green.opacity(0.35))
                        LineMark(x: .value("km", p.km), y: .value("m", p.alt)).foregroundStyle(Theme.green)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 110).padding(.horizontal)
                }
                if run.record?.healthSaved == true {
                    Label("Saved to Apple Health", systemImage: "heart.fill").foregroundStyle(Theme.rose).padding(.horizontal)
                }
            }
            .padding(.bottom, 30)
        }
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .task { points = await RoutePoints.load(run) }
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Rectangle().fill(c).frame(width: 14, height: 4); Text(t).foregroundStyle(.secondary) }
    }

    private func big(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(v).font(.title3.bold().monospacedDigit())
            Text(l).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func paceSeries(_ pts: [TrainMath.RunPoint]) -> [(km: Double, pace: Double)] {
        var out: [(km: Double, pace: Double)] = []
        let cum = TrainMath.cumulative(pts)
        let step = max(1, pts.count / 60)
        var i = step
        while i < pts.count {
            let d = cum[i] - cum[i - step], dt = pts[i].t - pts[i - step].t
            if d > 5, dt > 0 {
                let pace = dt / d * 1000 / 60
                if pace < 20 { out.append((cum[i] / 1000, pace)) }
            }
            i += step
        }
        return out
    }

    private func elevationSeries(_ pts: [TrainMath.RunPoint]) -> [(km: Double, alt: Double)] {
        let cum = TrainMath.cumulative(pts)
        let step = max(1, pts.count / 80)
        return stride(from: 0, to: pts.count, by: step).map { (cum[$0] / 1000, pts[$0].alt) }
    }
}

struct LiveRunView: View {
    @Environment(AppContainer.self) private var container
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var confirmEnd = false

    var body: some View {
        let runs = container.runs
        VStack(spacing: 0) {
            Map(position: $position) {
                UserAnnotation()
                if runs.points.count > 1 {
                    MapPolyline(coordinates: runs.points.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }).stroke(Theme.rose, lineWidth: 5)
                }
            }
            .frame(maxHeight: .infinity)
            VStack(spacing: 14) {
                if let start = runs.startDate {
                    Text(TrainMath.duration(runs.movingSeconds)).font(.system(size: 56, weight: .heavy, design: .rounded).monospacedDigit())
                        .id(start)
                }
                HStack {
                    metric(String(format: "%.2f", runs.meters / 1000), "km")
                    metric(TrainMath.pace(secondsPerKm: runs.currentPace), "pace /km")
                    metric("\(runs.splits.count)", "splits")
                }
                if runs.autoPaused { Text("Auto-paused — start moving to resume").font(.caption).foregroundStyle(Theme.orange) }
                HStack(spacing: 12) {
                    if runs.state == .running {
                        Button("Pause") { runs.pause() }.buttonStyle(PixelButtonStyle(fill: Theme.butter, foreground: Theme.black))
                    } else {
                        Button("Resume") { runs.resume() }.buttonStyle(PixelButtonStyle(fill: Theme.body, foreground: Theme.black))
                    }
                    Button("Finish") { confirmEnd = true }.buttonStyle(PixelButtonStyle(fill: Theme.rose))
                }
            }
            .padding()
            .background(Theme.background)
        }
        .ignoresSafeArea(edges: .top)
        .confirmationDialog("Finish this run?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("Save run") { Task { await runs.finish() } }
            Button("Discard", role: .destructive) { runs.discard() }
        }
    }

    private func metric(_ value: String, _ label: String) -> some View {
        VStack {
            Text(value).font(.title.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
