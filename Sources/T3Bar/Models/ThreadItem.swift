import Foundation

enum ThreadStatus: String, Sendable, Equatable, Hashable {
    case needsInput
    case working
    case done
    case failed
}

struct ThreadItem: Identifiable, Sendable, Equatable {
    let id: String
    let title: String
    let projectTitle: String?
    let modelName: String?
    let status: ThreadStatus
    let isUnread: Bool
    let pendingRequestCount: Int
    let pendingRequestKind: String?
    let startedAt: Date?
    let completedAt: Date?
    let updatedAt: Date

    var displayProject: String {
        guard let projectTitle, !projectTitle.isEmpty, projectTitle != "No project" else {
            return "Scratch"
        }
        return projectTitle
    }

    var shortModelLabel: String? {
        guard let raw = modelName?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let lower = raw.lowercased()
        if lower.contains("opus") { return "Opus" }
        if lower.contains("sonnet") { return "Sonnet" }
        if lower.contains("haiku") { return "Haiku" }
        if lower.contains("fable") { return "Fable" }
        if lower.contains("codex") { return "Codex" }
        if lower.contains("astra") { return "Astra" }
        if lower.contains("gemini") { return "Gemini" }
        if lower.contains("gpt") { return "GPT" }
        return raw.split(separator: "-").first.map { String($0).capitalized } ?? raw
    }

    var attentionHint: String? {
        guard status == .needsInput else { return nil }
        switch pendingRequestKind {
        case "approval", "command_approval", "tool_approval":
            return "Approval needed"
        case "user_input", "question":
            return "Waiting for input"
        default:
            return "Needs input"
        }
    }

    func elapsedText(referenceDate: Date = Date()) -> String {
        let base = startedAt ?? updatedAt
        let seconds = max(0, Int(referenceDate.timeIntervalSince(base)))
        if seconds < 60 {
            return "\(seconds)s"
        }
        let minutes = seconds / 60
        let rem = seconds % 60
        if minutes < 60 {
            return String(format: "%dm %02ds", minutes, rem)
        }
        let hours = minutes / 60
        let remMin = minutes % 60
        return "\(hours)h \(remMin)m"
    }

    func relativeTimeText(referenceDate: Date = Date()) -> String {
        let base = completedAt ?? updatedAt
        let seconds = max(0, Int(referenceDate.timeIntervalSince(base)))
        if seconds < 45 { return "now" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h" }
        let days = hours / 24
        return "\(days)d"
    }
}

enum AggregateState: Equatable, Sendable {
    case offline
    case needsInput(count: Int)
    case working(count: Int)
    case doneUnread(count: Int)
    case idle

    var count: Int {
        switch self {
        case .needsInput(let n), .working(let n), .doneUnread(let n):
            return n
        case .offline, .idle:
            return 0
        }
    }

    var badgeLabel: String {
        switch self {
        case .offline:
            return "Offline"
        case .needsInput(let n):
            return n == 1 ? "1 needs input" : "\(n) need input"
        case .working(let n):
            return "\(n) working"
        case .doneUnread(let n):
            return "\(n) finished"
        case .idle:
            return "Idle"
        }
    }
}

enum ThreadFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case active = "Active"
    case done = "Done"

    var id: String { rawValue }
}

enum MenuBarIconStyle: String, CaseIterable, Identifiable, Codable {
    case glyphAndCount
    case glyphAndDot

    var id: String { rawValue }

    var label: String {
        switch self {
        case .glyphAndCount: return "Glyph + Count"
        case .glyphAndDot: return "Glyph + Dot"
        }
    }
}

struct ServerRuntimeInfo: Sendable, Equatable {
    let pid: Int32?
    let port: Int?
    let serverVersion: String?
    let startedAt: Date?
}

struct T3Snapshot: Sendable, Equatable {
    let isRunning: Bool
    let environmentId: String?
    let runtime: ServerRuntimeInfo?
    let threads: [ThreadItem]

    static let emptyOffline = T3Snapshot(isRunning: false, environmentId: nil, runtime: nil, threads: [])
}

