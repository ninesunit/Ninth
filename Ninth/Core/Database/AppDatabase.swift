import Foundation
import GRDB

/// SQLite (GRDB) — the fast index of the vault plus app-only state (CLAUDE.md §3).
/// Notes can always be rebuilt from the vault; app state (attendance, grades, health days,
/// XP history…) lives here and is mirrored to the vault where it matters.
final class AppDatabase: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    var reader: any DatabaseReader { writer }

    /// On-disk database in Application Support (not backed up: it's rebuildable / re-syncable).
    static func makeShared() -> AppDatabase {
        do {
            let url = Paths.applicationSupport.appendingPathComponent("ninth.sqlite")
            var config = Configuration()
            config.foreignKeysEnabled = true
            let pool = try DatabasePool(path: url.path, configuration: config)
            return try AppDatabase(pool)
        } catch {
            Log.error("Database open failed (\(error)); using in-memory DB", category: "db")
            return try! AppDatabase(DatabaseQueue())
        }
    }

    /// Empty in-memory database for tests.
    static func makeEmpty() -> AppDatabase { try! AppDatabase(DatabaseQueue()) }

    static var migrator: DatabaseMigrator {
        var m = DatabaseMigrator()

        m.registerMigration("v1-notes") { db in
            try db.create(table: "note") { t in
                t.primaryKey("path", .text)
                t.column("ninthID", .text).indexed()
                t.column("type", .text).indexed()
                t.column("title", .text).notNull()
                t.column("body", .text).notNull()
                t.column("subject", .text).indexed()
                t.column("status", .text)
                t.column("due", .datetime).indexed()
                t.column("created", .datetime).indexed()
                t.column("modified", .double).notNull()
                t.column("folder", .text).notNull()
            }
            try db.create(virtualTable: "note_ft", using: FTS5()) { t in
                t.synchronize(withTable: "note")
                t.tokenizer = .porter(wrapping: .unicode61())
                t.column("title")
                t.column("body")
            }
            try db.create(table: "chunk") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("notePath", .text).notNull().indexed().references("note", onDelete: .cascade)
                t.column("idx", .integer).notNull()
                t.column("text", .text).notNull()
                t.column("vector", .blob)
            }
        }

        m.registerMigration("v1-app") { db in
            try db.create(table: "xpEvent") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("date", .datetime).notNull().indexed()
                t.column("stat", .text).notNull()
                t.column("amount", .integer).notNull()
                t.column("reason", .text).notNull()
            }
            try db.create(table: "chapter") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("start", .datetime).notNull()
                t.column("end", .datetime).notNull()
                t.column("closed", .boolean).notNull().defaults(to: false)
            }
            try db.create(table: "subject") { t in
                t.primaryKey("code", .text)
                t.column("name", .text).notNull()
                t.column("chapterID", .integer).references("chapter", onDelete: .setNull)
                t.column("lecturer", .text)
                t.column("matchText", .text)          // how calendar events are recognised
                t.column("minAttendance", .double).notNull().defaults(to: 0.8)
                t.column("targetGrade", .text)
                t.column("archived", .boolean).notNull().defaults(to: false)
            }
            try db.create(table: "attendance") { t in
                t.primaryKey("eventKey", .text)
                t.column("subjectCode", .text).notNull().indexed().references("subject", onDelete: .cascade)
                t.column("title", .text).notNull()
                t.column("start", .datetime).notNull()
                t.column("attended", .boolean).notNull()
                t.column("confirmed", .boolean).notNull().defaults(to: false)
            }
            try db.create(table: "assessment") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("subjectCode", .text).notNull().indexed().references("subject", onDelete: .cascade)
                t.column("name", .text).notNull()
                t.column("weight", .double).notNull()
                t.column("score", .double)
                t.column("maxScore", .double).notNull().defaults(to: 100)
                t.column("isFinal", .boolean).notNull().defaults(to: false)
            }
            try db.create(table: "flashcard") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("subjectCode", .text).indexed()
                t.column("notePath", .text)
                t.column("front", .text).notNull()
                t.column("back", .text).notNull()
                t.column("due", .datetime).notNull().indexed()
                t.column("interval", .double).notNull().defaults(to: 0)
                t.column("ease", .double).notNull().defaults(to: 2.5)
                t.column("reps", .integer).notNull().defaults(to: 0)
            }
            try db.create(table: "healthDay") { t in
                t.primaryKey("day", .text)               // yyyy-MM-dd (Malaysia time)
                t.column("steps", .integer)
                t.column("activeEnergy", .double)
                t.column("sleepHours", .double)
                t.column("restingHR", .double)
                t.column("weightKg", .double)
            }
            try db.create(table: "workout") { t in
                t.primaryKey("uuid", .text)
                t.column("kind", .text).notNull()
                t.column("start", .datetime).notNull().indexed()
                t.column("minutes", .double).notNull()
                t.column("distanceKm", .double)
                t.column("energy", .double)
                t.column("source", .text)
                t.column("xpAwarded", .boolean).notNull().defaults(to: false)
            }
            try db.create(table: "place") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("area", .text)
                t.column("cuisine", .text)
                t.column("price", .integer).notNull().defaults(to: 2)   // 1-4
                t.column("likedBy", .text)
                t.column("lastVisited", .datetime)
                t.column("visits", .integer).notNull().defaults(to: 0)
                t.column("notes", .text)
                t.column("path", .text)
                t.column("latitude", .double)
                t.column("longitude", .double)
            }
            try db.create(table: "spend") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("date", .datetime).notNull().indexed()
                t.column("amount", .double).notNull()
                t.column("category", .text).notNull()
                t.column("label", .text).notNull()
            }
            try db.create(table: "focusSession") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("start", .datetime).notNull()
                t.column("minutes", .double).notNull()
                t.column("kind", .text).notNull()
                t.column("subjectCode", .text)
            }
            try db.create(table: "gameScore") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("game", .text).notNull().indexed()
                t.column("date", .datetime).notNull()
                t.column("score", .integer).notNull()
            }
            try db.create(table: "insightState") { t in
                t.primaryKey("id", .text)
                t.column("pinned", .boolean).notNull().defaults(to: false)
                t.column("dismissed", .boolean).notNull().defaults(to: false)
            }
        }
        m.registerMigration("v2-train") { db in
            try db.create(table: "customExercise") { t in
                t.primaryKey("id", .text)
                t.column("json", .blob).notNull()
            }
            try db.create(table: "routine") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("program", .text)
                t.column("position", .integer).notNull().defaults(to: 0)
                t.column("items", .blob).notNull()          // JSON [RoutineItem]
            }
            try db.create(table: "gymSession") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("start", .datetime).notNull().indexed()
                t.column("end", .datetime)
                t.column("routineID", .integer)
                t.column("volume", .double).notNull().defaults(to: 0)
                t.column("source", .text).notNull().defaults(to: "ninth")
                t.column("healthSaved", .boolean).notNull().defaults(to: false)
            }
            try db.create(table: "gymSet") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("sessionID", .integer).notNull().indexed().references("gymSession", onDelete: .cascade)
                t.column("exerciseID", .text).notNull().indexed()
                t.column("idx", .integer).notNull()
                t.column("weight", .double).notNull()
                t.column("reps", .integer).notNull()
                t.column("seconds", .integer)
                t.column("isWarmup", .boolean).notNull().defaults(to: false)
                t.column("isPR", .boolean).notNull().defaults(to: false)
                t.column("at", .datetime).notNull()
            }
            try db.create(table: "run") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("start", .datetime).notNull().indexed()
                t.column("seconds", .double).notNull()
                t.column("meters", .double).notNull()
                t.column("elevationGain", .double).notNull().defaults(to: 0)
                t.column("route", .blob)                    // JSON [RunPoint]
                t.column("splits", .blob)                   // JSON [Double]
                t.column("healthSaved", .boolean).notNull().defaults(to: false)
            }
        }
        return m
    }
}

