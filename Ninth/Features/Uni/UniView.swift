import SwiftUI
import PhotosUI

struct UniView: View {
    @Environment(AppContainer.self) private var container
    @State private var showNewChapter = false
    @State private var showAddSubject = false
    @State private var bosses: [UniStore.Boss] = []
    @State private var dayOffset = 0
    @State private var scanItem: PhotosPickerItem?
    @State private var scanned: [CaptureDraft]?
    @State private var scanning = false
    @State private var pickingFolder = false
    @State private var folderError: String?

    var body: some View {
        let uni = container.uni
        Dashboard {
            importCard
            if let chapter = uni.currentChapter {
                chapterHeader(chapter)
                if !ClassChangeWatcher.recentChanges.isEmpty { changesCard }
                NavigationLink { TimetableGridView() } label: {
                    Label("Open week timetable", systemImage: "calendar.day.timeline.left").font(.subheadline.weight(.semibold))
                }
                timetable
                if !bosses.isEmpty { bossSection }
                subjectsSection
                toolsSection(chapter)
            } else {
                Button("Or set up a chapter by hand") { showNewChapter = true }
                    .font(.footnote)
                if !CalendarService.hasReadAccess {
                    Button("Connect your calendar first") { Task { if await container.calendar.requestAccess() { await container.refresh(force: true) } } }
                        .buttonStyle(PixelButtonStyle(fill: Theme.sky, foreground: Theme.black))
                }
            }
        }
        .navigationTitle("Uni")
        .sheet(isPresented: $showNewChapter) { NewChapterSheet() }
        .sheet(isPresented: $pickingFolder) {
            FolderPicker { result in
                pickingFolder = false
                if case .success(let url) = result {
                    folderError = container.uniImporter.setFolder(url)
                    Task { await container.refresh(force: true) }
                } else if case .failure(let e) = result { folderError = e.localizedDescription }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showAddSubject) { AddSubjectSheet() }
        .sheet(item: Binding(get: { scanned.map { ScanResult(drafts: $0) } }, set: { scanned = $0?.drafts })) { r in
            ScanProposalsSheet(drafts: r.drafts)
        }
        .task { bosses = await uni.bosses() }
        .refreshable {
            await uni.syncAttendance()
            bosses = await uni.bosses()
        }
        .onChange(of: scanItem) { _, item in
            guard let item else { return }
            Task {
                scanning = true
                defer { scanning = false; scanItem = nil }
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    let lines = await UniStore.recognizeLines(in: image)
                    scanned = uni.proposals(fromOCR: lines, router: container.capture.router)
                    Log.info("Scanned \(lines.count) lines → \(scanned?.count ?? 0) proposals", category: "uni")
                }
            }
        }
    }

