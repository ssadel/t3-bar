import SwiftUI

struct MenuBarLabelView: View {
    let state: AggregateState
    let iconStyle: MenuBarIconStyle

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "terminal")
            if iconStyle == .glyphAndCount && state.count > 0 {
                Text("\(state.count)")
            }
        }
    }
}
