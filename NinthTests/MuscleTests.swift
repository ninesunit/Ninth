import XCTest
import SwiftUI
@testable import Ninth

final class MuscleTests: XCTestCase {
    func testRecoveryFadesOverTime() {
        let now = Date()
        let chest = (0..<8).map { _ in MuscleMath.WorkSet(at: now, primary: ["chest"], secondary: ["triceps"]) }
        let fresh = MuscleMath.recovery(chest, now: now)
        XCTAssertLessThan(fresh["chest"]!, 10)
        XCTAssertGreaterThan(fresh["triceps"]!, fresh["chest"]!, "secondary muscles take less fatigue")
        XCTAssertEqual(fresh["quads"], 100)
        let dayLater = MuscleMath.recovery(chest, now: now.addingTimeInterval(24 * 3600))
        XCTAssertGreaterThan(dayLater["chest"]!, fresh["chest"]!)
        let later = MuscleMath.recovery(chest, now: now.addingTimeInterval(50 * 3600))
        XCTAssertEqual(later["chest"], 100)
        XCTAssertEqual(MuscleMath.overall([:]), 100)
    }

    func testTargetsAndLoad() {
        let ex = Exercise(id: "x", name: "X", muscle: "back", secondary: "biceps", equipment: "cable", kind: "weight")
        let t = MuscleMath.targets(ex, guide: nil)
        XCTAssertEqual(t.primary, ["upper-back", "lower-back"])
        XCTAssertEqual(t.secondary, ["biceps"])
        let load = MuscleMath.load([.init(at: Date(), primary: ["chest"], secondary: ["triceps"])])
        XCTAssertEqual(load["chest"], 1)
        XCTAssertEqual(load["triceps"], 0.5)
        XCTAssertEqual(MuscleMath.estimatedMinutes([RoutineItem(exerciseID: "a", sets: 3, reps: 10, restSeconds: 80)]), 6)
    }

    func testBundledGuidesAndAnatomy() {
        let guides = ExerciseGuide.all
        let lib = Exercise.load(bundle: Bundle(for: AppContainer.self))
        XCTAssertFalse(guides.isEmpty)
        for e in lib { XCTAssertNotNil(guides[e.id], "no guide for \(e.id)") }
        let a = Anatomy.shared
        XCTAssertGreaterThan(a.front.count, 20)
        XCTAssertGreaterThan(a.back.count, 20)
        for p in a.front + a.back {
            let r = p.path.boundingRect
            XCTAssertFalse(r.isEmpty, "\(p.slug) parsed empty")
            XCTAssertTrue(r.minX > -20 && r.maxX < 1500 && r.minY > -20 && r.maxY < 1500, "\(p.slug) out of bounds \(r)")
        }
        let slugs = Set((a.front + a.back).map(\.slug))
        for g in MuscleMath.groups { for s in g.slugs { XCTAssertTrue(slugs.contains(s), "no shape for \(s)") } }
    }

    func testSVGParserBasics() {
        let r = SVGPath.parse("M10 10h20v20h-20z").boundingRect
        XCTAssertEqual(r, CGRect(x: 10, y: 10, width: 20, height: 20))
        let c = SVGPath.parse("M0 0c10 0 10 10 0 10-.5-1 .5-2 0-3z").boundingRect
        XCTAssertGreaterThan(c.width, 0)
    }
}
