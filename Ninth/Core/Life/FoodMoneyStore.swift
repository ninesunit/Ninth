import Foundation
import Observation
import GRDB
import UIKit
import Vision

/// Food (CLAUDE.md §7.6) and Money (§7.7).
@MainActor
@Observable
final class FoodMoneyStore {
    private(set) var places: [Place] = []
    private(set) var spends: [Spend] = []

    var weeklyBudget: Double {
        didSet { UserDefaults.standard.set(weeklyBudget, forKey: "money.weeklyBudget") }
    }

    struct QuickBuy: Codable, Hashable, Identifiable { var label: String; var amount: Double; var category: String; var id: String { label } }
    var quickBuys: [QuickBuy] {
        didSet { if let d = try? JSONEncoder().encode(quickBuys) { UserDefaults.standard.set(d, forKey: "money.quickBuys") } }
    }

    private let db: AppDatabase
    private let vault: VaultStore
    private let creature: CreatureStore
    private let models: ModelManager

    init(db: AppDatabase, vault: VaultStore, creature: CreatureStore, models: ModelManager) {
        self.db = db
        self.vault = vault
        self.creature = creature
        self.models = models
        self.weeklyBudget = UserDefaults.standard.object(forKey: "money.weeklyBudget") as? Double ?? 150
        if let d = UserDefaults.standard.data(forKey: "money.quickBuys"), let q = try? JSONDecoder().decode([QuickBuy].self, from: d) {
            self.quickBuys = q
        } else {
            self.quickBuys = [
                QuickBuy(label: "Kopi / teh", amount: 3, category: "food"),
                QuickBuy(label: "Lunch", amount: 10, category: "food"),
                QuickBuy(label: "Dinner", amount: 15, category: "food"),
                QuickBuy(label: "Grab", amount: 8, category: "transport"),
                QuickBuy(label: "Groceries", amount: 30, category: "groceries"),
            ]
        }
    }

    func reload() async {
        do {
            let (p, s) = try await db.reader.read { db in
                (try Place.order(Column("name")).fetchAll(db),
                 try Spend.filter(Column("date") >= Date().addingTimeInterval(-62 * 86_400)).order(Column("date").desc).fetchAll(db))
            }
            places = p
            spends = s
        } catch {
            Log.error("Food/Money reload failed: \(error)", category: "life")
        }
    }

    // MARK: Places

    func savePlace(_ place: Place) async {
        do {
            var p = try await db.writer.write { db -> Place in var x = place; try x.save(db); return x }
            var note = MarkdownNote()
            if let path = p.path, let existing = try? await vault.io.readNote(path) { note = existing }
            note["type"] = "place"
            note["name"] = p.name
            note["area"] = p.area
            note["cuisine"] = p.cuisine
            note["price"] = String(repeating: "$", count: max(1, min(4, p.price)))
            note["liked_by"] = p.likedBy
            note["last_visited"] = p.lastVisited.map { NoteDate.format($0, includeTime: false) }
            if note.body.isEmpty { note.body = "# \(p.name)\n\n\(p.notes ?? "")\n" }
            let path = p.path ?? "Food/Places/\(FileNames.sanitize(p.name)).md"
            try await vault.io.writeText(note.serialized(), to: path)
            if p.path == nil {
                p.path = path
                let saved = p
                try await db.writer.write { db in try saved.update(db) }
            }
        } catch {
            Log.error("Save place failed: \(error)", category: "life")
        }
        await reload()
    }

    func deletePlace(_ place: Place) async {
        _ = try? await db.writer.write { db in try place.delete(db) }
        await reload()
    }

    /// "We ate here": updates last visited, logs to Food/Log, Spark XP for new spots.
    func visited(_ place: Place) async {
        var p = place
        let firstTime = p.visits == 0
        p.visits += 1
        p.lastVisited = Date()
        await savePlace(p)
        let line = "- \(NoteDate.format(Date(), includeTime: true).replacingOccurrences(of: "T", with: " ")) · ate at [[\(p.name)]]\n"
        try? await vault.io.append(line, to: "Food/Log/\(NoteDate.format(Date(), includeTime: false).prefix(7)).md", header: "# Food log\n\n")
        creature.award([.spark: firstTime ? 10 : 3, .bond: 1], reason: firstTime ? "new food spot" : "food spot")
    }

    // MARK: Picker

    struct PickFilters: Equatable {
        var maxPrice = 4
        var cuisine: String? = nil
        var notWithinDays = 7
    }

    func candidates(_ f: PickFilters) -> [Place] {
        FoodMath.filter(places, f, now: Date())
    }