    @ViewBuilder
    private var importCard: some View {
        if let name = container.uniImporter.folderName {
            VStack(alignment: .leading, spacing: 4) {
                Label("Reading “\(name)”", systemImage: "folder.badge.gearshape").font(.subheadline.weight(.semibold))
                if let r = container.lastUniImport, r.files > 0 {
                    Text("Just read \(r.files) file(s): \(r.subjects) subject(s), \(r.assessments) assessment(s), \(r.deadlines) deadline(s).")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("New files there are picked up automatically.").font(.caption).foregroundStyle(.secondary)
                }
                Button("Change folder") { pickingFolder = true }.font(.caption)
            }
            .card()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Link your trimester folder").font(.title2.bold())
                Text("Pick the iCloud folder with your uni files once. Ninth reads every PDF, slide, doc and screenshot, creates your subjects, assessments and deadlines, and keeps checking for new files — every trimester.")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button { pickingFolder = true } label: { Label("Choose folder", systemImage: "folder") }
                    .buttonStyle(PixelButtonStyle(fill: Theme.mind))
                if let folderError { Text(folderError).font(.caption).foregroundStyle(Theme.rose) }
            }
            .card(tint: Theme.mind)
        }
    }

    private var changesCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Timetable changes", systemImage: "exclamationmark.arrow.circlepath").font(.headline).foregroundStyle(Theme.orange)
            ForEach(ClassChangeWatcher.recentChanges.prefix(4), id: \.self) { Text($0).font(.caption) }
        }
        .card(tint: Theme.orange)
    }

    private func chapterHeader(_ c: Chapter) -> some View {
        let total = c.end.timeIntervalSince(c.start), done = Date().timeIntervalSince(c.start)
        let week = max(1, Int(done / (7 * 86_400)) + 1)
        return VStack(alignment: .leading, spacing: 8) {
            Text(c.name).font(.title2.bold())
            Text("Week \(week) · ends \(c.end.formatted(date: .abbreviated, time: .omitted))").font(.subheadline).foregroundStyle(.secondary)
            PixelProgressBar(value: min(1, max(0, done / max(1, total))), color: Theme.mind)
        }
        .card(tint: Theme.mind)
    }

    private var timetable: some View {
        let week = container.uni.week(containing: Date().addingTimeInterval(Double(dayOffset) * 7 * 86_400))
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Timetable", symbol: "calendar") {
                HStack {
                    Button { dayOffset -= 1 } label: { Image(systemName: "chevron.left") }
                    Button("This week") { dayOffset = 0 }.font(.caption).disabled(dayOffset == 0)
                    Button { dayOffset += 1 } label: { Image(systemName: "chevron.right") }
                }
            }
            if container.uni.activeSubjects.isEmpty {
                Text("Add subjects below and your classes appear here.").font(.subheadline).foregroundStyle(.secondary).card()
            } else {
                ForEach(week.filter { !$0.classes.isEmpty }, id: \.day) { day in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(day.day.formatted(.dateTime.weekday(.wide).day().month()))
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(ReminderPlanner.calendar.isDateInToday(day.day) ? Theme.accent : .secondary)
                        ForEach(day.classes) { cls in
                            HStack {
                                Text(cls.start.formatted(date: .omitted, time: .shortened)).font(.caption.monospacedDigit()).frame(width: 70, alignment: .leading)
                                VStack(alignment: .leading) {
                                    Text(cls.title).font(.subheadline.weight(.semibold))
                                    if let loc = cls.location, !loc.isEmpty { Text(loc).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                    }
                    .card()
                }
                if week.allSatisfy({ $0.classes.isEmpty }) {
                    Text("No classes this week 🎉").foregroundStyle(.secondary).card()
                }
            }
        }
    }

    private var bossSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Exam bosses", symbol: "flame")
            ForEach(bosses) { boss in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("👾").font(.title)
                        VStack(alignment: .leading) {
                            Text(boss.item.title).font(.headline)
                            if let due = boss.item.due {
                                Text("Battle \(ReminderPlanner.describe(due, hasTime: boss.item.dueHasTime, now: Date()))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text("\(boss.hp) HP").font(.headline.monospacedDigit()).foregroundStyle(boss.hp > 50 ? Theme.rose : Theme.green)
                    }
                    PixelProgressBar(value: Double(boss.hp) / 100, color: Theme.rose)
                    Text(boss.hp == 0 ? "Defeated! You're ready." : "Each study note or 5 focus minutes on \(boss.item.subject ?? "this subject") deals damage.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .card(tint: Theme.rose)
            }
        }
    }

    private var subjectsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Subjects", symbol: "books.vertical") {
                Button { showAddSubject = true } label: { Image(systemName: "plus.circle.fill") }
                    .accessibilityLabel("Add subject")
            }
            ForEach(container.uni.activeSubjects) { s in
                NavigationLink { SubjectDetailView(code: s.code) } label: { SubjectCard(subject: s) }
                    .buttonStyle(.plain)
            }
            if container.uni.activeSubjects.isEmpty {
                Button("Add subjects") { showAddSubject = true }.buttonStyle(PixelButtonStyle(fill: Theme.mind))
            }
        }
    }

    private func toolsSection(_ chapter: Chapter) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Tools", symbol: "wrench.and.screwdriver")
            HStack(spacing: 10) {
                PhotosPicker(selection: $scanItem, matching: .images) {
                    Tile(symbol: scanning ? "hourglass" : "doc.viewfinder", title: "Scan", subtitle: "Deadlines from a screenshot", color: Theme.sky)
                }
                .buttonStyle(.plain)
                NavigationLink { FlashcardReviewView(subject: nil) } label: {
                    Tile(symbol: "rectangle.on.rectangle.angled", title: "Quiz me", subtitle: "\(container.uni.dueCards) cards due", color: Theme.purple)
                }
                .buttonStyle(.plain)
            }
            NavigationLink { CloseChapterView(chapter: chapter) } label: {
                Label("Close this chapter…", systemImage: "archivebox").font(.subheadline)
            }
            .padding(.top, 4)
        }
    }
}

