import AppKit
import Foundation

let arguments = CommandLine.arguments

if let idx = arguments.firstIndex(of: "--snapshot"), idx + 1 < arguments.count {
    NSApplication.shared.setActivationPolicy(.prohibited)
    MainActor.assumeIsolated {
        SnapshotRenderer.renderAll(to: URL(fileURLWithPath: arguments[idx + 1], isDirectory: true))
    }
} else if arguments.contains("--dump-live") {
    let snap = T3DataStore().loadSnapshot()
    print("running=\(snap.isRunning) env=\(snap.environmentId ?? "nil") threads=\(snap.threads.count)")
    for t in snap.threads {
        let grp = t.groupName.map { "[\($0)] " } ?? ""
        print("  [\(t.status.rawValue)] unread=\(t.isUnread) subagents=\(t.activeSubagents.count) | \(grp)\(t.displayProject) | \(t.title)")
        for s in t.activeSubagents {
            print("    ↳ [\(s.status.rawValue)] \(s.shortModelLabel ?? "-") | \(s.title) (child=\(s.childThreadId ?? "nil"))")
        }
    }
} else {
    MainActor.assumeIsolated {
        let delegate = AppDelegate()
        let app = NSApplication.shared
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
