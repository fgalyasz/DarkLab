import Foundation
import SQLite3

public enum AnalysisCacheError: Error, Equatable, Sendable {
    case openFailed
    case statementFailed
}

public final class AnalysisCacheStore: @unchecked Sendable {
    private var db: OpaquePointer?
    private let lock = NSLock()

    public init(databaseURL: URL) throws {
        try FileManager.default.createDirectory(at: databaseURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        guard sqlite3_open(databaseURL.path, &handle) == SQLITE_OK, let handle else {
            throw AnalysisCacheError.openFailed
        }
        self.db = handle
        sqlite3_exec(handle, "PRAGMA journal_mode=WAL;", nil, nil, nil)
        let ddl = """
        CREATE TABLE IF NOT EXISTS photo_analysis (
            asset_id TEXT PRIMARY KEY,
            mod_timestamp REAL NOT NULL,
            payload BLOB NOT NULL
        );
        """
        guard sqlite3_exec(handle, ddl, nil, nil, nil) == SQLITE_OK else {
            throw AnalysisCacheError.statementFailed
        }
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    public func upsert(_ record: CachedPhotoAnalysis) throws {
        lock.lock()
        defer { lock.unlock() }
        let data = try JSONEncoder().encode(record)
        let sql = "INSERT OR REPLACE INTO photo_analysis (asset_id, mod_timestamp, payload) VALUES (?, ?, ?);"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw AnalysisCacheError.statementFailed }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, record.assetId, -1, transient)
        sqlite3_bind_double(stmt, 2, record.modificationTimestamp)
        _ = data.withUnsafeBytes { raw in
            sqlite3_bind_blob(stmt, 3, raw.baseAddress, Int32(raw.count), transient)
        }
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw AnalysisCacheError.statementFailed }
    }

    public func fetch(assetId: String, modificationTimestamp: TimeInterval) throws -> CachedPhotoAnalysis? {
        lock.lock()
        defer { lock.unlock() }
        let sql = "SELECT mod_timestamp, payload FROM photo_analysis WHERE asset_id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw AnalysisCacheError.statementFailed }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, assetId, -1, transient)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        let storedTs = sqlite3_column_double(stmt, 0)
        guard abs(storedTs - modificationTimestamp) < 0.001 else { return nil }
        guard let blob = sqlite3_column_blob(stmt, 1) else { return nil }
        let count = Int(sqlite3_column_bytes(stmt, 1))
        let data = Data(bytes: blob, count: count)
        return try JSONDecoder().decode(CachedPhotoAnalysis.self, from: data)
    }

    public func fetchAll() throws -> [CachedPhotoAnalysis] {
        lock.lock()
        defer { lock.unlock() }
        let sql = "SELECT payload FROM photo_analysis;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw AnalysisCacheError.statementFailed }
        defer { sqlite3_finalize(stmt) }
        var out: [CachedPhotoAnalysis] = []
        let decoder = JSONDecoder()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let blob = sqlite3_column_blob(stmt, 0) {
                let count = Int(sqlite3_column_bytes(stmt, 0))
                if let rec = try? decoder.decode(CachedPhotoAnalysis.self, from: Data(bytes: blob, count: count)) {
                    out.append(rec)
                }
            }
        }
        return out
    }

    public func purgeAll() throws {
        lock.lock()
        defer { lock.unlock() }
        guard sqlite3_exec(db, "DELETE FROM photo_analysis;", nil, nil, nil) == SQLITE_OK else {
            throw AnalysisCacheError.statementFailed
        }
    }
}