struct ScanResult: Identifiable { var drafts: [CaptureDraft]; var id: Int { drafts.count } }

struct SubjectCard: View {
    @Environment(AppContainer.self) private var container
    var subject: Subject

    var body: some View {
        let att = container.uni.attendanceSummary(for: subject)
        let grade = container.uni.gradeSummary(for: subject)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(subject.code).font(.caption.weight(.heavy)).foregroundStyle(Theme.mind)
                Text(subject.name).font(.headline).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(att.rate * 100))%").font(.headline.monospacedDigit())
                    .foregroundStyle(att.status == .below ? Theme.rose : (att.status == .tight ? Theme.orange : Theme.green))
                Text("attendance").font(.caption2).foregroundStyle(.secondary)
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text(grade.projectedGrade ?? "—").font(.headline)
                Text("grade").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(width: 44)
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

struct NewChapterSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(14 * 7 * 86_400)

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name (e.g. Trimester 2610)", text: $name)
                DatePicker("Starts", selection: $start, displayedComponents: .date)
                DatePicker("Ends", selection: $end, in: start..., displayedComponents: .date)
            }
            .navigationTitle("New chapter")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        Task { await container.uni.createChapter(name: name.isEmpty ? "Trimester" : name, start: start, end: end); dismiss() }
                    }
                }
            }
        }
    }
}