    /// Ninth's pick: model reasoning when available, else weighted random favouring places
    /// not visited recently and liked by both.
    func pick(_ f: PickFilters, mood: String) async -> (Place, String)? {
        let list = candidates(f)
        guard !list.isEmpty else { return nil }
        if models.loadedInfo != nil {
            let menu = list.prefix(12).enumerated().map { "\($0.offset + 1). \($0.element.name) (\($0.element.cuisine ?? "?"), \(String(repeating: "$", count: $0.element.price)), last \($0.element.lastVisited.map { NoteDate.format($0, includeTime: false) } ?? "never"))" }.joined(separator: "\n")
            let prompt = "Mood: \(mood.isEmpty ? "anything" : mood)\nPlaces:\n\(menu)\n\nPick ONE place number and give one fun short reason. Format: <number>. <reason>"
            if let out = await models.complete([ChatMessage(role: .system, content: "You are Ninth helping Nines and his girlfriend decide where to eat. Be quick and playful."),
                                                ChatMessage(role: .user, content: prompt)], maxTokens: 60, temperature: 0.8),
               let n = Int(out.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber }), n >= 1, n <= min(12, list.count) {
                let reason = out.drop { $0.isNumber || $0 == "." || $0 == " " }
                return (list[n - 1], String(reason))
            }
        }
        let p = FoodMath.weightedPick(list, now: Date())
        return (p, FoodMath.reason(for: p, now: Date()))
    }

    /// Fridge → meal ideas.
    func mealIdeas(ingredients: String) async -> String {
        if models.hasModel, let out = await models.complete([
            ChatMessage(role: .system, content: await PromptLibrary.load("meal", vault: vault.io)),
            ChatMessage(role: .user, content: "Ingredients: \(ingredients)")], maxTokens: 260, temperature: 0.7) {
            return out
        }
        return FoodMath.offlineMeals(ingredients)
    }

    // MARK: Money

    func logSpend(amount: Double, label: String, category: String? = nil, date: Date = Date()) async {
        let s = Spend(date: date, amount: amount, category: category ?? MoneyMath.category(for: label), label: label)
        _ = try? await db.writer.write { db in var x = s; try x.insert(db) }
        let month = NoteDate.format(date, includeTime: false).prefix(7)
        let line = "- \(NoteDate.format(date, includeTime: true).replacingOccurrences(of: "T", with: " ")) · RM\(MoneyMath.format(amount)) · \(label) (\(s.category))\n"
        try? await vault.io.append(line, to: "Money/\(month).md", header: "---\ntype: spend_log\nmonth: \(month)\n---\n# Spending \(month)\n\n")
        creature.award([.mind: 1], reason: "spend logged")
        await reload()
    }

    /// Records a spend that the capture flow already wrote to the vault.
    func recordCapturedSpend(amount: Double, label: String) async {
        let s = Spend(date: Date(), amount: amount, category: MoneyMath.category(for: label), label: label)
        _ = try? await db.writer.write { db in var x = s; try x.insert(db) }
        await reload()
    }

    func deleteSpend(_ s: Spend) async {
        _ = try? await db.writer.write { db in try s.delete(db) }
        await reload()
    }

    var spentThisWeek: Double { MoneyMath.spent(spends, inWeekOf: Date()) }
    var safeToSpendToday: Double { MoneyMath.safeToSpendToday(budget: weeklyBudget, spentThisWeek: spentThisWeek, now: Date()) }
    var byCategoryThisWeek: [(String, Double)] { MoneyMath.byCategory(spends, inWeekOf: Date()) }

    /// Reads a receipt photo and returns the most likely total.
    nonisolated static func receiptTotal(from image: UIImage) async -> (Double, String)? {
        let lines = await UniStore.recognizeLines(in: image)
        guard let total = MoneyMath.totalFromReceipt(lines) else { return nil }
        let shop = lines.first { $0.count > 3 && !$0.contains(where: \.isNumber) } ?? "Receipt"
        return (total, shop)
    }
}

/// Pure food logic (tested).
enum FoodMath {
    static func filter(_ places: [Place], _ f: FoodMoneyStore.PickFilters, now: Date) -> [Place] {
        places.filter { p in
            p.price <= f.maxPrice
                && (f.cuisine == nil || p.cuisine?.localizedCaseInsensitiveContains(f.cuisine!) == true)
                && (p.lastVisited == nil || now.timeIntervalSince(p.lastVisited!) > Double(f.notWithinDays) * 86_400)
        }
    }

    static func weight(_ p: Place, now: Date) -> Double {
        let days = p.lastVisited.map { now.timeIntervalSince($0) / 86_400 } ?? 60
        var w = min(60, days) + 5
        if p.likedBy?.localizedCaseInsensitiveContains("both") == true { w *= 1.5 }
        return w
    }

    static func weightedPick(_ list: [Place], now: Date, random: Double = Double.random(in: 0..<1)) -> Place {
        let weights = list.map { weight($0, now: now) }
        var r = random * weights.reduce(0, +)
        for (p, w) in zip(list, weights) {
            r -= w
            if r <= 0 { return p }
        }
        return list.last!
    }

