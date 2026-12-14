import XCTest
@testable import Ninth

final class TrainTests: XCTestCase {
    func testLibraryLoadsAndProgramsReferenceRealExercises() {
        let lib = Exercise.load(bundle: Bundle(for: AppContainer.self))
        XCTAssertGreaterThan(lib.count, 80)
        let ids = Set(lib.map(\.id))
        for p in TrainMath.Program.allCases {
            for r in TrainMath.routines(for: p) {
                for item in r.items { XCTAssertTrue(ids.contains(item.exerciseID), "\(p.rawValue) › \(r.name): missing \(item.exerciseID)") }
            }
        }
    }

    func testE1RMAndPRs() {
        XCTAssertEqual(TrainMath.e1RM(weight: 100, reps: 1), 100)
        XCTAssertEqual(TrainMath.e1RM(weight: 100, reps: 10), 133.333, accuracy: 0.01)
        let history = [TrainMath.SetResult(weight: 80, reps: 8), .init(weight: 85, reps: 5)]
        XCTAssertEqual(TrainMath.prs(for: .init(weight: 90, reps: 5), history: history, bodyweight: false), [.heaviest, .e1rm])
        XCTAssertEqual(TrainMath.prs(for: .init(weight: 80, reps: 9), history: history, bodyweight: false), [.e1rm, .volume])
        XCTAssertTrue(TrainMath.prs(for: .init(weight: 70, reps: 5), history: history, bodyweight: false).isEmpty)
        XCTAssertTrue(TrainMath.prs(for: .init(weight: 70, reps: 5), history: [], bodyweight: false).isEmpty, "first time isn't a PR")
        XCTAssertEqual(TrainMath.prs(for: .init(weight: 0, reps: 12), history: [.init(weight: 0, reps: 10)], bodyweight: true), [.reps])
    }

    func testOverloadSuggestion() {
        let hit = [TrainMath.SetResult(weight: 60, reps: 10), .init(weight: 60, reps: 10)]
        XCTAssertEqual(TrainMath.suggestion(last: hit, targetReps: 10, equipment: "barbell"), .init(weight: 62.5, reps: 10))
        XCTAssertEqual(TrainMath.suggestion(last: hit, targetReps: 10, equipment: "dumbbell"), .init(weight: 62, reps: 10))
        XCTAssertEqual(TrainMath.suggestion(last: hit, targetReps: 10, equipment: "bodyweight"), .init(weight: 60, reps: 11))
        XCTAssertEqual(TrainMath.suggestion(last: [.init(weight: 60, reps: 7)], targetReps: 10, equipment: "barbell"), .init(weight: 60, reps: 10))
        XCTAssertNil(TrainMath.suggestion(last: [], targetReps: 10, equipment: "barbell"))
    }

    func testPlatesAndRotation() {
        XCTAssertEqual(TrainMath.plates(total: 100), [25, 15])
        XCTAssertEqual(TrainMath.plates(total: 62.5), [20, 1.25])
        XCTAssertEqual(TrainMath.nextRoutine(names: ["Push", "Pull", "Legs"], lastDone: "Pull"), "Legs")
        XCTAssertEqual(TrainMath.nextRoutine(names: ["Push", "Pull", "Legs"], lastDone: "Legs"), "Push")
        XCTAssertEqual(TrainMath.nextRoutine(names: ["Push", "Pull"], lastDone: nil), "Push")
    }

    /// A straight line north, ~1 m per 0.2 s = 5 m/s (3:20 /km).
    private func line(meters: Int, metersPerSecond: Double = 5) -> [TrainMath.RunPoint] {
        let degPerMeter = 1.0 / 111_195
        return (0...meters / 10).map { i in
            TrainMath.RunPoint(lat: 2.9 + Double(i * 10) * degPerMeter, lon: 101.6, alt: 20, t: Double(i * 10) / metersPerSecond)
        }
    }