struct AddSubjectSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var name = ""
    @State private var minAttendance = 80.0

    var body: some View {
        NavigationStack {
            Form {
                let suggestions = container.uni.suggestedSubjects()
                if !suggestions.isEmpty {
                    Section("Found in your calendar") {
                        ForEach(suggestions, id: \.code) { s in
                            Button {
                                Task { await container.uni.addSubject(code: s.code, name: s.name) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading) { Text(s.code).font(.headline); Text(s.name).font(.caption) }
                                    Spacer()
                                    Text("\(s.matches) events").font(.caption).foregroundStyle(.secondary)
                                    Image(systemName: "plus.circle.fill")
                                }
                            }
                        }
                    }
                }
                Section("Add manually") {
                    TextField("Code (e.g. TSE2231)", text: $code).textInputAutocapitalization(.characters)
                    TextField("Name", text: $name)
                    Stepper("Min attendance \(Int(minAttendance))%", value: $minAttendance, in: 50...100, step: 5)
                    Button("Add") {
                        Task { await container.uni.addSubject(code: code, name: name.isEmpty ? code : name, minAttendance: minAttendance / 100); code = ""; name = "" }
                    }
                    .disabled(code.isEmpty)
                }
            }
            .navigationTitle("Subjects")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct SubjectDetailView: View {
    @Environment(AppContainer.self) private var container
    var code: String
    @State private var showAssessment: Assessment?
    @State private var making = false
    @State private var made: Int?

    var body: some View {
        let uni = container.uni
        if let s = uni.subjects.first(where: { $0.code == code }) {
            let att = uni.attendanceSummary(for: s)
            let grade = uni.gradeSummary(for: s)
            List {
                Section("Attendance") {
                    LabeledContent("Rate", value: "\(Int(att.rate * 100))% (\(att.attended)/\(att.held))")
                    LabeledContent("Minimum", value: "\(Int(s.minAttendance * 100))%")
                    LabeledContent("Classes left", value: "\(att.remaining)")
                    Text(att.status == .below ? "⚠️ Below the minimum — every class counts now."
                         : "You can miss \(att.canMiss) more and still be fine.")
                        .font(.subheadline)
                        .foregroundStyle(att.status == .below ? Theme.rose : .primary)
                    ForEach((uni.attendance[code] ?? []).reversed().prefix(20)) { r in
                        Toggle(isOn: Binding(get: { r.attended }, set: { v in Task { await uni.setAttended(r, v) } })) {
                            VStack(alignment: .leading) {
                                Text(r.start.formatted(date: .abbreviated, time: .shortened)).font(.subheadline)
                                Text(r.title).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section("Grades") {
                    if let avg = grade.currentAverage {
                        LabeledContent("So far", value: String(format: "%.0f%% (%@)", avg, grade.projectedGrade ?? ""))
                    }
                    ForEach(uni.assessments[code] ?? []) { a in
                        Button { showAssessment = a } label: {
                            HStack {
                                Text(a.name)
                                Spacer()
                                Text(a.score.map { "\(MoneyMath.format($0))/\(MoneyMath.format(a.maxScore))" } ?? "—").foregroundStyle(.secondary)
                                Text("\(Int(a.weight))%").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                    Button("Add assessment") { showAssessment = Assessment(subjectCode: code, name: "", weight: 10) }
                    ForEach(["A", "B+", "B"], id: \.self) { target in
                        if let min = UniMath.minimum(for: target), let need = UniMath.neededOnRemaining(grade, target: min) {
                            Text(need <= 0 ? "\(target): already secured 🎉" : (need > 100 ? "\(target): out of reach this time" : "\(target): need \(Int(need.rounded(.up)))% on what's left"))
                                .font(.subheadline)
                        }
                    }
                }
                Section("Study") {
                    NavigationLink("Review flashcards") { FlashcardReviewView(subject: code) }
                    Button(making ? "Making cards…" : "Make flashcards from my notes") {
                        Task { making = true; made = await uni.generateCards(for: s); making = false }
                    }
                    .disabled(making)
                    if let made { Text(made == 0 ? "No notes tagged \(code) yet — capture some with the code in them." : "Made \(made) cards.").font(.caption) }
                }
                Section {
                    Button("Remove subject", role: .destructive) { Task { await uni.deleteSubject(s) } }
                }
            }
            .navigationTitle("\(s.code)")
            .sheet(item: $showAssessment) { a in AssessmentSheet(assessment: a) }
        } else {
            EmptyState(symbol: "questionmark", title: "Subject gone", message: "It was removed.")
        }
    }
}

struct AssessmentSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State var assessment: Assessment
    @State private var scoreText = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name (e.g. Assignment 1)", text: $assessment.name)
                Stepper("Weight \(Int(assessment.weight))%", value: $assessment.weight, in: 1...100)
                TextField("Score (leave empty if not marked)", text: $scoreText).keyboardType(.decimalPad)
                Stepper("Out of \(Int(assessment.maxScore))", value: $assessment.maxScore, in: 1...200, step: 5)
                Toggle("Final exam", isOn: $assessment.isFinal)
                if assessment.id != nil {
                    Button("Delete", role: .destructive) { Task { await container.uni.deleteAssessment(assessment); dismiss() } }
                }
            }
            .navigationTitle(assessment.id == nil ? "New assessment" : "Edit")
            .onAppear { scoreText = assessment.score.map { MoneyMath.format($0) } ?? "" }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        assessment.score = Double(scoreText.replacingOccurrences(of: ",", with: "."))
                        Task { await container.uni.saveAssessment(assessment); dismiss() }
                    }
                    .disabled(assessment.name.isEmpty)
                }
            }
        }
    }
}

struct FlashcardReviewView: View {
    @Environment(AppContainer.self) private var container
    var subject: String?
    @State private var cards: [Flashcard] = []
    @State private var flipped = false

    var body: some View {
        VStack(spacing: 20) {
            if let card = cards.first {
                Text("\(cards.count) left").font(.caption).foregroundStyle(.secondary)
                Button { withAnimation(.spring) { flipped.toggle() } } label: {
                    VStack(spacing: 12) {
                        Text(flipped ? "ANSWER" : "QUESTION").font(.caption2.weight(.heavy)).foregroundStyle(Theme.accent)
                        Text(flipped ? card.back : card.front).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 220)
                    .card(tint: flipped ? Theme.green : Theme.purple)
                    .rotation3DEffect(.degrees(flipped ? 360 : 0), axis: (x: 0, y: 1, z: 0))
                }
                .buttonStyle(.plain)
                if flipped {
                    HStack(spacing: 8) {
                        grade("Forgot", 0, Theme.rose)
                        grade("Hard", 1, Theme.orange)
                        grade("Good", 2, Theme.green)
                        grade("Easy", 3, Theme.blue)
                    }
                } else {
                    Text("Tap the card to flip").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                EmptyState(symbol: "checkmark.seal", title: "All caught up", message: "No cards due. Make some from a subject's page.")
            }
            Spacer()
        }
        .padding()
        .background(Theme.background)
        .navigationTitle("Quiz me")
        .task { cards = await container.uni.cardsDue(subject: subject) }
    }

    private func grade(_ label: String, _ q: Int, _ color: Color) -> some View {
        Button(label) {
            guard let card = cards.first else { return }
            Task {
                await container.uni.grade(card, quality: q)
                cards.removeFirst()
                if q == 0 { var c = card; c.due = Date(); cards.append(c) }
                flipped = false
            }
        }
        .buttonStyle(PixelButtonStyle(fill: color, foreground: Theme.black))
    }
}

struct ScanProposalsSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State var drafts: [CaptureDraft]
    @State private var selected: Set<Int> = []
    @State private var saved = 0

    var body: some View {
        NavigationStack {
            List {
                if drafts.isEmpty {
                    Text("Couldn't find any dates in that screenshot. Try a clearer crop of the timetable or announcement.")
                }
                ForEach(drafts.indices, id: \.self) { i in
                    Button {
                        if selected.contains(i) { selected.remove(i) } else { selected.insert(i) }
                    } label: {
                        HStack {
                            Image(systemName: selected.contains(i) ? "checkmark.circle.fill" : "circle").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading) {
                                Text(drafts[i].title).font(.subheadline.weight(.semibold))
                                Text("\(drafts[i].kind.label) · \(drafts[i].due.map { ReminderPlanner.describe($0, hasTime: drafts[i].dueHasTime, now: Date()) } ?? "")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .navigationTitle("Found \(drafts.count)")
            .onAppear { selected = Set(drafts.indices) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save \(selected.count)") {
                        Task {
                            for i in selected.sorted() { await container.capture.save(drafts[i]) }
                            dismiss()
                        }
                    }
                    .disabled(selected.isEmpty)
                }
            }
        }
    }
}

struct CloseChapterView: View {
    @Environment(AppContainer.self) private var container
    var chapter: Chapter
    @State private var summary: String?

    var body: some View {
        Dashboard {
            if let summary {
                Text("Chapter closed 🎓").font(.title.bold())
                Text(summary).font(.callout.monospaced()).card()
                Text("+300 Mind XP. Check if your creature evolved!").font(.headline).foregroundStyle(Theme.accent)
            } else {
                Text("Close \(chapter.name)?").font(.title2.bold())
                Text("Ninth archives the subjects, writes a summary to Uni/Archive/, and gives your creature a big XP bonus. Your notes stay exactly where they are.")
                    .foregroundStyle(.secondary)
                Button("Close chapter") { Task { summary = await container.uni.closeChapter(chapter) } }
                    .buttonStyle(PixelButtonStyle(fill: Theme.mind))
            }
        }
        .navigationTitle("Chapter close")
    }
}
