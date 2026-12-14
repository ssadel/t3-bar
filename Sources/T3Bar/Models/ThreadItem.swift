import Foundation

enum ThreadStatus: String, Sendable, Equatable, Hashable {
    case needsInput
    case working
    case done
    case failed
}

struct SubagentItem: Identifiable, Sendable, Equatable {
    let id: String
    let parentThreadId: String
    let childThreadId: String?
    let title: String
    let modelName: String?
    let status: ThreadStatus
    let pendingRequestKind: String?
    let startedAt: Date?
    let updatedAt: Date

    var shortModelLabel: String? {
        ThreadItem.formatShortModelLabel(modelName)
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
        ThreadItem.formatElapsed(since: startedAt ?? updatedAt, referenceDate: referenceDate)
    }
}

struct ThreadItem: Identifiable, Sendable, Equatable {
    let id: String
    let title: String
    let projectTitle: String?
    let groupId: String?
    let groupName: String?
    let modelName: String?
    let status: ThreadStatus
    let isParentRunActive: Bool
    let isUnread: Bool
    let pendingRequestCount: Int
    let pendingRequestKind: String?
    let startedAt: Date?
    let completedAt: Date?
    let updatedAt: Date
    let activeSubagents: [SubagentItem]

    init(
        id: String,
        title: String,
        projectTitle: String?,
        groupId: String? = nil,
        groupName: String? = nil,
        modelName: String?,
        status: ThreadStatus,
        isParentRunActive: Bool = false,
        isUnread: Bool,
        pendingRequestCount: Int,
        pendingRequestKind: String?,
        startedAt: Date?,
        completedAt: Date?,
        updatedAt: Date,
        activeSubagents: [SubagentItem] = []
    ) {
        self.id = id
        self.title = title
        self.projectTitle = projectTitle
        self.groupId = groupId
        self.groupName = groupName
        self.modelName = modelName
        self.status = status
        self.isParentRunActive = isParentRunActive
        self.isUnread = isUnread
        self.pendingRequestCount = pendingRequestCount
        self.pendingRequestKind = pendingRequestKind
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.updatedAt = updatedAt
        self.activeSubagents = activeSubagents
    }

    var isActive: Bool {
        status == .needsInput || status == .working
    }

    var displayProject: String {
        guard let projectTitle, !projectTitle.isEmpty, projectTitle != "No project" else {
            return "Scratch"
        }
        return projectTitle
    }

    var shortModelLabel: String? {
        Self.formatShortModelLabel(modelName)
    }

    var subagentSummaryLabel: String? {
        let count = activeSubagents.count
        guard count > 0 else { return nil }
        return count == 1 ? "1 subagent" : "\(count) subagents"
    }

    static func formatShortModelLabel(_ modelName: String?) -> String? {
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
        let kind = pendingRequestKind ?? activeSubagents.first(where: { $0.status == .needsInput })?.pendingRequestKind
        switch kind {
        case "approval", "command_approval", "tool_approval":
            return "Approval needed"
        case "user_input", "question":
            return "Waiting for input"
        default:
            return "Needs input"
        }
    }

    static func formatElapsed(since base: Date, referenceDate: Date = Date()) -> String {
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

    func elapsedText(referenceDate: Date = Date()) -> String {
        let base: Date
        if isParentRunActive, let startedAt {
            base = startedAt
        } else if let earliestSub = activeSubagents.compactMap(\.startedAt).min() {
            base = earliestSub
        } else {
            base = startedAt ?? updatedAt
        }
        return Self.formatElapsed(since: base, referenceDate: referenceDate)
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
                title: "Listing and Inventory Deletion States",
                projectTitle: "offload-monorepo",
                groupId: "grp-1",
                groupName: "Item/Listings/Form Refactors",
                modelName: "gemini-4-neon",
                status: .working,
                isParentRunActive: false,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-380),
                completedAt: now.addingTimeInterval(-360),
                updatedAt: now.addingTimeInterval(-2),
                activeSubagents: [
                    SubagentItem(
                        id: "sub-1",
                        parentThreadId: "thr-1",
                        childThreadId: "thread:delegated-task:sub-1",
                        title: "Build Reusable ConfirmationSheet",
                        modelName: "claude-fable-5-2",
                        status: .working,
                        pendingRequestKind: nil,
                        startedAt: now.addingTimeInterval(-104),
                        updatedAt: now.addingTimeInterval(-1)
                    )
                ]
            ),
            ThreadItem(
                id: "thr-2",
                title: "setup and staging",
                projectTitle: "offload-monorepo",
                groupId: "grp-2",
                groupName: "Infra",
                modelName: "gemini-4-neon",
                status: .done,
                isParentRunActive: false,
                isUnread: true,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-420),
                completedAt: now.addingTimeInterval(-240),
                updatedAt: now.addingTimeInterval(-240)
            ),
            ThreadItem(
                id: "thr-3",
                title: "Executor Gmail OAuth Setup",
                projectTitle: "offload-monorepo",
                groupId: "grp-2",
                groupName: "Infra",
                modelName: "gpt-6.3-codex",
                status: .done,
                isParentRunActive: false,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-2100),
                completedAt: now.addingTimeInterval(-1680),
                updatedAt: now.addingTimeInterval(-1680)
            ),
            ThreadItem(
                id: "thr-4",
                title: "T3 Code Mac Menu Bar Icon",
                projectTitle: "No project",
                modelName: "gemini-4-neon",
                status: .working,
                isParentRunActive: true,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-26),
                completedAt: nil,
                updatedAt: now.addingTimeInterval(-1)
            ),
            ThreadItem(
                id: "thr-5",
                title: "new shi DEMO",
                projectTitle: "offload-monorepo",
                modelName: "claude-opus-5-5",
                status: .done,
                isUnread: false,
                pendingRequestCount: 0,
                pendingRequestKind: nil,
                startedAt: now.addingTimeInterval(-86400 * 3),
                completedAt: now.addingTimeInterval(-86400 * 3),
                updatedAt: now.addingTimeInterval(-86400 * 3)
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
                isParentRunActive: true,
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
                isParentRunActive: true,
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
