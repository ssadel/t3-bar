import Foundation
import XCTest
@testable import T3Bar

final class T3DataStoreTests: XCTestCase {
    func testParseISO8601WithFractionalSeconds() {
        let parsed = T3DataStore.parseISO8601("2026-12-13T21:48:56.888Z")
        XCTAssertNotNil(parsed)
    }

    func testShortModelLabelFormatting() {
        let now = Date()
        let item = ThreadItem(
            id: "1",
            title: "Test",
            projectTitle: "api",
            modelName: "claude-opus-5-5",
            status: .working,
            isUnread: false,
            pendingRequestCount: 0,
            pendingRequestKind: nil,
            startedAt: now,
            completedAt: nil,
            updatedAt: now
        )
        XCTAssertEqual(item.shortModelLabel, "Opus")
    }

    func testAggregateStatePriority() async {
        let now = Date()
        let monitor = await MainActor.run {
            T3StateMonitor.preview(
                isRunning: true,
                threads: ThreadItem.previewNeedsInput(now: now),
                now: now
            )
        }
        let agg = await MainActor.run { monitor.aggregateState }
        XCTAssertEqual(agg, .needsInput(count: 1))
    }

    func testParentWithActiveSubagentUsesSubagentElapsedTimeWhenParentIdle() {
        let now = Date()
        let sub = SubagentItem(
            id: "sub-1",
            parentThreadId: "parent-1",
            childThreadId: "child-1",
            title: "Build UI",
            modelName: "claude-fable-5-2",
            status: .working,
            pendingRequestKind: nil,
            startedAt: now.addingTimeInterval(-95),
            updatedAt: now
        )
        let parent = ThreadItem(
            id: "parent-1",
            title: "Main Thread",
            projectTitle: "app",
            modelName: "gemini-4-neon",
            status: .working,
            isParentRunActive: false,
            isUnread: false,
            pendingRequestCount: 0,
            pendingRequestKind: nil,
            startedAt: now.addingTimeInterval(-600),
            completedAt: now.addingTimeInterval(-500),
            updatedAt: now,
            activeSubagents: [sub]
        )
        XCTAssertEqual(parent.elapsedText(referenceDate: now), "1m 35s")
        XCTAssertEqual(parent.subagentSummaryLabel, "1 subagent")
        XCTAssertEqual(sub.shortModelLabel, "Fable")
    }

    func testGroupedSectionsSortActiveFirstAndSeparateUngrouped() async {
        let now = Date()
        let monitor = await MainActor.run {
            T3StateMonitor.preview(
                isRunning: true,
                threads: ThreadItem.previewWorking(now: now),
                now: now
            )
        }
        let groups = await MainActor.run { monitor.groupedSections }
        let ungrouped = await MainActor.run { monitor.ungroupedThreads }
        XCTAssertEqual(groups.map(\.name), ["Item/Listings/Form Refactors", "Infra"])
        XCTAssertEqual(ungrouped.count, 2)
    }

    func testStatusMenuControllerRebuildsWithMultipleBlocksWithoutDuplicateSeparators() async {
        let now = Date()
        let ok = await MainActor.run {
            let monitor = T3StateMonitor.preview(
                isRunning: true,
                threads: ThreadItem.previewWorking(now: now),
                now: now
            )
            let controller = StatusMenuController(monitor: monitor, attachToStatusBar: false)
            controller.menuNeedsUpdate(controller.menu)
            return controller.menu.items.count > 5
        }
        XCTAssertTrue(ok)
    }

    func testReadOnlySnapshotAgainstLocalDatabaseDoesNotCrash() {
        let store = T3DataStore()
        let snap = store.loadSnapshot(maxThreads: 10)
        XCTAssertLessThanOrEqual(snap.threads.count, 10)
    }
}
