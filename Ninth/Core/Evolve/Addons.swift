import Foundation
import Observation
import JavaScriptCore
import CryptoKit
import GRDB
import UserNotifications

/// Add-ons (CLAUDE.md §9.2): JavaScript in `Ninth/Addons/<name>/` (manifest.json + main.js),
/// run in JavaScriptCore with a capability-based API. No network, no files outside the API,
/// a time limit, and Nines approves the permissions on first run and whenever the code or
/// manifest changes. API reference: docs/ADDONS.md.
struct AddonManifest: Codable, Hashable, Sendable {
    var name: String
    var version: String
    var description: String?
    var permissions: [String]
    var entry: String?

    static let knownPermissions: [String: String] = [
        "notes": "Read your notes (titles, types, due dates)",
        "notify": "Send you notifications",
        "storage": "Remember its own small settings",
        "creature": "Give your creature XP (max 20 a day)",
    ]
}

/// What an add-on asks the app to draw (declarative, no code).
struct AddonCard: Equatable, Sendable {
    struct Button: Equatable, Sendable, Identifiable { var id: String; var label: String }
    var title: String
    var subtitle: String?
    var text: String?
    var progress: Double?
    var items: [String]
    var buttons: [Button]
}

struct Addon: Identifiable, Hashable, Sendable {
    var folder: String
    var manifest: AddonManifest
    var script: String
    var hash: String
    var id: String { folder }
}

