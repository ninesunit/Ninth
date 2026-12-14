import Foundation
import CoreLocation
import MapKit
import Observation
import Security

/// A food spot found automatically near Nines (Apple Maps, OpenStreetMap, optionally Google).
struct FoundPlace: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var cuisine: String?
    var price: Int?            // 1...4, nil = unknown
    var rating: Double?
    var ratingCount: Int?
    var address: String?
    var latitude: Double
    var longitude: Double
    var distance: Double = 0   // metres
    var openNow: Bool?
    var sources: Set<String> = []
    var mapsURL: String?

    var gemScore: Double { EatMath.gemScore(self) }
}

/// Pure parsing + ranking (unit-tested).
enum EatMath {
    static let cuisines = ["Malay", "Chinese", "Mamak", "Indian", "Japanese", "Korean", "Thai", "Western", "Cafe", "Dessert", "Vegetarian", "Fast food"]

    /// Normalises OSM / Google cuisine tags into the chips above.
    static func cuisine(from raw: String?) -> String? {
        guard let raw = raw?.lowercased(), !raw.isEmpty else { return nil }
        let map: [(String, String)] = [
            ("mamak", "Mamak"), ("indian", "Indian"), ("malay", "Malay"), ("malaysian", "Malay"), ("nasi", "Malay"),
            ("chinese", "Chinese"), ("dim_sum", "Chinese"), ("dim sum", "Chinese"), ("cantonese", "Chinese"), ("noodle", "Chinese"),
            ("japanese", "Japanese"), ("sushi", "Japanese"), ("ramen", "Japanese"), ("korean", "Korean"), ("thai", "Thai"),
            ("western", "Western"), ("american", "Western"), ("italian", "Western"), ("pizza", "Western"), ("burger", "Western"), ("steak", "Western"),
            ("coffee", "Cafe"), ("cafe", "Cafe"), ("dessert", "Dessert"), ("ice_cream", "Dessert"), ("bakery", "Dessert"), ("cake", "Dessert"),
            ("vegetarian", "Vegetarian"), ("vegan", "Vegetarian"), ("fast_food", "Fast food"), ("fast food", "Fast food"), ("chicken", "Fast food"),
        ]
        for (k, v) in map where raw.contains(k) { return v }
        return raw.split(separator: ";").first.map { $0.replacingOccurrences(of: "_", with: " ").capitalized }
    }

    /// Overpass (OpenStreetMap) query for food within `radius` metres.
    static func overpassQuery(lat: Double, lon: Double, radius: Int) -> String {
        let around = "around:\(radius),\(String(format: "%.4f", lat)),\(String(format: "%.4f", lon))"
        return "[out:json][timeout:20];(node[\"amenity\"~\"restaurant|cafe|fast_food|food_court|ice_cream\"](\(around));way[\"amenity\"~\"restaurant|cafe|fast_food|food_court\"](\(around)););out center 120;"
    }

