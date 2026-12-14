import SwiftUI
import MapKit
import Charts

struct RunHomeView: View {
    @Environment(AppContainer.self) private var container
    @State private var mode = 0   // 0 run, 1 run-walk 1:1, 2 run-walk 3:1

    var body: some View {
        let runs = container.runs
        Dashboard {
            VStack(spacing: 12) {
                Picker("Mode", selection: $mode) {
                    Text("Run").tag(0); Text("Run-walk 1:1").tag(1); Text("Run-walk 3:1").tag(2)
                }
                .pickerStyle(.segmented)
                Button {
                    runs.intervals = mode == 1 ? (run: 60, walk: 60) : (mode == 2 ? (run: 180, walk: 60) : nil)
                    runs.start()
                } label: {
                    Label("Start run", systemImage: "figure.run").font(.title2.bold()).padding(.vertical, 8)
                }
                .buttonStyle(PixelButtonStyle(fill: Theme.body, foreground: Theme.black))
                Toggle("Voice cues every km", isOn: Binding(get: { runs.voiceCues }, set: { runs.voiceCues = $0 }))
                if let jog = container.body.jogWindow {
                    Label("Good window today: \(jog.start.formatted(date: .omitted, time: .shortened)) (\(jog.reason))", systemImage: "sun.max").font(.caption)
                }
                if let s = runs.lastSummary { Text(s).font(.subheadline.bold()) }
            }
            .card(tint: Theme.body)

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
            if !runs.weeklyKm.isEmpty {
                SectionHeader("Weekly distance", symbol: "chart.bar")
                Chart(runs.weeklyKm, id: \.week) { w in
                    BarMark(x: .value("Week", w.week), y: .value("km", w.km)).foregroundStyle(Theme.body.gradient)
                }
                .frame(height: 140)
                .card()
            }
            SectionHeader("Runs", symbol: "map")
            if runs.runs.isEmpty {
                Text("Your runs show up here — tracked in Ninth, or from Strava via Apple Health (see Health).").font(.subheadline).foregroundStyle(.secondary).card()
            }
            ForEach(runs.runs.prefix(20)) { r in
                NavigationLink { RunDetailView(run: r) } label: { RunRow(run: r) }.buttonStyle(.plain)
            }
            let healthRuns = container.body.workouts.filter { $0.kind == "Run" && $0.source?.contains("Ninth") != true }
            if !healthRuns.isEmpty {
                SectionHeader("From Strava / Health", symbol: "heart")
                ForEach(healthRuns.prefix(10)) { w in
                    HStack {
                        Text(w.start.formatted(.dateTime.weekday(.abbreviated).day().month()))
                        Spacer()
                        Text(String(format: "%.2f km · %d min", w.distanceKm ?? 0, Int(w.minutes))).font(.subheadline.monospacedDigit())
                    }
                    .card()
                }
            }
        }
        .task { await runs.reload() }
    }
}

struct RunRow: View {
    var run: RunRecord
    var body: some View {
        HStack(spacing: 12) {
            RouteMap(points: run.points).frame(width: 70, height: 70).clipShape(RoundedRectangle(cornerRadius: 8)).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: "%.2f km", run.meters / 1000)).font(.headline)
                Text("\(TrainMath.duration(run.seconds)) · \(TrainMath.pace(secondsPerKm: run.paceSecondsPerKm)) /km").font(.caption.monospacedDigit())
                Text(run.start.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute())).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .card()
    }
}

struct RouteMap: View {
    var points: [TrainMath.RunPoint]
    var body: some View {
        let coords = points.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
        Map {
            if coords.count > 1 {
                MapPolyline(coordinates: coords).stroke(Theme.rose, lineWidth: 4)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
    }
}

struct RunDetailView: View {
    var run: RunRecord
    var body: some View {
        List {
            Section {
                RouteMap(points: run.points).frame(height: 260).listRowInsets(EdgeInsets())
            }
            Section {
                LabeledContent("Distance", value: String(format: "%.2f km", run.meters / 1000))
                LabeledContent("Time", value: TrainMath.duration(run.seconds))
                LabeledContent("Avg pace", value: "\(TrainMath.pace(secondsPerKm: run.paceSecondsPerKm)) /km")
                LabeledContent("Elevation gain", value: "\(Int(run.elevationGain)) m")
                if run.healthSaved { Label("Saved to Apple Health", systemImage: "heart.fill").foregroundStyle(Theme.rose) }
            }
            if !run.splitTimes.isEmpty {
                Section("Splits") {
                    ForEach(Array(run.splitTimes.enumerated()), id: \.offset) { i, s in
                        HStack { Text("km \(i + 1)"); Spacer(); Text(TrainMath.pace(secondsPerKm: s)).monospacedDigit() }
                    }
                }
            }
        }
        .navigationTitle(run.start.formatted(date: .abbreviated, time: .shortened))
    }
}

/// Full-screen live run.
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
