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
} else {
    T3BarApp.main()
}