    static func reason(for p: Place, now: Date) -> String {
        if p.lastVisited == nil { return "You've never been — adventure time." }
        let days = Int(now.timeIntervalSince(p.lastVisited!) / 86_400)
        if p.likedBy?.localizedCaseInsensitiveContains("both") == true { return "You both liked it, and it's been \(days) days." }
        return "Haven't been in \(days) days. It misses you."
    }

    static let recipes: [(name: String, needs: [String], method: String)] = [
        ("Egg fried rice", ["rice", "egg"], "Fry garlic, add day-old rice, push aside, scramble eggs, mix, soy sauce."),
        ("Maggi goreng", ["maggi", "egg"], "Boil noodles 2 min, drain, fry with egg, sauce, any veg."),
        ("Telur dadar + rice", ["egg"], "Beat eggs with onion and chilli, fry flat, serve on rice with kicap."),
        ("Chicken rice bowl", ["chicken", "rice"], "Pan-fry chicken with soy + garlic, slice over rice, cucumber if you have it."),
        ("Tuna sandwich", ["tuna", "bread"], "Mix tuna with mayo/pepper, onion if any, toast the bread."),
        ("Stir-fry veg", ["vegetable", "garlic"], "Hot pan, garlic, veg, splash of oyster/soy sauce, 3 minutes."),
        ("Pasta aglio olio", ["pasta", "garlic"], "Boil pasta, fry lots of garlic + chilli in oil, toss with pasta and pasta water."),
        ("Overnight oats", ["oat", "milk"], "Oats + milk 1:1 in a jar overnight, banana or honey on top."),
    ]

    static func offlineMeals(_ ingredients: String) -> String {
        let have = ingredients.lowercased()
        let scored = recipes.map { r in (r, r.needs.filter { have.contains($0) }.count) }
            .filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }.prefix(3)
        guard !scored.isEmpty else { return "Hmm, nothing I know uses that. Rice + egg + kicap never fails though." }
        return scored.map { "• \($0.0.name): \($0.0.method)" }.joined(separator: "\n")
    }
}

/// Pure money logic (tested).
enum MoneyMath {
    static func format(_ amount: Double) -> String {
        amount == amount.rounded() ? String(Int(amount)) : String(format: "%.2f", amount)
    }

    static func category(for label: String) -> String {
        let l = label.lowercased()
        let map: [(String, [String])] = [
            ("transport", ["grab", "bus", "lrt", "mrt", "petrol", "toll", "parking", "train", "taxi"]),
            ("groceries", ["grocer", "tesco", "lotus", "aeon", "mydin", "jaya grocer", "99 speedmart", "speedmart"]),
            ("food", ["kopi", "teh", "lunch", "dinner", "breakfast", "nasi", "mamak", "cafe", "coffee", "food", "makan", "boba", "mcd", "kfc", "meal", "supper"]),
            ("fun", ["game", "steam", "valorant", "riot", "robux", "movie", "cinema", "concert", "spotify"]),
            ("uni", ["book", "print", "stationery", "fee", "lab"]),
            ("music", ["string", "guitar", "pedal", "plugin", "waveform"]),
        ]
        return map.first { $0.1.contains(where: l.contains) }?.0 ?? "other"
    }

    static func weekInterval(_ date: Date) -> DateInterval {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = NoteDate.timeZone
        return cal.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 7 * 86_400)
    }

    static func spent(_ spends: [Spend], inWeekOf date: Date) -> Double {
        let w = weekInterval(date)
        return spends.filter { w.contains($0.date) }.reduce(0) { $0 + $1.amount }
    }

    static func byCategory(_ spends: [Spend], inWeekOf date: Date) -> [(String, Double)] {
        let w = weekInterval(date)
        return Dictionary(grouping: spends.filter { w.contains($0.date) }, by: \.category)
            .map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.1 > $1.1 }
    }

    /// What's left this week, spread over the days left (including today).
    static func safeToSpendToday(budget: Double, spentThisWeek: Double, now: Date) -> Double {
        let w = weekInterval(now)
        let daysLeft = max(1, Int(ceil(w.end.timeIntervalSince(now) / 86_400)))
        return max(0, (budget - spentThisWeek) / Double(daysLeft))
    }

    /// Finds the receipt total: the amount on a TOTAL line, else the largest RM amount.
    static func totalFromReceipt(_ lines: [String]) -> Double? {
        func amounts(_ s: String) -> [Double] {
            guard let re = try? NSRegularExpression(pattern: "(\\d{1,5}[.,]\\d{2})") else { return [] }
            return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap {
                Range($0.range(at: 1), in: s).flatMap { Double(s[$0].replacingOccurrences(of: ",", with: ".")) }
            }
        }
        for (i, line) in lines.enumerated() {
            let l = line.lowercased()
            if l.contains("total") && !l.contains("subtotal") && !l.contains("sub total") {
                if let a = amounts(line).last { return a }
                if i + 1 < lines.count, let a = amounts(lines[i + 1]).first { return a }
            }
        }
        return lines.flatMap(amounts).max()
    }
}
