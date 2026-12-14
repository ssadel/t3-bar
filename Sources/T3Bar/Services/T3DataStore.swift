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

        // 1. Read active subagents (both app-owned delegated tasks and provider-native subagents)
        let subagentsByParent = readActiveSubagents(db: db)

        // 2. Read sidebar-visible top-level threads: actively working/needs-input OR unsettled
        let sql = """
        SELECT
            t.thread_id,
            t.title,
            p.title AS project_title,
            t.updated_at,
            json_extract(t.payload_json, '$.modelSelection.model') AS model_name,
            json_extract(t.payload_json, '$.lastVisitedAt') AS last_visited_at,
            json_extract(t.payload_json, '$.settledAt') AS settled_at,
            json_extract(t.payload_json, '$.snoozedUntil') AS snoozed_until,
            json_extract(t.payload_json, '$.group.id') AS group_id,
            json_extract(t.payload_json, '$.group.name') AS group_name,
            (
                SELECT r.requested_at
                FROM orchestration_v2_projection_runs r
                WHERE r.thread_id = t.thread_id AND r.status = 'running'
                ORDER BY r.ordinal DESC
                LIMIT 1
            ) AS active_run_started_at,
            (
                SELECT r.status
                FROM orchestration_v2_projection_runs r
                WHERE r.thread_id = t.thread_id
                  AND r.status NOT IN ('cancelled', 'queued', 'rolled_back')
                ORDER BY r.ordinal DESC
                LIMIT 1
            ) AS latest_run_status,
            (
                SELECT r.requested_at
                FROM orchestration_v2_projection_runs r
                WHERE r.thread_id = t.thread_id
                  AND r.status NOT IN ('cancelled', 'queued', 'rolled_back')
                ORDER BY r.ordinal DESC
                LIMIT 1
            ) AS latest_run_started_at,
            (
                SELECT r.completed_at
                FROM orchestration_v2_projection_runs r
                WHERE r.thread_id = t.thread_id
                  AND r.status NOT IN ('cancelled', 'queued', 'rolled_back')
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
          AND (
              json_extract(t.payload_json, '$.settledAt') IS NULL
              OR EXISTS (SELECT 1 FROM orchestration_v2_projection_runs r WHERE r.thread_id = t.thread_id AND r.status = 'running')
              OR EXISTS (SELECT 1 FROM orchestration_v2_projection_subagents s WHERE s.thread_id = t.thread_id AND s.status IN ('running', 'starting', 'in_progress'))
              OR EXISTS (SELECT 1 FROM orchestration_v2_projection_runtime_requests rq WHERE rq.thread_id = t.thread_id AND rq.resolved_at IS NULL)
          )
        ORDER BY t.updated_at DESC
        LIMIT ?;
        """

        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return []
        }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_int(stmt, 1, Int32(limit))

        let now = Date()
        var items: [ThreadItem] = []
        items.reserveCapacity(min(limit, 24))

        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let id = Self.columnText(stmt, 0) else { continue }
            let rawTitle = Self.columnText(stmt, 1)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let title = (rawTitle?.isEmpty == false) ? rawTitle! : "Untitled thread"
            let projectTitle = Self.columnText(stmt, 2)
            let updatedAt = Self.columnText(stmt, 3).flatMap(Self.parseISO8601) ?? now
            let modelName = Self.columnText(stmt, 4)
            let lastVisitedAt = Self.columnText(stmt, 5).flatMap(Self.parseISO8601)
            let settledAt = Self.columnText(stmt, 6).flatMap(Self.parseISO8601)
            let snoozedUntil = Self.columnText(stmt, 7).flatMap(Self.parseISO8601)
            let groupId = Self.columnText(stmt, 8)
            let rawGroupName = Self.columnText(stmt, 9)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let groupName = (rawGroupName?.isEmpty == false) ? rawGroupName : nil
            let activeRunStartedAt = Self.columnText(stmt, 10).flatMap(Self.parseISO8601)
            let runStatus = Self.columnText(stmt, 11)
            let startedAt = activeRunStartedAt ?? Self.columnText(stmt, 12).flatMap(Self.parseISO8601)
            let completedAt = Self.columnText(stmt, 13).flatMap(Self.parseISO8601)
            let pendingCount = Int(sqlite3_column_int(stmt, 14))
            let pendingKind = Self.columnText(stmt, 15)
            let activeSubagents = subagentsByParent[id] ?? []

            let isParentRunActive = (activeRunStartedAt != nil) || (runStatus == "running")
            let anySubagentNeedsInput = activeSubagents.contains { $0.status == .needsInput }
            let anySubagentWorking = activeSubagents.contains { $0.status == .working }

            let status: ThreadStatus
            if pendingCount > 0 || anySubagentNeedsInput {
                status = .needsInput
            } else if isParentRunActive || anySubagentWorking {
                status = .working
            } else if runStatus == "failed" {
                status = .failed
            } else {
                status = .done
            }

            // Exclude snoozed threads unless they are currently working or waiting for input
            if let snoozedUntil, snoozedUntil > now, status != .working, status != .needsInput {
                continue
            }

            // Exclude settled threads unless they are currently working or waiting for input
            if settledAt != nil, status != .working, status != .needsInput {
                continue
            }

            let isUnread: Bool
            if status == .needsInput {
                isUnread = true
            } else if status == .done || status == .failed {
                if let completedAt {
                    if let lastVisitedAt {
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
                    groupId: groupId,
                    groupName: groupName,
                    modelName: modelName,
                    status: status,
                    isParentRunActive: isParentRunActive,
                    isUnread: isUnread,
                    pendingRequestCount: pendingCount + activeSubagents.filter { $0.status == .needsInput }.count,
                    pendingRequestKind: pendingKind,
                    startedAt: startedAt,
                    completedAt: completedAt,
                    updatedAt: updatedAt,
                    activeSubagents: activeSubagents
                )
            )
        }

        // Re-sort in Swift so needsInput (including via subagent) always precedes working, then recent
        items.sort { lhs, rhs in
            let lr = Self.sortRank(lhs.status)
            let rr = Self.sortRank(rhs.status)
            if lr != rr { return lr < rr }
            return lhs.updatedAt > rhs.updatedAt
        }

        return items
    }

    private func readActiveSubagents(db: OpaquePointer) -> [String: [SubagentItem]] {
        var result: [String: [SubagentItem]] = [:]
        var seenChildIds: Set<String> = []

        // A. Read active rows from orchestration_v2_projection_subagents
        let subSql = """
        SELECT
            s.subagent_id,
            s.thread_id,
            s.child_thread_id,
            s.status,
            s.started_at,
            s.updated_at,
            COALESCE(
                json_extract(s.payload_json, '$.title'),
                (SELECT ct.title FROM orchestration_v2_projection_threads ct WHERE ct.thread_id = s.child_thread_id LIMIT 1)
            ) AS title,
            COALESCE(
                json_extract(s.payload_json, '$.modelSelection.model'),
                json_extract(s.payload_json, '$.model'),
                (SELECT json_extract(ct.payload_json, '$.modelSelection.model') FROM orchestration_v2_projection_threads ct WHERE ct.thread_id = s.child_thread_id LIMIT 1)
            ) AS model_name,
            CASE
                WHEN s.child_thread_id IS NOT NULL THEN (
                    SELECT COUNT(*)
                    FROM orchestration_v2_projection_runtime_requests rq
                    WHERE rq.thread_id = s.child_thread_id AND rq.resolved_at IS NULL
                )
                ELSE 0
            END AS pending_req_count,
            CASE
                WHEN s.child_thread_id IS NOT NULL THEN (
                    SELECT rq.kind
                    FROM orchestration_v2_projection_runtime_requests rq
                    WHERE rq.thread_id = s.child_thread_id AND rq.resolved_at IS NULL
                    ORDER BY rq.created_at DESC
                    LIMIT 1
                )
                ELSE NULL
            END AS pending_req_kind
        FROM orchestration_v2_projection_subagents s
        WHERE s.status IN ('running', 'starting', 'in_progress')
           OR (
               s.child_thread_id IS NOT NULL
               AND (SELECT COUNT(*) FROM orchestration_v2_projection_runtime_requests rq WHERE rq.thread_id = s.child_thread_id AND rq.resolved_at IS NULL) > 0
           )
        ORDER BY s.started_at ASC;
        """

        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, subSql, -1, &stmt, nil) == SQLITE_OK, let stmt {
            defer { sqlite3_finalize(stmt) }
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = Self.columnText(stmt, 0),
                      let parentId = Self.columnText(stmt, 1) else { continue }
                let childThreadId = Self.columnText(stmt, 2)
                let startedAt = Self.columnText(stmt, 4).flatMap(Self.parseISO8601)
                let updatedAt = Self.columnText(stmt, 5).flatMap(Self.parseISO8601) ?? Date()
                let rawTitle = Self.columnText(stmt, 6)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let title = (rawTitle?.isEmpty == false) ? rawTitle! : "Subagent"
                let modelName = Self.columnText(stmt, 7)
                let pendingCount = Int(sqlite3_column_int(stmt, 8))
                let pendingKind = Self.columnText(stmt, 9)

                let status: ThreadStatus = pendingCount > 0 ? .needsInput : .working
                if let childThreadId {
                    seenChildIds.insert(childThreadId)
                }
                result[parentId, default: []].append(
                    SubagentItem(
                        id: id,
                        parentThreadId: parentId,
                        childThreadId: childThreadId,
                        title: title,
                        modelName: modelName,
                        status: status,
                        pendingRequestKind: pendingKind,
                        startedAt: startedAt,
                        updatedAt: updatedAt
                    )
                )
            }
        }

        // B. Catch any running child threads in orchestration_v2_projection_runs not yet reflected in subagents table
        let childRunSql = """
        SELECT
            t.thread_id,
            json_extract(t.payload_json, '$.lineage.parentThreadId') AS parent_id,
            t.title,
            json_extract(t.payload_json, '$.modelSelection.model') AS model_name,
            r.requested_at,
            t.updated_at,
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
        FROM orchestration_v2_projection_runs r
        JOIN orchestration_v2_projection_threads t ON t.thread_id = r.thread_id
        WHERE r.status = 'running'
          AND t.deleted_at IS NULL
          AND t.archived_at IS NULL
          AND json_extract(t.payload_json, '$.lineage.parentThreadId') IS NOT NULL;
        """

        var childStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, childRunSql, -1, &childStmt, nil) == SQLITE_OK, let childStmt {
            defer { sqlite3_finalize(childStmt) }
            while sqlite3_step(childStmt) == SQLITE_ROW {
                guard let childId = Self.columnText(childStmt, 0),
                      !seenChildIds.contains(childId),
                      let parentId = Self.columnText(childStmt, 1) else { continue }
                let rawTitle = Self.columnText(childStmt, 2)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let title = (rawTitle?.isEmpty == false) ? rawTitle! : "Subagent"
                let modelName = Self.columnText(childStmt, 3)
                let startedAt = Self.columnText(childStmt, 4).flatMap(Self.parseISO8601)
                let updatedAt = Self.columnText(childStmt, 5).flatMap(Self.parseISO8601) ?? Date()
                let pendingCount = Int(sqlite3_column_int(childStmt, 6))
                let pendingKind = Self.columnText(childStmt, 7)

                seenChildIds.insert(childId)
                result[parentId, default: []].append(
                    SubagentItem(
                        id: childId,
                        parentThreadId: parentId,
                        childThreadId: childId,
                        title: title,
                        modelName: modelName,
                        status: pendingCount > 0 ? .needsInput : .working,
                        pendingRequestKind: pendingKind,
                        startedAt: startedAt,
                        updatedAt: updatedAt
                    )
                )
            }
        }

        return result
    }

    private static func sortRank(_ status: ThreadStatus) -> Int {
        switch status {
        case .needsInput: 0
        case .working: 1
        case .failed, .done: 2
        }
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