    static func parseOverpass(_ data: Data, from origin: CLLocationCoordinate2D) -> [FoundPlace] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let elements = root["elements"] as? [[String: Any]] else { return [] }
        return elements.compactMap { e in
            guard let tags = e["tags"] as? [String: String], let name = tags["name"] ?? tags["name:en"], !name.isEmpty else { return nil }
            let center = e["center"] as? [String: Any]
            guard let lat = (e["lat"] ?? center?["lat"]) as? Double, let lon = (e["lon"] ?? center?["lon"]) as? Double else { return nil }
            let amenity = tags["amenity"] ?? ""
            let price: Int? = switch amenity {
            case "fast_food", "food_court", "ice_cream": 1
            case "cafe": 2
            default: nil
            }
            let kind = EatMath.cuisine(from: tags["cuisine"]) ?? (amenity == "cafe" ? "Cafe" : (amenity == "fast_food" ? "Fast food" : nil))
            let street = [tags["addr:housenumber"], tags["addr:street"], tags["addr:city"]].compactMap { $0 }.joined(separator: " ")
            var p = FoundPlace(id: "osm-\(e["id"] as? Int ?? Int.random(in: 0..<Int.max))", name: name, cuisine: kind, price: price,
                               address: street.isEmpty ? nil : street, latitude: lat, longitude: lon, sources: ["OpenStreetMap"])
            p.distance = distance(origin, lat, lon)
            return p
        }
    }

    /// Google Places API (New) Text Search response.
    static func parseGoogle(_ data: Data, from origin: CLLocationCoordinate2D) -> [FoundPlace] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let places = root["places"] as? [[String: Any]] else { return [] }
        return places.compactMap { g in
            guard let name = (g["displayName"] as? [String: Any])?["text"] as? String,
                  let loc = g["location"] as? [String: Any],
                  let lat = loc["latitude"] as? Double, let lon = loc["longitude"] as? Double else { return nil }
            let price: Int? = switch g["priceLevel"] as? String {
            case "PRICE_LEVEL_FREE", "PRICE_LEVEL_INEXPENSIVE": 1
            case "PRICE_LEVEL_MODERATE": 2
            case "PRICE_LEVEL_EXPENSIVE": 3
            case "PRICE_LEVEL_VERY_EXPENSIVE": 4
            default: nil
            }
            let type = (g["primaryTypeDisplayName"] as? [String: Any])?["text"] as? String
            var p = FoundPlace(id: "g-\(g["id"] as? String ?? name)", name: name, cuisine: cuisine(from: type), price: price,
                               rating: g["rating"] as? Double, ratingCount: g["userRatingCount"] as? Int,
                               address: g["formattedAddress"] as? String, latitude: lat, longitude: lon,
                               openNow: (g["currentOpeningHours"] as? [String: Any])?["openNow"] as? Bool,
                               sources: ["Google"], mapsURL: g["googleMapsUri"] as? String)
            p.distance = distance(origin, lat, lon)
            return p
        }
    }

    static func distance(_ a: CLLocationCoordinate2D, _ lat: Double, _ lon: Double) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: lat, longitude: lon))
    }

    static func normalise(_ name: String) -> String {
        name.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// Same place from several sources → one entry (closest within 120 m with a similar name).
    static func merge(_ lists: [[FoundPlace]]) -> [FoundPlace] {
        var out: [FoundPlace] = []
        for p in lists.joined() {
            let key = normalise(p.name)
            if let i = out.firstIndex(where: {
                let k = normalise($0.name)
                let close = distanceBetween($0, p) < 120
                return close && (k == key || (k.count > 4 && key.count > 4 && (k.hasPrefix(key) || key.hasPrefix(k))))
            }) {
                var m = out[i]
                m.cuisine = m.cuisine ?? p.cuisine
                m.price = m.price ?? p.price
                m.rating = m.rating ?? p.rating
                m.ratingCount = m.ratingCount ?? p.ratingCount
                m.address = m.address ?? p.address
                m.openNow = m.openNow ?? p.openNow
                m.mapsURL = m.mapsURL ?? p.mapsURL
                m.sources.formUnion(p.sources)
                out[i] = m
            } else {
                out.append(p)
            }
        }
        return out
    }

    static func distanceBetween(_ a: FoundPlace, _ b: FoundPlace) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    static let chains = ["mcdonald", "kfc", "burgerking", "pizzahut", "dominos", "starbucks", "subway", "marrybrown", "texaschicken",
                         "secretrecipe", "oldtown", "zus", "tealive", "chatime", "sushiking", "sukiya", "kenny", "nandos", "tealiveplus",
                         "richiamo", "coffeebean", "familymart", "7eleven", "mixue", "baskinrobbins", "llaollao", "tim hortons", "tealgarden"]

    static func isChain(_ name: String) -> Bool {
        let n = normalise(name)
        return chains.contains { n.contains(normalise($0)) }
    }

    /// "Niche" score: loved by few, not a chain, not mainstream-huge. Higher = more of a hidden gem.
    static func gemScore(_ p: FoundPlace) -> Double {
        var s = 0.0
        if isChain(p.name) { s -= 3 }
        if let r = p.rating {
            s += (r - 4.0) * 3                                   // 4.6 → +1.8
            if let n = p.ratingCount {
                if n < 50 { s += 0.3 } else if n < 400 { s += 1.2 } else if n > 3000 { s -= 0.8 }
            }
        } else {
            s += 0.4                                            // only on OSM/Maps = less known
        }
        if p.sources == ["OpenStreetMap"] { s += 0.3 }
        s -= p.distance / 4000                                  // walking-distance bonus
        return s
    }

    struct Filters: Equatable, Sendable {
        var cuisine: String?
        var maxPrice = 4
        var radiusKm = 3.0
        var openNowOnly = false
        var hiddenGems = false
        var hideChains = true
    }

    static func apply(_ f: Filters, to places: [FoundPlace]) -> [FoundPlace] {
        let list = places.filter { p in
            if p.distance > f.radiusKm * 1000 { return false }
            if let c = f.cuisine, p.cuisine?.caseInsensitiveCompare(c) != .orderedSame && !(p.name.lowercased().contains(c.lowercased())) { return false }
            if let price = p.price, price > f.maxPrice { return false }
            if f.openNowOnly, p.openNow == false { return false }
            if f.hideChains, isChain(p.name) { return false }
            return true
        }
        if f.hiddenGems { return list.sorted { $0.gemScore > $1.gemScore } }
        return list.sorted { score($0) > score($1) }
    }

    /// Default ranking: rating (Bayesian, so 5.0 from 3 reviews doesn't win) minus distance.
    static func score(_ p: FoundPlace) -> Double {
        let r = p.rating ?? 3.9, n = Double(p.ratingCount ?? 0)
        let bayes = (r * n + 4.0 * 20) / (n + 20)
        return bayes * 2 - p.distance / 1500
    }

    /// Budget wording in Ringgit.
    static func priceLabel(_ p: Int?) -> String {
        switch p {
        case 1: "$ · under RM15"
        case 2: "$$ · RM15–30"
        case 3: "$$$ · RM30–60"
        case 4: "$$$$ · RM60+"
        default: "price ?"
        }
    }
}

