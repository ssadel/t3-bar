import SwiftUI

struct SettingsView: View {
    @ObservedObject var monitor: T3StateMonitor

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    private var previewState: AggregateState {
        let state = monitor.aggregateState
        return state.count > 0 ? state : .working(count: 2)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Hairline()
            VStack(alignment: .leading, spacing: 16) {
                iconStyleSection
                togglesSection
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Hairline()
            footer
        }
    }

    private var header: some View {
        ZStack {
            Text("Settings")
                .font(.system(size: 13, weight: .semibold))
            HStack {
                Button {
                    monitor.isShowingSettings = false
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(HoverButtonStyle())
                .keyboardShortcut(.cancelAction)
                .help("Back")
                .accessibilityLabel("Back")
                Spacer()
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 40)
    }

    private var iconStyleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Menu bar icon")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.leading, 2)

            HStack(spacing: 8) {
                ForEach(MenuBarIconStyle.allCases) { style in
                    IconStyleTile(
                        style: style,
                        previewState: previewState,
                        isSelected: monitor.iconStyle == style
                    ) {
                        monitor.iconStyle = style
                    }
                }
            }
        }
    }

    private var togglesSection: some View {
        VStack(spacing: 0) {
            SettingsToggleRow(
                title: "Open at login",
                isOn: Binding(
                    get: { monitor.launchAtLogin },
                    set: { monitor.setLaunchAtLogin($0) }
                )
            )
            Hairline()
                .padding(.leading, 12)
            SettingsToggleRow(
                title: "Notify when finished",
                isOn: $monitor.notifyOnFinish
            )
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 1)
        )
    }

    private var footer: some View {
        HStack(spacing: 0) {
            Text("T3Bar \(appVersion)")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .padding(.leading, 6)
            Spacer(minLength: 8)
            FooterButton(title: "Quit", isMuted: true) {
                monitor.quitApp()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
}

private struct IconStyleTile: View {
    let style: MenuBarIconStyle
    let previewState: AggregateState
    let isSelected: Bool
    let select: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            VStack(spacing: 8) {
                MenuBarLabelView(state: previewState, iconStyle: style)
                    .frame(height: 24)
                Text(style.shortLabel)
                    .font(.system(size: 11.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.primary.opacity(0.08) : Color.primary.opacity(isHovered ? 0.05 : 0.025))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.primary.opacity(0.28) : Palette.hairline,
                        lineWidth: 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct SettingsToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12.5))
            Spacer(minLength: 8)
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}

private extension MenuBarIconStyle {
    var shortLabel: String {
        switch self {
        case .glyphAndCount: "Count"
        case .glyphAndDot: "Dot"
        }
    }
}
