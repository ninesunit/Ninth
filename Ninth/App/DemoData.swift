import Foundation
import GRDB

/// Demo content for CI screenshots (`-demo` launch argument). Never runs otherwise.
@MainActor
enum DemoData {
    static var isEnabled: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    static func seed(_ c: AppContainer) async {
        guard isEnabled else { return }
        if !c.creature.hasStarter {
            c.creature.startHero(name: "Nines", look: HeroLook(skin: 1, hair: "spiky", hairColor: 0, outfit: 0, gear: ["headphones"]))
            c.creature.award([.spark: 210, .mind: 120, .body: 60, .bond: 40], reason: "demo")
            c.creature.pendingLevelUp = nil   // keep screenshots clean
        }
        guard c.index.items.isEmpty else { return }
        let now = Date()
        let drafts: [CaptureDraft] = [
            .init(text: "DSA assignment due Friday 5pm", kind: .deadline, title: "DSA assignment 2", due: now.addingTimeInterval(3 * 86_400), dueHasTime: true, subject: "TDS3651", amount: nil, people: [], confidence: 0.9),
            .init(text: "OOP final exam", kind: .deadline, title: "OOP final exam", due: now.addingTimeInterval(9 * 86_400), dueHasTime: true, subject: "TOP2231", amount: nil, people: [], confidence: 0.9),
            .init(text: "buy a phone charger", kind: .task, title: "Buy a phone charger", due: now.addingTimeInterval(86_400), dueHasTime: false, subject: nil, amount: nil, people: [], confidence: 0.8),
            .init(text: "riff idea: drop D, fuzz, 90 bpm", kind: .songIdea, title: "Riff idea: drop D, fuzz, 90 bpm", due: nil, dueHasTime: false, subject: nil, amount: nil, people: [], confidence: 0.8),
            .init(text: "hmm", kind: .note, title: "Hmm", due: nil, dueHasTime: false, subject: nil, amount: nil, people: [], confidence: 0.1),
        ]
        for d in drafts { await c.capture.save(d) }
        for (name, cuisine, price, days) in [("Kopi Corner", "Kopitiam", 1, 3), ("Sushi Mentai", "Japanese", 3, 20), ("Nasi Kandar Pelita", "Mamak", 1, 40)] {
            await c.life.savePlace(Place(name: name, area: "Cyberjaya", cuisine: cuisine, price: price, likedBy: "both", lastVisited: now.addingTimeInterval(-Double(days) * 86_400)))
        }
        for (amount, label) in [(4.5, "Teh tarik"), (12, "Lunch"), (8, "Grab")] { await c.life.logSpend(amount: amount, label: label) }
        await c.uni.createChapter(name: "Trimester 2610", start: now.addingTimeInterval(-30 * 86_400), end: now.addingTimeInterval(60 * 86_400))
        await c.uni.addSubject(code: "TDS3651", name: "Data Structures & Algorithms")
        await c.uni.addSubject(code: "TOP2231", name: "Object-Oriented Programming")
        await c.uni.saveAssessment(Assessment(subjectCode: "TDS3651", name: "Assignment 1", weight: 20, score: 17, maxScore: 20))
        let days = (0..<14).map { i -> HealthDay in
            let d = now.addingTimeInterval(-Double(i) * 86_400)
            return HealthDay(day: NoteDate.format(d, includeTime: false), steps: 4000 + (i * 733) % 7000, activeEnergy: 300, sleepHours: 6 + Double(i % 3), restingHR: 62)
        }
        let workouts = [WorkoutRecord(uuid: "demo-1", kind: "Run", start: now.addingTimeInterval(-86_400), minutes: 28, distanceKm: 4.1, xpAwarded: true),
                        WorkoutRecord(uuid: "demo-2", kind: "Strength", start: now.addingTimeInterval(-3 * 86_400), minutes: 55, xpAwarded: true)]
        _ = try? await c.db.writer.write { db in
            for d in days { try d.save(db) }
            for w in workouts { try w.save(db) }
        }
        UserDefaults.standard.set(true, forKey: "body.healthAsked")
        await c.body.reload()
        _ = await c.indexer.sync(io: c.vault.io)
        Log.notice("Demo data seeded", category: "demo")
    }
}