/// Small Keychain wrapper (the optional Google key never goes in UserDefaults, the vault or the repo).
enum Keychain {
    static func set(_ value: String?, for key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key, kSecAttrService as String: "ninth"]
        SecItemDelete(base as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key, kSecAttrService as String: "ninth",
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

/// Finds food automatically and logs visits by itself (CLVisit), so Nines never types places in.
@MainActor
@Observable
final class EatFinder: NSObject, CLLocationManagerDelegate {
    private(set) var results: [FoundPlace] = []
    private(set) var searching = false
    private(set) var status: String?
    private(set) var lastSearch: Date?
    private(set) var origin: CLLocationCoordinate2D?
    var autoVisits: Bool = UserDefaults.standard.object(forKey: "eat.autoVisits") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoVisits, forKey: "eat.autoVisits"); configureVisits() }
    }
    var hasGoogleKey: Bool { (Keychain.get("google.places") ?? "").isEmpty == false }

    private let manager = CLLocationManager()
    @ObservationIgnored private var locationWaiters: [CheckedContinuation<CLLocation?, Never>] = []
    @ObservationIgnored private weak var life: FoodMoneyStore?

    init(life: FoodMoneyStore) {
        self.life = life
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        configureVisits()
    }

    func setGoogleKey(_ key: String?) {
        Keychain.set(key?.trimmingCharacters(in: .whitespacesAndNewlines), for: "google.places")
    }

    // MARK: Search

    func search(_ f: EatMath.Filters) async {
        searching = true
        defer { searching = false }
        status = nil
        guard let here = await currentLocation() else {
            status = "Need your location to find food nearby. Allow it in Settings › Ninth › Location."
            return
        }
        origin = here.coordinate
        let radius = Int(max(1, f.radiusKm) * 1000)
        async let apple = appleSearch(here.coordinate, radius: radius, cuisine: f.cuisine)
        async let osm = osmSearch(here.coordinate, radius: radius)
        async let google = googleSearch(here.coordinate, radius: radius, cuisine: f.cuisine)
        let lists = await [google, apple, osm]
        results = EatMath.merge(lists)
        lastSearch = Date()
        let used = Set(results.flatMap(\.sources)).sorted().joined(separator: ", ")
        status = results.isEmpty ? "Couldn't find anything — try a bigger radius." : "\(results.count) spots from \(used)."
        Log.info("Eat search: \(results.count) places (\(used))", category: "eat")
    }

    private func appleSearch(_ c: CLLocationCoordinate2D, radius: Int, cuisine: String?) async -> [FoundPlace] {
        let region = MKCoordinateRegion(center: c, latitudinalMeters: CLLocationDistance(radius * 2), longitudinalMeters: CLLocationDistance(radius * 2))
        var queries = ["\(cuisine ?? "") restaurant".trimmingCharacters(in: .whitespaces)]
        if cuisine == nil { queries += ["cafe", "kedai makan"] }
        var out: [FoundPlace] = []
        for q in queries {
            let req = MKLocalSearch.Request()
            req.naturalLanguageQuery = q
            req.region = region
            req.resultTypes = .pointOfInterest
            guard let resp = try? await MKLocalSearch(request: req).start() else { continue }
            for item in resp.mapItems {
                guard let name = item.name, let loc = item.placemark.location else { continue }
                var p = FoundPlace(id: "apple-\(name)-\(Int(loc.coordinate.latitude * 1e4))", name: name,
                                   cuisine: EatMath.cuisine(from: cuisine ?? item.pointOfInterestCategory?.rawValue.replacingOccurrences(of: "MKPOICategory", with: "")),
                                   address: item.placemark.thoroughfare.map { [$0, item.placemark.locality].compactMap { $0 }.joined(separator: ", ") },
                                   latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude, sources: ["Apple Maps"])
                p.distance = EatMath.distance(c, p.latitude, p.longitude)
                out.append(p)
            }
        }
        return out
    }

    private func osmSearch(_ c: CLLocationCoordinate2D, radius: Int) async -> [FoundPlace] {
        guard let url = URL(string: "https://overpass-api.de/api/interpreter") else { return [] }
        var req = URLRequest(url: url, timeoutInterval: 25)
        req.httpMethod = "POST"
        let q = EatMath.overpassQuery(lat: c.latitude, lon: c.longitude, radius: min(radius, 8000))
        req.httpBody = "data=\(q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")".data(using: .utf8)
        req.setValue("Ninth-iOS (personal app)", forHTTPHeaderField: "User-Agent")
        guard let result = try? await URLSession.shared.data(for: req), (result.1 as? HTTPURLResponse)?.statusCode == 200 else {
            Log.warning("Overpass search failed", category: "eat")
            return []
        }
        return EatMath.parseOverpass(result.0, from: c)
    }

    private func googleSearch(_ c: CLLocationCoordinate2D, radius: Int, cuisine: String?) async -> [FoundPlace] {
        guard let key = Keychain.get("google.places"), !key.isEmpty,
              let url = URL(string: "https://places.googleapis.com/v1/places:searchText") else { return [] }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(key, forHTTPHeaderField: "X-Goog-Api-Key")
        req.setValue("places.id,places.displayName,places.formattedAddress,places.location,places.rating,places.userRatingCount,places.priceLevel,places.primaryTypeDisplayName,places.googleMapsUri,places.currentOpeningHours.openNow",
                     forHTTPHeaderField: "X-Goog-FieldMask")
        let body: [String: Any] = [
            "textQuery": "\(cuisine ?? "best local") food",
            "maxResultCount": 20,
            "locationBias": ["circle": ["center": ["latitude": c.latitude, "longitude": c.longitude], "radius": Double(min(radius, 50_000))]],
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let result = try? await URLSession.shared.data(for: req) else { return [] }
        let data = result.0
        if let code = (result.1 as? HTTPURLResponse)?.statusCode, code != 200 {
            Log.warning("Google Places HTTP \(code)", category: "eat")
            status = "Google key rejected (HTTP \(code)) — using Maps + OpenStreetMap."
            return []
        }
        return EatMath.parseGoogle(data, from: c)
    }

    /// Saves a found spot into Nines' own places (vault note + picker list).
    func save(_ f: FoundPlace) async -> Place? {
        guard let life else { return nil }
        if let existing = life.places.first(where: { EatMath.normalise($0.name) == EatMath.normalise(f.name) }) { return existing }
        var p = Place(name: f.name)
        p.cuisine = f.cuisine
        p.price = f.price ?? 2
        p.area = f.address
        p.latitude = f.latitude
        p.longitude = f.longitude
        p.notes = [f.rating.map { String(format: "%.1f★", $0) + (f.ratingCount.map { " (\($0) reviews)" } ?? "") }, "Found via \(f.sources.sorted().joined(separator: ", "))"]
            .compactMap { $0 }.joined(separator: " · ")
        await life.savePlace(p)
        await life.reload()
        return life.places.first { EatMath.normalise($0.name) == EatMath.normalise(f.name) }
    }

    // MARK: Location

    func currentLocation() async -> CLLocation? {
        switch manager.authorizationStatus {
        case .denied, .restricted: return nil
        case .notDetermined: manager.requestWhenInUseAuthorization()
        default: break
        }
        if let l = manager.location, Date().timeIntervalSince(l.timestamp) < 300 { return l }
        return await withCheckedContinuation { c in
            locationWaiters.append(c)
            manager.requestLocation()
        }
    }

    private func resolveWaiters(_ l: CLLocation?) {
        let w = locationWaiters
        locationWaiters = []
        for c in w { c.resume(returning: l) }
    }

    // MARK: Automatic visits (CLVisit)

    private func configureVisits() {
        guard manager.authorizationStatus == .authorizedAlways else {
            manager.stopMonitoringVisits()
            return
        }
        if autoVisits { manager.startMonitoringVisits() } else { manager.stopMonitoringVisits() }
    }

    /// Asks for "Always" so visits to food spots get logged by themselves.
    func enableAutoVisits() {
        autoVisits = true
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.requestAlwaysAuthorization()
    }

    var visitStatus: String {
        switch manager.authorizationStatus {
        case .authorizedAlways: autoVisits ? "On — food visits log themselves." : "Off"
        case .authorizedWhenInUse: "Needs “Always” location to log visits by itself."
        case .denied, .restricted: "Location is off for Ninth."
        default: "Not set up yet."
        }
    }

    private func handleVisit(lat: Double, lon: Double, arrival: Date, departure: Date) async {
        guard autoVisits, let life else { return }
        let stayed = departure == .distantFuture ? 0 : departure.timeIntervalSince(arrival)
        guard stayed >= 15 * 60, stayed < 4 * 3600 else { return }
        let here = CLLocation(latitude: lat, longitude: lon)
        if let place = life.places.first(where: { p in
            guard let la = p.latitude, let lo = p.longitude else { return false }
            return here.distance(from: CLLocation(latitude: la, longitude: lo)) < 90
        }) {
            if let last = place.lastVisited, arrival.timeIntervalSince(last) < 3 * 3600 { return }
            await life.visited(place)
            Log.notice("Auto-logged visit: \(place.name)", category: "eat")
            return
        }
        // Unknown spot: ask Apple Maps what food POI is right here.
        let req = MKLocalPointsOfInterestRequest(center: here.coordinate, radius: 60)
        req.pointOfInterestFilter = MKPointOfInterestFilter(including: [.restaurant, .cafe, .bakery, .foodMarket])
        guard let item = try? await MKLocalSearch(request: req).start().mapItems.first, let name = item.name else { return }
        let f = FoundPlace(id: "visit-\(name)", name: name, cuisine: EatMath.cuisine(from: item.pointOfInterestCategory?.rawValue.replacingOccurrences(of: "MKPOICategory", with: "")),
                           latitude: lat, longitude: lon, sources: ["Apple Maps"])
        if let p = await save(f) {
            await life.visited(p)
            Log.notice("Auto-discovered + logged: \(name)", category: "eat")
        }
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let l = locations.last
        Task { @MainActor in self.resolveWaiters(l) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.resolveWaiters(nil) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.configureVisits() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        let lat = visit.coordinate.latitude, lon = visit.coordinate.longitude
        let a = visit.arrivalDate, d = visit.departureDate
        Task { @MainActor in await self.handleVisit(lat: lat, lon: lon, arrival: a, departure: d) }
    }
}