/// Runs scripts on its own serial queue (never the main thread).
final class AddonRuntime: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.ninesunit.ninth.addons", qos: .userInitiated)
    private let db: AppDatabase
    private let onXP: @Sendable (Int, String) -> Void
    static let timeLimit: TimeInterval = 2

    init(db: AppDatabase, onXP: @escaping @Sendable (Int, String) -> Void) {
        self.db = db
        self.onXP = onXP
    }

    struct Result: Sendable { var card: AddonCard?; var logs: [String]; var error: String? }

    /// Loads the script and calls `fn(args)` (e.g. render(), onAction("id")).
    func run(_ addon: Addon, function: String, argument: String? = nil) async -> Result {
        await withCheckedContinuation { (c: CheckedContinuation<Result, Never>) in
            let finished = Atomic()
            // Watchdog: report a timeout if the script doesn't finish in time.
            DispatchQueue.global().asyncAfter(deadline: .now() + Self.timeLimit) {
                if finished.setIfFirst() { c.resume(returning: Result(card: nil, logs: [], error: "Took longer than \(Int(Self.timeLimit))s — stopped waiting for it.")) }
            }
            queue.async { [self] in
                let r = execute(addon, function: function, argument: argument)
                if finished.setIfFirst() { c.resume(returning: r) }
            }
        }
    }

    private func execute(_ addon: Addon, function: String, argument: String?) -> Result {
        guard let ctx = JSContext() else { return Result(card: nil, logs: [], error: "JavaScript engine unavailable") }
        var logs: [String] = []
        var card: AddonCard?
        var error: String?
        let perms = Set(addon.manifest.permissions)
        let storageKey = "addon.storage.\(addon.manifest.name)"

        ctx.exceptionHandler = { _, ex in error = ex?.toString() }
        let ninth = JSValue(newObjectIn: ctx)!

        let log: @convention(block) (String) -> Void = { logs.append($0) }
        ninth.setObject(log, forKeyedSubscript: "log" as NSString)

        let now: @convention(block) () -> String = { NoteDate.format(Date(), includeTime: true) }
        ninth.setObject(now, forKeyedSubscript: "now" as NSString)

        // ninth.ui.card({...})
        let ui = JSValue(newObjectIn: ctx)!
        let cardFn: @convention(block) (JSValue) -> Void = { v in card = AddonRuntime.card(from: v) }
        ui.setObject(cardFn, forKeyedSubscript: "card" as NSString)
        ninth.setObject(ui, forKeyedSubscript: "ui" as NSString)

        // ninth.notes.query({type, limit, search})
        let notes = JSValue(newObjectIn: ctx)!
        let db = self.db
        let query: @convention(block) (JSValue) -> [[String: Any]] = { opts in
            guard perms.contains("notes") else { logs.append("blocked: notes permission"); return [] }
            let type = opts.forProperty("type")?.isString == true ? opts.forProperty("type").toString() : nil
            let search = opts.forProperty("search")?.isString == true ? opts.forProperty("search").toString() : nil
            let limit = min(50, max(1, Int(opts.forProperty("limit")?.toInt32() ?? 20)))
            let rows: [NoteRecord] = (try? db.reader.read { db in
                var q = NoteRecord.all()
                if let type { q = q.filter(Column("type") == type) }
                if let search, !search.isEmpty { q = q.filter(Column("title").like("%\(search)%")) }
                return try q.order(Column("modified").desc).limit(limit).fetchAll(db)
            }) ?? []
            return rows.map { r in
                ["title": r.title, "path": r.path, "type": r.type ?? "", "status": r.status ?? "",
                 "due": r.due.map { NoteDate.format($0, includeTime: true) } ?? ""]
            }
        }
        notes.setObject(query, forKeyedSubscript: "query" as NSString)
        ninth.setObject(notes, forKeyedSubscript: "notes" as NSString)

        // ninth.notify(title, body)
        let notify: @convention(block) (String, String) -> Void = { title, body in
            guard perms.contains("notify") else { logs.append("blocked: notify permission"); return }
            let c = UNMutableNotificationContent()
            c.title = String(title.prefix(60)); c.body = String(body.prefix(200)); c.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "addon.\(UUID().uuidString)", content: c,
                                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)))
        }
        ninth.setObject(notify, forKeyedSubscript: "notify" as NSString)

        // ninth.storage.get/set
        let storage = JSValue(newObjectIn: ctx)!
        let get: @convention(block) (String) -> String? = { key in
            guard perms.contains("storage") else { return nil }
            return (UserDefaults.standard.dictionary(forKey: storageKey) as? [String: String])?[key]
        }
        let set: @convention(block) (String, String) -> Void = { key, value in
            guard perms.contains("storage") else { logs.append("blocked: storage permission"); return }
            var d = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: String] ?? [:]
            guard d.count < 100 || d[key] != nil, value.count < 2000 else { logs.append("storage full"); return }
            d[key] = value
            UserDefaults.standard.set(d, forKey: storageKey)
        }
        storage.setObject(get, forKeyedSubscript: "get" as NSString)
        storage.setObject(set, forKeyedSubscript: "set" as NSString)
        ninth.setObject(storage, forKeyedSubscript: "storage" as NSString)

        // ninth.creature.xp(amount)
        let creature = JSValue(newObjectIn: ctx)!
        let onXP = self.onXP
        let xp: @convention(block) (Int) -> Void = { amount in
            guard perms.contains("creature") else { logs.append("blocked: creature permission"); return }
            onXP(min(20, max(0, amount)), addon.manifest.name)
        }
        creature.setObject(xp, forKeyedSubscript: "xp" as NSString)
        ninth.setObject(creature, forKeyedSubscript: "creature" as NSString)

        ctx.setObject(ninth, forKeyedSubscript: "ninth" as NSString)
        // Remove escape hatches.
        ctx.evaluateScript("var fetch = undefined, XMLHttpRequest = undefined, WebSocket = undefined;")

        ctx.evaluateScript(addon.script)
        if error == nil, let fn = ctx.objectForKeyedSubscript(function), !fn.isUndefined {
            fn.call(withArguments: argument.map { [$0] } ?? [])
        }
        return Result(card: card, logs: logs, error: error)
    }

    static func card(from v: JSValue) -> AddonCard? {
        guard v.isObject else { return nil }
        func str(_ k: String) -> String? { let p = v.forProperty(k); return p?.isString == true ? String(p!.toString().prefix(400)) : nil }
        let progress = v.forProperty("progress").flatMap { $0.isNumber ? min(1, max(0, $0.toDouble())) : nil }
        let items = (v.forProperty("items")?.toArray() as? [Any])?.prefix(20).map { String(describing: $0).prefix(200) }.map(String.init) ?? []
        let buttons: [AddonCard.Button] = (v.forProperty("buttons")?.toArray() as? [[String: Any]])?.prefix(4).compactMap { b in
            guard let id = b["id"] as? String, let label = b["label"] as? String else { return nil }
            return AddonCard.Button(id: id, label: String(label.prefix(24)))
        } ?? []
        return AddonCard(title: str("title") ?? "Add-on", subtitle: str("subtitle"), text: str("text"), progress: progress, items: items, buttons: buttons)
    }

    final class Atomic: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false
        func setIfFirst() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
    }
}

