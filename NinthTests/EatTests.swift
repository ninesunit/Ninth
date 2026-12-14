import XCTest
import CoreLocation
@testable import Ninth

final class EatTests: XCTestCase {
    let here = CLLocationCoordinate2D(latitude: 2.9276, longitude: 101.6418)   // Cyberjaya-ish

    func testOverpassParsing() throws {
        let json = """
        {"elements":[
          {"type":"node","id":1,"lat":2.9280,"lon":101.6420,"tags":{"amenity":"restaurant","name":"Warung Pak Abu","cuisine":"malaysian"}},
          {"type":"way","id":2,"center":{"lat":2.9300,"lon":101.6400},"tags":{"amenity":"cafe","name":"Tiny Brew"}},
          {"type":"node","id":3,"lat":2.93,"lon":101.64,"tags":{"amenity":"fast_food"}}
        ]}
        """
        let places = EatMath.parseOverpass(Data(json.utf8), from: here)
        XCTAssertEqual(places.count, 2, "unnamed places skipped")
        XCTAssertEqual(places[0].cuisine, "Malay")
        XCTAssertEqual(places[1].cuisine, "Cafe")
        XCTAssertEqual(places[1].price, 2)
        XCTAssertLessThan(places[0].distance, 100)
    }

    func testGoogleParsing() {
        let json = """
        {"places":[{"id":"abc","displayName":{"text":"Ramen Bar Kecil"},"location":{"latitude":2.928,"longitude":101.642},
          "rating":4.7,"userRatingCount":120,"priceLevel":"PRICE_LEVEL_MODERATE","primaryTypeDisplayName":{"text":"Ramen restaurant"},
          "currentOpeningHours":{"openNow":true},"googleMapsUri":"https://maps.google.com/?cid=1"}]}
        """
        let p = EatMath.parseGoogle(Data(json.utf8), from: here)
        XCTAssertEqual(p.count, 1)
        XCTAssertEqual(p[0].price, 2)
        XCTAssertEqual(p[0].cuisine, "Japanese")
        XCTAssertEqual(p[0].openNow, true)
    }

    func testMergeAndRanking() {
        var a = FoundPlace(id: "g", name: "Ramen Bar Kecil", cuisine: "Japanese", price: 2, rating: 4.7, ratingCount: 120,
                           latitude: 2.928, longitude: 101.642, sources: ["Google"])
        a.distance = 200
        var b = FoundPlace(id: "o", name: "Ramen Bar Kecil", latitude: 2.92801, longitude: 101.64201, sources: ["OpenStreetMap"])
        b.distance = 200
        var chain = FoundPlace(id: "k", name: "KFC Cyberjaya", cuisine: "Fast food", price: 1, rating: 3.9, ratingCount: 5000,
                               latitude: 2.93, longitude: 101.64, sources: ["Google"])
        chain.distance = 300
        let merged = EatMath.merge([[a, chain], [b]])
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged.first { $0.id == "g" }?.sources, ["Google", "OpenStreetMap"])
        var f = EatMath.Filters()
        XCTAssertEqual(EatMath.apply(f, to: merged).map(\.id), ["g"], "chains hidden by default")
        f.hideChains = false
        f.hiddenGems = true
        XCTAssertEqual(EatMath.apply(f, to: merged).first?.id, "g")
        XCTAssertTrue(EatMath.isChain("McDonald's Puchong"))
        XCTAssertGreaterThan(a.gemScore, chain.gemScore)
        f.maxPrice = 1
        XCTAssertEqual(EatMath.apply(f, to: merged).map(\.id), ["k"])
        f = EatMath.Filters(); f.radiusKm = 0.1
        XCTAssertTrue(EatMath.apply(f, to: merged).isEmpty)
    }

    func testCuisineAndQuery() {
        XCTAssertEqual(EatMath.cuisine(from: "indian;mamak"), "Mamak")
        XCTAssertEqual(EatMath.cuisine(from: "Korean restaurant"), "Korean")
        XCTAssertEqual(EatMath.cuisine(from: "peruvian"), "Peruvian")
        XCTAssertNil(EatMath.cuisine(from: nil))
        let q = EatMath.overpassQuery(lat: 2.9, lon: 101.6, radius: 3000)
        XCTAssertTrue(q.contains("around:3000,2.9000,101.6000"))
        XCTAssertEqual(EatMath.priceLabel(1), "$ · under RM15")
    }
}