struct RoutineRecord: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "routine"
    var id: Int64?
    var name: String
    var program: String?
    var position: Int = 0
    var items: Data
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
    var decoded: [RoutineItem] { (try? JSONDecoder().decode([RoutineItem].self, from: items)) ?? [] }
}

struct GymSession: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "gymSession"
    var id: Int64?
    var name: String
    var start: Date
    var end: Date?
    var routineID: Int64?
    var volume: Double = 0
    var source: String = "ninth"
    var healthSaved: Bool = false
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct GymSet: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "gymSet"
    var id: Int64?
    var sessionID: Int64
    var exerciseID: String
    var idx: Int
    var weight: Double
    var reps: Int
    var seconds: Int?
    var isWarmup: Bool = false
    var isPR: Bool = false
    var at: Date
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct RunRecord: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "run"
    var id: Int64?
    var start: Date
    var seconds: Double
    var meters: Double
    var elevationGain: Double = 0
    var route: Data?
    var splits: Data?
    var healthSaved: Bool = false
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
    var points: [TrainMath.RunPoint] { route.flatMap { try? JSONDecoder().decode([TrainMath.RunPoint].self, from: $0) } ?? [] }
    var splitTimes: [Double] { splits.flatMap { try? JSONDecoder().decode([Double].self, from: $0) } ?? [] }
    var paceSecondsPerKm: Double { meters > 0 ? seconds / (meters / 1000) : 0 }
}