@MainActor
@Observable
final class AddonStore {
    private(set) var addons: [Addon] = []
    private(set) var cards: [String: AddonCard] = [:]
    private(set) var problems: [String: String] = [:]

    private let vault: VaultStore
    private let runtime: AddonRuntime

    init(vault: VaultStore, db: AppDatabase, creature: CreatureStore) {
        self.vault = vault
        self.runtime = AddonRuntime(db: db) { amount, name in
            Task { @MainActor in AddonStore.awardCapped(creature, amount: amount, name: name) }
        }
    }

    static func awardCapped(_ creature: CreatureStore, amount: Int, name: String) {
        let key = "addon.xp.\(NoteDate.format(Date(), includeTime: false))"
        let used = UserDefaults.standard.integer(forKey: key)
        let give = min(amount, max(0, 20 - used))
        guard give > 0 else { return }
        UserDefaults.standard.set(used + give, forKey: key)
        creature.award([.bond: give], reason: "add-on \(name)")
    }

    func reload() async {
        let io = vault.io
        let base = await io.url("Ninth/Addons")
        let folders = (try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        var found: [Addon] = []
        for f in folders where (try? f.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            let rel = "Ninth/Addons/\(f.lastPathComponent)"
            guard let m = try? await io.readText("\(rel)/manifest.json"),
                  let manifest = try? JSONDecoder().decode(AddonManifest.self, from: Data(m.utf8)) else {
                problems[rel] = "manifest.json missing or invalid"
                continue
            }
            guard let script = try? await io.readText("\(rel)/\(manifest.entry ?? "main.js")") else {
                problems[rel] = "\(manifest.entry ?? "main.js") missing"
                continue
            }
            let hash = SHA256.hash(data: Data((m + script).utf8)).map { String(format: "%02x", $0) }.joined()
            found.append(Addon(folder: rel, manifest: manifest, script: script, hash: hash))
        }
        addons = found.sorted { $0.manifest.name < $1.manifest.name }
    }

    /// Approved once per permission set (CLAUDE.md §9.2): code updates with the same permissions run
    /// straight away; any new permission asks again.
    func isApproved(_ a: Addon) -> Bool {
        let d = UserDefaults.standard
        if d.string(forKey: "addon.approved.\(a.folder)") == a.hash { return true }
        return d.string(forKey: "addon.perms.\(a.folder)") == Self.permKey(a)
    }

    static func permKey(_ a: Addon) -> String { a.manifest.permissions.sorted().joined(separator: ",") }

    func approve(_ a: Addon) {
        UserDefaults.standard.set(a.hash, forKey: "addon.approved.\(a.folder)")
        UserDefaults.standard.set(Self.permKey(a), forKey: "addon.perms.\(a.folder)")
        Log.notice("Add-on approved: \(a.manifest.name) \(a.manifest.version) [\(a.manifest.permissions.joined(separator: ","))]", category: "addons")
    }

    func revoke(_ a: Addon) {
        UserDefaults.standard.removeObject(forKey: "addon.approved.\(a.folder)")
        UserDefaults.standard.removeObject(forKey: "addon.perms.\(a.folder)")
        cards[a.id] = nil
    }

    func render(_ a: Addon) async { await call(a, "render", nil) }
    func action(_ a: Addon, _ id: String) async { await call(a, "onAction", id) }

    private func call(_ a: Addon, _ fn: String, _ arg: String?) async {
        guard isApproved(a) else { problems[a.id] = "Not approved yet"; return }
        let r = await runtime.run(a, function: fn, argument: arg)
        if let card = r.card { cards[a.id] = card }
        problems[a.id] = r.error
        for l in r.logs { Log.debug("[\(a.manifest.name)] \(l)", category: "addons") }
        if let e = r.error { Log.warning("Add-on \(a.manifest.name): \(e)", category: "addons") }
    }
}
