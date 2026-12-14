import AppKit
import Foundation

if let idx = CommandLine.arguments.firstIndex(of: "--snapshot"),
   idx + 1 < CommandLine.arguments.count {
    let outputDir = URL(fileURLWithPath: CommandLine.arguments[idx + 1], isDirectory: true)
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    MainActor.assumeIsolated {
        SnapshotHarness.renderAll(to: outputDir)
    }
    exit(0)
} else if CommandLine.arguments.contains("--dump-live") {
    let snap = T3DataStore().loadSnapshot()
    print("running=\(snap.isRunning) env=\(snap.environmentId ?? "nil") threads=\(snap.threads.count)")
    for t in snap.threads {
        let grp = t.groupName.map { "[\($0)] " } ?? ""
        print("  [\(t.status.rawValue)] unread=\(t.isUnread) subagents=\(t.activeSubagents.count) | \(grp)\(t.displayProject) | \(t.title)")
        for s in t.activeSubagents {
            print("    ↳ [\(s.status.rawValue)] \(s.shortModelLabel ?? "-") | \(s.title) (child=\(s.childThreadId ?? "nil"))")
        }
    }
    exit(0)
} else {
    T3BarApp.main()
}
