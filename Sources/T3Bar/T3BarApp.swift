import SwiftUI

struct T3BarApp: App {
    @StateObject private var monitor = T3StateMonitor()

    var body: some Scene {
        MenuBarExtra {
            PopoverRootView(monitor: monitor)
                .onAppear {
                    monitor.setPopoverVisible(true)
                }
                .onDisappear {
                    monitor.setPopoverVisible(false)
                }
        } label: {
            MenuBarLabelView(
                state: monitor.aggregateState,
                iconStyle: monitor.iconStyle
            )
        }
        .menuBarExtraStyle(.window)
    }
}
