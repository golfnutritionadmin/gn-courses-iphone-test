import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum LocalGolfDatabaseError: Error, LocalizedError {
    case open(String)
    case statement(String)
    case execution(String)
    case invalidPayload

    var errorDescription: String? {
        switch self {
        case .open(let message): "Lokale database kon niet worden geopend: \(message)"
        case .statement(let message): "Databasequery kon niet worden voorbereid: \(message)"
        case .execution(let message): "Databasebewerking mislukt: \(message)"
        case .invalidPayload: "Opgeslagen record bevat ongeldige gegevens."
        }
    }
}

/// Local-first SQLite store. The database is private to this app installation and never
/// requires a network connection or external service.
final class LocalGolfDatabase {
    private var handle: OpaquePointer?
    private let databaseURL: URL

    init(directoryURL: URL? = nil) throws {
        let shouldApplyFileProtection = directoryURL == nil
        let directory = directoryURL ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if shouldApplyFileProtection {
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUnlessOpen],
                ofItemAtPath: directory.path
            )
        }
        databaseURL = directory.appendingPathComponent("GNGolfBridge-v1.sqlite")

        let result = sqlite3_open_v2(
            databaseURL.path,
            &handle,
            SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
            nil
        )
        guard result == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "SQLite open failed"
            if let handle { sqlite3_close(handle) }
            self.handle = nil
            throw LocalGolfDatabaseError.open(message)
        }

        sqlite3_busy_timeout(handle, 5_000)
        let versionStatement = try prepare("PRAGMA user_version;")
        defer { sqlite3_finalize(versionStatement) }
        guard sqlite3_step(versionStatement) == SQLITE_ROW else { throw databaseError() }
        let existingSchemaVersion = sqlite3_column_int(versionStatement, 0)
        guard existingSchemaVersion <= 1 else {
            throw LocalGolfDatabaseError.execution("Database schema version \(existingSchemaVersion) is newer than this app.")
        }
        try execute("""
            PRAGMA journal_mode=WAL;
            PRAGMA synchronous=FULL;
            PRAGMA foreign_keys=ON;
            CREATE TABLE IF NOT EXISTS shots (
                id TEXT PRIMARY KEY NOT NULL,
                session_id TEXT,
                captured_at REAL NOT NULL,
                payload TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS shots_captured_at_idx ON shots(captured_at DESC);
            CREATE INDEX IF NOT EXISTS shots_session_id_idx ON shots(session_id);
            CREATE TABLE IF NOT EXISTS putts (
                id TEXT PRIMARY KEY NOT NULL,
                session_id TEXT,
                captured_at REAL NOT NULL,
                payload TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS putts_captured_at_idx ON putts(captured_at DESC);
            CREATE INDEX IF NOT EXISTS putts_session_id_idx ON putts(session_id);
            CREATE TABLE IF NOT EXISTS sessions (
                id TEXT PRIMARY KEY NOT NULL,
                started_at REAL NOT NULL,
                ended_at REAL,
                payload TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS sessions_started_at_idx ON sessions(started_at DESC);
            CREATE TABLE IF NOT EXISTS bridge_events (
                id TEXT PRIMARY KEY NOT NULL,
                source TEXT NOT NULL,
                event_type TEXT NOT NULL,
                received_at REAL NOT NULL,
                payload TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS bridge_events_received_at_idx ON bridge_events(received_at DESC);
            PRAGMA user_version=1;
            """)
        if shouldApplyFileProtection {
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUnlessOpen],
                ofItemAtPath: databaseURL.path
            )
        }
    }

    deinit {
        if let handle { sqlite3_close(handle) }
    }

    func loadShots(limit: Int = 500) throws -> [ShotRecord] {
        let safeLimit = max(1, min(limit, 500))
        let statement = try prepare("SELECT payload FROM shots ORDER BY captured_at DESC, rowid DESC LIMIT ?;")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(safeLimit))

        var records: [ShotRecord] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { throw databaseError() }
            guard let text = sqlite3_column_text(statement, 0) else { throw LocalGolfDatabaseError.invalidPayload }
            let data = Data(String(cString: text).utf8)
            records.append(try JSONDecoder().decode(ShotRecord.self, from: data))
        }
        return records
    }

    func loadPutts(limit: Int = 500) throws -> [PuttRecord] {
        let safeLimit = max(1, min(limit, 500))
        let statement = try prepare("SELECT payload FROM putts ORDER BY captured_at DESC, rowid DESC LIMIT ?;")
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(safeLimit))

        var records: [PuttRecord] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { throw databaseError() }
            guard let text = sqlite3_column_text(statement, 0) else { throw LocalGolfDatabaseError.invalidPayload }
            records.append(try JSONDecoder().decode(PuttRecord.self, from: Data(String(cString: text).utf8)))
        }
        return records
    }

    func loadSessions() throws -> [GolfSession] {
        let statement = try prepare("SELECT payload FROM sessions ORDER BY started_at DESC, rowid DESC;")
        defer { sqlite3_finalize(statement) }
        var records: [GolfSession] = []
        while true {
            let result = sqlite3_step(statement)
            if result == SQLITE_DONE { break }
            guard result == SQLITE_ROW else { throw databaseError() }
            guard let text = sqlite3_column_text(statement, 0) else { throw LocalGolfDatabaseError.invalidPayload }
            records.append(try JSONDecoder().decode(GolfSession.self, from: Data(String(cString: text).utf8)))
        }
        return records
    }

    func saveShots(_ shots: [ShotRecord]) throws {
        try transaction {
            for shot in shots { try insert(shot) }
            try pruneShots()
        }
    }

    /// Persists the shot and its session counter in one SQLite transaction.
    func recordShot(_ shot: ShotRecord, updatedSession: GolfSession?) throws {
        try transaction {
            try insert(shot)
            if let updatedSession { try insert(updatedSession) }
            try pruneShots()
        }
    }

    func recordPutt(_ putt: PuttRecord, updatedSession: GolfSession?) throws {
        try transaction {
            try insert(putt)
            if let updatedSession { try insert(updatedSession) }
            try prunePutts()
        }
    }

    func saveSessions(_ sessions: [GolfSession]) throws {
        try transaction {
            try run("DELETE FROM sessions;")
            for session in sessions { try insert(session) }
        }
    }

    private func insert(_ shot: ShotRecord) throws {
        let data = try JSONEncoder().encode(shot)
        guard let payload = String(data: data, encoding: .utf8) else { throw LocalGolfDatabaseError.invalidPayload }
        let statement = try prepare("""
            INSERT OR REPLACE INTO shots(id, session_id, captured_at, payload)
            VALUES(?, ?, ?, ?);
            """)
        defer { sqlite3_finalize(statement) }
        try bind(shot.id, to: 1, in: statement)
        if let sessionID = shot.sessionID { try bind(sessionID, to: 2, in: statement) }
        else { sqlite3_bind_null(statement, 2) }
        sqlite3_bind_double(statement, 3, shot.capturedAt.timeIntervalSince1970)
        try bind(payload, to: 4, in: statement)
        try stepDone(statement)
    }

    private func insert(_ putt: PuttRecord) throws {
        let data = try JSONEncoder().encode(putt)
        guard let payload = String(data: data, encoding: .utf8) else { throw LocalGolfDatabaseError.invalidPayload }
        let statement = try prepare("""
            INSERT OR REPLACE INTO putts(id, session_id, captured_at, payload)
            VALUES(?, ?, ?, ?);
            """)
        defer { sqlite3_finalize(statement) }
        try bind(putt.id, to: 1, in: statement)
        if let sessionID = putt.sessionID { try bind(sessionID, to: 2, in: statement) }
        else { sqlite3_bind_null(statement, 2) }
        sqlite3_bind_double(statement, 3, putt.receivedAt.timeIntervalSince1970)
        try bind(payload, to: 4, in: statement)
        try stepDone(statement)
    }

    private func insert(_ session: GolfSession) throws {
        let data = try JSONEncoder().encode(session)
        guard let payload = String(data: data, encoding: .utf8) else { throw LocalGolfDatabaseError.invalidPayload }
        let statement = try prepare("""
            INSERT OR REPLACE INTO sessions(id, started_at, ended_at, payload)
            VALUES(?, ?, ?, ?);
            """)
        defer { sqlite3_finalize(statement) }
        try bind(session.id, to: 1, in: statement)
        sqlite3_bind_double(statement, 2, session.startedAt.timeIntervalSince1970)
        if let endedAt = session.endedAt { sqlite3_bind_double(statement, 3, endedAt.timeIntervalSince1970) }
        else { sqlite3_bind_null(statement, 3) }
        try bind(payload, to: 4, in: statement)
        try stepDone(statement)
    }

    private func pruneShots() throws {
        try run("""
            DELETE FROM shots
            WHERE id NOT IN (
                SELECT id FROM shots ORDER BY captured_at DESC, rowid DESC LIMIT 500
            );
            """)
    }

    private func prunePutts() throws {
        try run("""
            DELETE FROM putts
            WHERE id NOT IN (
                SELECT id FROM putts ORDER BY captured_at DESC, rowid DESC LIMIT 500
            );
            """)
    }

    private func transaction(_ work: () throws -> Void) throws {
        try run("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try work()
            try run("COMMIT;")
        } catch {
            try? run("ROLLBACK;")
            throw error
        }
    }

    private func execute(_ sql: String) throws {
        guard let handle else { throw LocalGolfDatabaseError.open("Database is closed") }
        var errorMessage: UnsafeMutablePointer<CChar>?
        let result = sqlite3_exec(handle, sql, nil, nil, &errorMessage)
        guard result == SQLITE_OK else {
            let message = errorMessage.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(handle))
            sqlite3_free(errorMessage)
            throw LocalGolfDatabaseError.execution(message)
        }
    }

    private func run(_ sql: String) throws { try execute(sql) }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        guard let handle else { throw LocalGolfDatabaseError.open("Database is closed") }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw LocalGolfDatabaseError.statement(String(cString: sqlite3_errmsg(handle)))
        }
        return statement
    }

    private func bind(_ value: String, to index: Int32, in statement: OpaquePointer) throws {
        let result = value.withCString { pointer in
            sqlite3_bind_text(statement, index, pointer, -1, sqliteTransient)
        }
        guard result == SQLITE_OK else { throw databaseError() }
    }

    private func databaseError() -> LocalGolfDatabaseError {
        let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "SQLite operation failed"
        return .execution(message)
    }

    private func stepDone(_ statement: OpaquePointer) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "SQLite step failed"
            throw LocalGolfDatabaseError.execution(message)
        }
    }
}
