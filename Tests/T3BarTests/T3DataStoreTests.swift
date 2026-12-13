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

    func testReadOnlySnapshotAgainstLocalDatabaseDoesNotCrash() {
        let store = T3DataStore()
        let snap = store.loadSnapshot(maxThreads: 5)
        XCTAssertLessThanOrEqual(snap.threads.count, 5)
    }
}
