import SwiftUI

struct PopoverRootView: View {
    @ObservedObject var monitor: T3StateMonitor

    var body: some View {
        VStack {
            Text("T3 Code")
        }
        .frame(width: 320, height: 240)
    }
}
