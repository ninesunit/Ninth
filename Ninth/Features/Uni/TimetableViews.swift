import SwiftUI
import MapKit

/// Week timetable grid (Mon–Sat × 8:00–20:00). Tap a class for room + directions.
struct TimetableGridView: View {
    @Environment(AppContainer.self) private var container
    @State private var weekOffset = 0
    @State private var selected: CalendarService.Upcoming?

    private let startHour = 8, endHour = 20
    private let hourHeight: CGFloat = 54

    var body: some View {
        let week = container.uni.week(containing: Date().addingTimeInterval(Double(weekOffset) * 7 * 86_400)).prefix(6)
        VStack(spacing: 0) {
            HStack {
                Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left") }
                Spacer()
                Text(weekOffset == 0 ? "This week" : (weekOffset == 1 ? "Next week" : week.first.map { $0.day.formatted(.dateTime.day().month()) } ?? ""))
                    .font(.headline)
                Spacer()
                Button { weekOffset += 1 } label: { Image(systemName: "chevron.right") }
            }
            .padding()
            ScrollView {
                HStack(alignment: .top, spacing: 2) {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 30)
                        ForEach(startHour..<endHour, id: \.self) { h in
                            Text("\(h % 12 == 0 ? 12 : h % 12)\(h < 12 ? "a" : "p")")
                                .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                                .frame(width: 30, height: hourHeight, alignment: .topTrailing)
                        }
                    }
                    ForEach(Array(week), id: \.day) { day in
                        VStack(spacing: 0) {
                            let isToday = ReminderPlanner.calendar.isDateInToday(day.day)
                            Text(day.day.formatted(.dateTime.weekday(.abbreviated)))
                                .font(.caption.weight(isToday ? .heavy : .semibold))
                                .foregroundStyle(isToday ? Theme.accent : .primary)
                                .frame(height: 30)
                            ZStack(alignment: .top) {
                                VStack(spacing: 0) {
                                    ForEach(startHour..<endHour, id: \.self) { _ in
                                        Rectangle().fill(Color.secondary.opacity(0.08)).frame(height: hourHeight)
                                            .overlay(alignment: .top) { Rectangle().fill(Color.secondary.opacity(0.15)).frame(height: 1) }
                                    }
                                }
                                ForEach(day.classes) { cls in block(cls) }
                                if isToday { nowLine }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 6)
            }
        }
        .background(Theme.background)
        .navigationTitle("Timetable")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selected) { ClassDetailSheet(event: $0).presentationDetents([.medium, .large]) }
    }

    private func offset(_ d: Date) -> CGFloat {
        let c = ReminderPlanner.calendar.dateComponents([.hour, .minute], from: d)
        return CGFloat(Double((c.hour ?? 0) - startHour) + Double(c.minute ?? 0) / 60) * hourHeight
    }

    private func block(_ cls: CalendarService.Upcoming) -> some View {
        let color = SubjectColor.color(for: container.uni.subject(matching: cls.title)?.code ?? cls.title)
        let height = max(28, offset(cls.end) - offset(cls.start))
        return Button { selected = cls } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(container.uni.subject(matching: cls.title)?.code ?? cls.title).font(.system(size: 10, weight: .heavy)).lineLimit(1)
                if let loc = cls.location, !loc.isEmpty { Text(loc).font(.system(size: 9)).lineLimit(2) }
            }
            .padding(3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 5).fill(color.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.black, lineWidth: 1.5))
            .foregroundStyle(Theme.black)
        }
        .buttonStyle(.plain)
        .frame(height: height)
        .offset(y: offset(cls.start))
        .accessibilityLabel("\(cls.title), \(cls.start.formatted(date: .omitted, time: .shortened)), \(cls.location ?? "")")
    }

    private var nowLine: some View {
        Rectangle().fill(Theme.rose).frame(height: 2).offset(y: offset(Date()))
    }
}

enum SubjectColor {
    static let palette: [Color] = [Theme.sky, Theme.mint, Theme.butter, Theme.pink, Theme.lavender, Theme.orange, Color(hex: 0xA8DCF5), Color(hex: 0xFF9A7A)]
    static func color(for key: String) -> Color {
        palette[abs(key.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }) % palette.count]
    }
}

/// Class detail: time, room, building, directions, attendance.
struct ClassDetailSheet: View {
    @Environment(AppContainer.self) private var container
    var event: CalendarService.Upcoming
    @State private var mapItem: MKMapItem?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(event.title).font(.title3.bold())
                    LabeledContent("When", value: "\(event.start.formatted(.dateTime.weekday(.wide).day().month())) · \(event.start.formatted(date: .omitted, time: .shortened))–\(event.end.formatted(date: .omitted, time: .shortened))")
                    if let loc = event.location, !loc.isEmpty {
                        LabeledContent("Room", value: loc)
                        if let building = RoomInfo.building(for: loc) { LabeledContent("Building", value: building) }
                    }
                    if let s = container.uni.subject(matching: event.title) {
                        NavigationLink("Subject: \(s.code) \(s.name)") { SubjectDetailView(code: s.code) }
                    }
                }
                if let loc = event.location, !loc.isEmpty {
                    Section("Where") {
                        if let item = mapItem {
                            Map(initialPosition: .region(MKCoordinateRegion(center: item.placemark.coordinate, latitudinalMeters: 500, longitudinalMeters: 500))) {
                                Marker(loc, coordinate: item.placemark.coordinate)
                            }
                            .frame(height: 180)
                            .listRowInsets(EdgeInsets())
                        }
                        Button("Directions in Apple Maps") { openMaps(loc) }
                        Text("Campus rooms aren't always on maps — this searches the building at MMU Cyberjaya.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Class")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                if let loc = event.location { mapItem = await RoomInfo.search(loc) }
            }
        }
    }

    private func openMaps(_ room: String) {
        if let item = mapItem {
            item.name = room
            item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
        } else if let q = "\(RoomInfo.building(for: room) ?? room) Multimedia University Cyberjaya".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "http://maps.apple.com/?q=\(q)") {
            UIApplication.shared.open(url)
        }
    }
}

/// MMU room codes → a searchable building (best effort; learns nothing outside the phone).
enum RoomInfo {
    /// e.g. "CQAR1001" → "CQAR" block; "FCI-BR3001" → "FCI". Returns nil when it can't tell.
    static func building(for room: String) -> String? {
        let r = room.uppercased().trimmingCharacters(in: .whitespaces)
        if let m = r.range(of: "^[A-Z]{2,5}(?=[-\\s]?[A-Z]?\\d)", options: .regularExpression) { return String(r[m]) + " building" }
        return nil
    }

    static func search(_ room: String) async -> MKMapItem? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "\(building(for: room) ?? room) Multimedia University Cyberjaya"
        request.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 2.9276, longitude: 101.6416), latitudinalMeters: 3000, longitudinalMeters: 3000)
        if let item = (try? await MKLocalSearch(request: request).start())?.mapItems.first { return item }
        return try? await campus()
    }

    private static func campus() async throws -> MKMapItem? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "Multimedia University Cyberjaya"
        return try await MKLocalSearch(request: request).start().mapItems.first
    }
}
