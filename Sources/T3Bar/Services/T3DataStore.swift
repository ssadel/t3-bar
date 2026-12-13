import AppKit
import Foundation
import SQLite3

/// Lean, read-only local data reader for T3 Code's userdata directory (`~/.t3/userdata`).
/// Opens `statev2.sqlite` strictly read-only with a short busy timeout so it never blocks T3 Code.
struct T3DataStore: Sendable {
    let userdataURL: URL

    static let defaultUserdataURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".t3/userdata", isDirectory: true)
    }()

    static let t3BundleIdentifiers: [String] = [
        "com.t3tools.t3code",
        "com.t3tools.t3code.nightly",
        "com.t3tools.t3code.dev"
    ]

    init(userdataURL: URL = T3DataStore.defaultUserdataURL) {
        self.userdataURL = userdataURL
    }

    var databaseURL: URL {
        userdataURL.appendingPathComponent("statev2.sqlite")
    }

    var walURL: URL {
        userdataURL.appendingPathComponent("statev2.sqlite-wal")
    }

    var runtimeURL: URL {
        userdataURL.appendingPathComponent("server-runtime.json")
    }

    var environmentIdURL: URL {
        userdataURL.appendingPathComponent("environment-id")
    }

    private static let formatterLock = NSLock()
    private static let fractionalISOFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let standardISOFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Cheap metadata fingerprint (`stat` only, no SQLite open) used to skip redundant reads.
    func dataFingerprint() -> String {
        let fm = FileManager.default
        let parts = [databaseURL, walURL, runtimeURL].map { url -> String in
            guard let attrs = try? fm.attributesOfItem(atPath: url.path) else { return "-" }
            let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0
            let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            return "\(size):\(Int64(mtime * 1000))"
        }
        return parts.joined(separator: "|")
    }

    func checkRunningQuick() -> Bool {
        checkT3Running(runtime: readServerRuntime())
    }

    func loadSnapshot(maxThreads: Int = 24) -> T3Snapshot {
        let envId = readEnvironmentId()
        let runtime = readServerRuntime()
        let isRunning = checkT3Running(runtime: runtime)
        let threads = readThreads(limit: maxThreads)
        return T3Snapshot(
            isRunning: isRunning,
            environmentId: envId,
            runtime: runtime,
            threads: threads
        )
    }

    private func readEnvironmentId() -> String? {
        guard let raw = try? String(contentsOf: environmentIdURL, encoding: .utf8) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func readServerRuntime() -> ServerRuntimeInfo? {
        guard let data = try? Data(contentsOf: runtimeURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let pid = (json["pid"] as? NSNumber)?.int32Value
        let port = (json["port"] as? NSNumber)?.intValue
        let version = json["serverVersion"] as? String
        let startedAt = (json["startedAt"] as? String).flatMap(Self.parseISO8601)
        return ServerRuntimeInfo(pid: pid, port: port, serverVersion: version, startedAt: startedAt)
    }

    private func checkT3Running(runtime: ServerRuntimeInfo?) -> Bool {
        for bundleId in Self.t3BundleIdentifiers {
            if !NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).isEmpty {
                return true
            }
        }
        if let pid = runtime?.pid, pid > 0 {
            if kill(pid, 0) == 0 || errno == EPERM {
                return true
            }
        }
        return false
    }

    private func readThreads(limit: Int) -> [ThreadItem] {
        let dbPath = databaseURL.path
        guard FileManager.default.fileExists(atPath: dbPath) else {
            return []
        }

        var db: OpaquePointer?
        let uri = "file:\(dbPath)?mode=ro"
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(uri, &db, flags, nil) == SQLITE_OK, let db else {
            if let db { sqlite3_close(db) }
            return []
        }
        defer { sqlite3_close(db) }

        sqlite3_busy_timeout(db, 250)
        sqlite3_exec(db, "PRAGMA cache_size = -1024; PRAGMA mmap_size = 0;", nil, nil, nil)

        let sql = """
        SELECT
            t.thread_id,
            t.title,
            p.title AS project_title,
            t.updated_at,
            json_extract(t.payload_json, '$.modelSelection.model') AS model_name,
            json_extract(t.payload_json, '$.lastVisitedAt') AS last_visited_at,
            json_extract(t.payload_json, '$.settledAt') AS settled_at,
            (
                SELECT r.status
                FROM orchestration_v2_projection_runs r
                WHERE r.thread_id = t.thread_id
                ORDER BY r.ordinal DESC
                LIMIT 1
            ) AS latest_run_status,
            (
                SELECT r.requested_at
                FROM orchestration_v2_projection_runs r
                WHERE r.thread_id = t.thread_id
                ORDER BY r.ordinal DESC
                LIMIT 1
            ) AS latest_run_started_at,
            (
                SELECT r.completed_at
                FROM orchestration_v2_projection_runs r
                WHERE r.thread_id = t.thread_id
                ORDER BY r.ordinal DESC
                LIMIT 1
            ) AS latest_run_completed_at,
            (
                SELECT COUNT(*)
                FROM orchestration_v2_projection_runtime_requests rq
                WHERE rq.thread_id = t.thread_id AND rq.resolved_at IS NULL
            ) AS pending_req_count,
            (
                SELECT rq.kind
                FROM orchestration_v2_projection_runtime_requests rq
                WHERE rq.thread_id = t.thread_id AND rq.resolved_at IS NULL
                ORDER BY rq.created_at DESC
                LIMIT 1
            ) AS pending_req_kind
        FROM orchestration_v2_projection_threads t
        LEFT JOIN projection_projects p ON p.project_id = t.project_id
        WHERE t.deleted_at IS NULL
          AND t.archived_at IS NULL
          AND json_extract(t.payload_json, '$.lineage.parentThreadId') IS NULL
        ORDER BY
            CASE
                WHEN (SELECT COUNT(*) FROM orchestration_v2_projection_runtime_requests rq WHERE rq.thread_id = t.thread_id AND rq.resolved_at IS NULL) > 0 THEN 0
                WHEN (SELECT r.status FROM orchestration_v2_projection_runs r WHERE r.thread_id = t.thread_id ORDER BY r.ordinal DESC LIMIT 1) = 'running' THEN 1
                ELSE 2
            END ASC,
            t.updated_at DESC
        LIMIT ?;
        """

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return []
        }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int(stmt, 1, Int32(limit))

        var items: [ThreadItem] = []
        items.reserveCapacity(min(limit, 24))

        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = Self.columnText(stmt, 0) else { continue }
            let rawTitle = Self.columnText(stmt, 1)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = (rawTitle?.isEmpty == false) ? rawTitle! : "Untitled thread"
            let projectTitle = Self.columnText(stmt, 2)
            let updatedAt = Self.columnText(stmt, 3).flatMap(Self.parseISO8601) ?? Date()
            let modelName = Self.columnText(stmt, 4)
            let lastVisitedAt = Self.columnText(stmt, 5).flatMap(Self.parseISO8601)
            let settledAt = Self.columnText(stmt, 6).flatMap(Self.parseISO8601)
            let runStatus = Self.columnText(stmt, 7)
            let startedAt = Self.columnText(stmt, 8).flatMap(Self.parseISO8601)
            let completedAt = Self.columnText(stmt, 9).flatMap(Self.parseISO8601)
            let pendingCount = Int(sqlite3_column_int(stmt, 10))
            let pendingKind = Self.columnText(stmt, 11)

            // Skip threads that have never run anything yet and aren't waiting on input
            if runStatus == nil && pendingCount == 0 {
                continue
            }

            let status: ThreadStatus
            if pendingCount > 0 {
                status = .needsInput
            } else if runStatus == "running" {
                status = .working
            } else if runStatus == "failed" {
                status = .failed
            } else {
                status = .done
            }

            let isUnread: Bool
            if status == .needsInput {
                isUnread = true
            } else if status == .done || status == .failed {
                if settledAt != nil {
                    isUnread = false
                } else if let completedAt {
                    if let lastVisitedAt {
                        // Allow 1-second grace for simultaneous visit/complete writes
                        isUnread = completedAt.timeIntervalSince(lastVisitedAt) > 1.0
                    } else {
                        isUnread = true
                    }
                } else {
                    isUnread = false
                }
            } else {
                isUnread = false
            }

            items.append(
                ThreadItem(
                    id: id,
                    title: title,
                    projectTitle: projectTitle,
                    modelName: modelName,
                    status: status,
                    isUnread: isUnread,
                    pendingRequestCount: pendingCount,
                    pendingRequestKind: pendingKind,
                    startedAt: startedAt,
                    completedAt: completedAt,
                    updatedAt: updatedAt
                )
            )
        }

        return items
    }

    private static func columnText(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let cStr = sqlite3_column_text(stmt, index) else {
            return nil
        }
        return String(cString: cStr)
    }

    static func parseISO8601(_ string: String) -> Date? {
        formatterLock.lock()
        defer { formatterLock.unlock() }
        if let date = fractionalISOFormatter.date(from: string) {
            return date
        }
        return standardISOFormatter.date(from: string)
    }
}