extension ThreadItem {
    static func previewWorking(now: Date = Date()) -> [ThreadItem] {
        [
            ThreadItem(
                id: "thr-1",
                title: "Refactor Stripe webhook retry queue",
                projectTitle: "billing-api",
                modelName: "claude-opus-5-5",
                status: .working,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-104),
                completedAt: nil,
                updatedAt: now.addingTimeInterval(-2)
            ),
            ThreadItem(
                id: "thr-2",
                title: "Fix Safari sticky header flicker",
                projectTitle: "web-app",
                modelName: "gpt-6.3-codex",
                status: .working,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-26),
                completedAt: nil,
                updatedAt: now.addingTimeInterval(-1)
            ),
            ThreadItem(
                id: "thr-3",
                title: "Add rate-limit tests for auth middleware",
                projectTitle: "billing-api",
                modelName: "gemini-4-neon",
                status: .done,
                isUnread: true,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-420),
                completedAt: now.addingTimeInterval(-240),
                updatedAt: now.addingTimeInterval(-240)
            ),
            ThreadItem(
                id: "thr-4",
                title: "Update Prisma migration script",
                projectTitle: "core-db",
                modelName: "claude-opus-5-5",
                status: .done,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-2100),
                completedAt: now.addingTimeInterval(-1680),
                updatedAt: now.addingTimeInterval(-1680)
            )
        ]
    }

    static func previewNeedsInput(now: Date = Date()) -> [ThreadItem] {
        [
            ThreadItem(
                id: "thr-5",
                title: "Deploy staging migration & verify logs",
                projectTitle: "core-db",
                modelName: "claude-opus-5-5",
                status: .needsInput,
                isUnread: true,
                pendingRequestCount: 1,
                pendingRequestKind: "approval",
                startedAt: now.addingTimeInterval(-68),
                completedAt: nil,
                updatedAt: now.addingTimeInterval(-4)
            ),
            ThreadItem(
                id: "thr-1",
                title: "Refactor Stripe webhook retry queue",
                projectTitle: "billing-api",
                modelName: "claude-opus-5-5",
                status: .working,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-148),
                completedAt: nil,
                updatedAt: now.addingTimeInterval(-2)
            ),
            ThreadItem(
                id: "thr-3",
                title: "Add rate-limit tests for auth middleware",
                projectTitle: "billing-api",
                modelName: "gemini-4-neon",
                status: .done,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-720),
                completedAt: now.addingTimeInterval(-540),
                updatedAt: now.addingTimeInterval(-540)
            )
        ]
    }

    static func previewDone(now: Date = Date()) -> [ThreadItem] {
        [
            ThreadItem(
                id: "thr-1",
                title: "Refactor Stripe webhook retry queue",
                projectTitle: "billing-api",
                modelName: "claude-opus-5-5",
                status: .done,
                isUnread: true,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-300),
                completedAt: now.addingTimeInterval(-65),
                updatedAt: now.addingTimeInterval(-65)
            ),
            ThreadItem(
                id: "thr-2",
                title: "Fix Safari sticky header flicker",
                projectTitle: "web-app",
                modelName: "gpt-6.3-codex",
                status: .done,
                isUnread: true,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-600),
                completedAt: now.addingTimeInterval(-360),
                updatedAt: now.addingTimeInterval(-360)
            ),
            ThreadItem(
                id: "thr-4",
                title: "Update Prisma migration script",
                projectTitle: "core-db",
                modelName: "claude-opus-5-5",
                status: .done,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-2400),
                completedAt: now.addingTimeInterval(-2040),
                updatedAt: now.addingTimeInterval(-2040)
            )
        ]
    }

    static func previewIdle(now: Date = Date()) -> [ThreadItem] {
        [
            ThreadItem(
                id: "thr-1",
                title: "Refactor Stripe webhook retry queue",
                projectTitle: "billing-api",
                modelName: "claude-opus-5-5",
                status: .done,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-1300),
                completedAt: now.addingTimeInterval(-1080),
                updatedAt: now.addingTimeInterval(-1080)
            ),
            ThreadItem(
                id: "thr-4",
                title: "Update Prisma migration script",
                projectTitle: "core-db",
                modelName: "claude-opus-5-5",
                status: .done,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-5400),
                completedAt: now.addingTimeInterval(-4900),
                updatedAt: now.addingTimeInterval(-4900)
            )
        ]
    }
}