    func testSplitsAndBestEffort() {
        let pts = line(meters: 3200)
        let splits = TrainMath.splits(pts)
        XCTAssertEqual(splits.count, 3)
        XCTAssertEqual(splits[0], 200, accuracy: 6)
        XCTAssertEqual(TrainMath.bestEffort(pts, meters: 1000)!, 200, accuracy: 6)
        XCTAssertNil(TrainMath.bestEffort(pts, meters: 5000))
        XCTAssertEqual(TrainMath.cumulative(pts).last!, 3200, accuracy: 40)
        XCTAssertEqual(TrainMath.pace(secondsPerKm: 200), "3:20")
        XCTAssertEqual(TrainMath.duration(3725), "1:02:05")
    }

    func testCSVImportHevyAndStrong() {
        let hevy = """
        "title","start_time","end_time","description","exercise_title","superset_id","exercise_notes","set_index","set_type","weight_kg","reps","distance_km","duration_seconds","rpe"
        "Push","14 Dec 2026, 18:00","14 Dec 2026, 19:00","","Bench Press (Barbell)","","","0","warmup","40","10","","",""
        "Push","14 Dec 2026, 18:00","14 Dec 2026, 19:00","","Bench Press (Barbell)","","","1","normal","80","8","","",""
        """
        let h = TrainMath.parseWorkoutCSV(hevy)
        XCTAssertEqual(h.count, 2)
        XCTAssertTrue(h[0].isWarmup)
        XCTAssertEqual(h[1].weight, 80)
        XCTAssertEqual(h[1].reps, 8)
        XCTAssertEqual(NoteDate.format(h[1].start, includeTime: true), "2026-12-14T18:00")

        let strong = "Date,Workout Name,Exercise Name,Set Order,Weight,Reps\n2026-12-10 07:30:00,Legs,Squat (Barbell),1,100,5\n"
        let s = TrainMath.parseWorkoutCSV(strong)
        XCTAssertEqual(s.first?.exercise, "Squat (Barbell)")
        XCTAssertEqual(s.first?.weight, 100)

        let lib = Exercise.load(bundle: Bundle(for: AppContainer.self))
        XCTAssertEqual(TrainMath.match("Bench Press (Barbell)", in: lib)?.id, "bench-press-barbell")
        XCTAssertEqual(TrainMath.match("Barbell Bench Press", in: lib)?.id, "bench-press-barbell")
        XCTAssertNil(TrainMath.match("Underwater basket weaving", in: lib))
    }

    func testCSVQuotesAndCommas() {
        let rows = TrainMath.csvRows("a,\"b, c\",\"say \"\"hi\"\"\"\n1,2,3\n")
        XCTAssertEqual(rows, [["a", "b, c", "say \"hi\""], ["1", "2", "3"]])
    }
}

final class RouteMathTests: XCTestCase {
    func testThinAndPaceBands() {
        let pts = (0..<200).map { i in TrainMath.RunPoint(lat: 2.9 + Double(i) * 0.0001, lon: 101.6, alt: 10, t: Double(i) * (i < 100 ? 4 : 2)) }
        let thin = TrainMath.thin(pts, maxPoints: 50)
        XCTAssertEqual(thin.count, 50)
        XCTAssertEqual(thin.first, pts.first)
        XCTAssertEqual(thin.last, pts.last)
        let segs = TrainMath.paceSegments(pts)
        XCTAssertFalse(segs.isEmpty)
        XCTAssertEqual(segs.first?.band, 0, "slow start")
        XCTAssertEqual(segs.last?.band, 2, "fast finish")
    }

    func testVaultSubfolderDetection() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Obsidian-\(UUID().uuidString)")
        let parent = root.appendingPathComponent("Obsidian")
        let vault = parent.appendingPathComponent("My vault")
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        XCTAssertEqual(FolderSmarts.vaultSubfolder(in: parent), "My vault", "single folder inside Obsidian")
        try FileManager.default.createDirectory(at: vault.appendingPathComponent(".obsidian"), withIntermediateDirectories: true)
        XCTAssertNil(FolderSmarts.vaultSubfolder(in: vault), "already a vault")
        XCTAssertEqual(FolderSmarts.vaultSubfolder(in: parent), "My vault")
    }
}
