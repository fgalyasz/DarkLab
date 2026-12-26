import DarkLabCore
import Foundation
import SQLite3

public enum EditHistoryStoreError: Error, Equatable, Sendable {
    case openFailed
    case statementFailed
}

public final class EditHistoryStore: @unchecked Sendable {
    private var db: OpaquePointer?
    private let lock = NSLock()

    public static var defaultDatabaseURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DarkLab/edit-history.sqlite", isDirectory: false)
    }

    public init(databaseURL: URL? = nil) throws {
        let url = databaseURL ?? Self.defaultDatabaseURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else {
            throw EditHistoryStoreError.openFailed
        }
        self.db = handle
        sqlite3_exec(handle, "PRAGMA journal_mode=WAL;", nil, nil, nil)
        let ddl = """
        CREATE TABLE IF NOT EXISTS asset_edit_history (
            asset_id TEXT PRIMARY KEY,
            updated_at REAL NOT NULL,
            payload BLOB NOT NULL
        );
        """
        guard sqlite3_exec(handle, ddl, nil, nil, nil) == SQLITE_OK else {
            throw EditHistoryStoreError.statementFailed
        }
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    public func upsert(assetId: String, document: AssetEditDocument) throws {
        lock.lock()
        defer { lock.unlock() }
        let data = try RecipeCodec.encodeDocument(document)
        let sql = "INSERT OR REPLACE INTO asset_edit_history (asset_id, updated_at, payload) VALUES (?, ?, ?);"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw EditHistoryStoreError.statementFailed }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, assetId, -1, transient)
        sqlite3_bind_double(stmt, 2, document.updatedAt.timeIntervalSince1970)
        _ = data.withUnsafeBytes { raw in
            sqlite3_bind_blob(stmt, 3, raw.baseAddress, Int32(raw.count), transient)
        }
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw EditHistoryStoreError.statementFailed }
    }

    public func fetch(assetId: String) throws -> AssetEditDocument? {
        lock.lock()
        defer { lock.unlock() }
        let sql = "SELECT payload FROM asset_edit_history WHERE asset_id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw EditHistoryStoreError.statementFailed }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, assetId, -1, transient)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        guard let blob = sqlite3_column_blob(stmt, 0) else { return nil }
        let count = Int(sqlite3_column_bytes(stmt, 0))
        return try RecipeCodec.decodeDocument(Data(bytes: blob, count: count))
    }

    public func delete(assetId: String) throws {
        lock.lock()
        defer { lock.unlock() }
        let sql = "DELETE FROM asset_edit_history WHERE asset_id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw EditHistoryStoreError.statementFailed }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, assetId, -1, transient)
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw EditHistoryStoreError.statementFailed }
    }

    public func allAssetIds() throws -> [String] {
        lock.lock()
        defer { lock.unlock() }
        let sql = "SELECT asset_id FROM asset_edit_history ORDER BY updated_at DESC;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw EditHistoryStoreError.statementFailed }
        defer { sqlite3_finalize(stmt) }
        var ids: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let cStr = sqlite3_column_text(stmt, 0) {
                ids.append(String(cString: cStr))
            }
        }
        return ids
    }
}
