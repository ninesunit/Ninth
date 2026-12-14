import XCTest
@testable import Ninth

final class ModuleTests: XCTestCase {
    func testTabsAreCappedDedupedAndSkipHidden() {
        let t = ModuleLayout.tabs([.brain, .brain, .eat, .games, .uni, .train], hidden: [.games])
        XCTAssertEqual(t, [.brain, .eat, .uni])
    }

    func testMoreHoldsTheRest() {
        let more = ModuleLayout.more(tabs: [.brain, .uni, .train], hidden: [.games])
        XCTAssertFalse(more.contains(.brain))
        XCTAssertFalse(more.contains(.games))
        XCTAssertTrue(more.contains(.eat))
        XCTAssertEqual(more.count, AppModule.allCases.count - 4)
    }

    func testHomeKeepsNewCards() {
        XCTAssertEqual(ModuleLayout.home([.quests, .hero], hidden: [.actions]), [.quests, .hero, .now, .capture])
    }

    func testAddonVersionsAndSafety() {
        XCTAssertTrue(AddonLibraryMath.isNewer("1.10.0", than: "1.9.2"))
        XCTAssertFalse(AddonLibraryMath.isNewer("1.0", than: "1.0.0"))
        XCTAssertFalse(AddonLibraryMath.isNewer("0.9", than: "1.0"))
        XCTAssertTrue(AddonLibraryMath.isSafeFile("main.js"))
        XCTAssertFalse(AddonLibraryMath.isSafeFile("../evil.js"))
        XCTAssertFalse(AddonLibraryMath.isSafeFile(".hidden"))
        XCTAssertTrue(AddonLibraryMath.isSafeID("water-tracker"))
        XCTAssertFalse(AddonLibraryMath.isSafeID("../x"))
    }

    func testLibraryIndexInRepoDecodes() throws {
        // The store reads addons-library/index.json; keep it valid.
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("addons-library/index.json")
        let index = try JSONDecoder().decode(LibraryIndex.self, from: Data(contentsOf: url))
        XCTAssertFalse(index.addons.isEmpty)
        for a in index.addons {
            XCTAssertTrue(AddonLibraryMath.isSafeID(a.id))
            XCTAssertTrue(a.files.contains("manifest.json"))
        }
    }
}