// MARK: - Records

struct NoteRecord: Codable, FetchableRecord, PersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "note"
    var path: String
    var ninthID: String?
    var type: String?
    var title: String
    var body: String
    var subject: String?
    var status: String?
    var due: Date?
    var created: Date?
    var modified: Double
    var folder: String
    var id: String { path }
}

struct ChunkRecord: Codable, FetchableRecord, MutablePersistableRecord, Sendable {
    static let databaseTableName = "chunk"
    var id: Int64?
    var notePath: String
    var idx: Int
    var text: String
    var vector: Data?
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct XPEvent: Codable, FetchableRecord, MutablePersistableRecord, Sendable {
    static let databaseTableName = "xpEvent"
    var id: Int64?
    var date: Date
    var stat: String
    var amount: Int
    var reason: String
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct Chapter: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "chapter"
    var id: Int64?
    var name: String
    var start: Date
    var end: Date
    var closed: Bool = false
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct Subject: Codable, FetchableRecord, PersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "subject"
    var code: String
    var name: String
    var chapterID: Int64?
    var lecturer: String?
    var matchText: String?
    var minAttendance: Double = 0.8
    var targetGrade: String?
    var archived: Bool = false
    var id: String { code }
}

struct AttendanceRecord: Codable, FetchableRecord, PersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "attendance"
    var eventKey: String
    var subjectCode: String
    var title: String
    var start: Date
    var attended: Bool
    var confirmed: Bool = false
    var id: String { eventKey }
}

struct Assessment: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "assessment"
    var id: Int64?
    var subjectCode: String
    var name: String
    var weight: Double
    var score: Double?
    var maxScore: Double = 100
    var isFinal: Bool = false
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct Flashcard: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "flashcard"
    var id: Int64?
    var subjectCode: String?
    var notePath: String?
    var front: String
    var back: String
    var due: Date
    var interval: Double = 0
    var ease: Double = 2.5
    var reps: Int = 0
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct HealthDay: Codable, FetchableRecord, PersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "healthDay"
    var day: String
    var steps: Int?
    var activeEnergy: Double?
    var sleepHours: Double?
    var restingHR: Double?
    var weightKg: Double?
    var id: String { day }
}

struct WorkoutRecord: Codable, FetchableRecord, PersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "workout"
    var uuid: String
    var kind: String
    var start: Date
    var minutes: Double
    var distanceKm: Double?
    var energy: Double?
    var source: String?
    var xpAwarded: Bool = false
    var id: String { uuid }
}

struct Place: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "place"
    var id: Int64?
    var name: String
    var area: String?
    var cuisine: String?
    var price: Int = 2
    var likedBy: String?
    var lastVisited: Date?
    var visits: Int = 0
    var notes: String?
    var path: String?
    var latitude: Double?
    var longitude: Double?
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct Spend: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "spend"
    var id: Int64?
    var date: Date
    var amount: Double
    var category: String
    var label: String
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct FocusSession: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "focusSession"
    var id: Int64?
    var start: Date
    var minutes: Double
    var kind: String
    var subjectCode: String?
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct GameScore: Codable, FetchableRecord, MutablePersistableRecord, Sendable, Identifiable, Hashable {
    static let databaseTableName = "gameScore"
    var id: Int64?
    var game: String
    var date: Date
    var score: Int
    mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

struct InsightState: Codable, FetchableRecord, PersistableRecord, Sendable {
    static let databaseTableName = "insightState"
    var id: String
    var pinned: Bool
    var dismissed: Bool
}
