import SwiftUI

struct SettingsView: View {
    @ObservedObject var monitor: T3StateMonitor

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }

    private var versionLine: String {
        guard let server = monitor.serverVersion else { return "T3Bar v\(appVersion)" }
        return "T3Bar v\(appVersion) · T3 Code v\(server)"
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
                generalSection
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
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text("Back")
                            .font(.system(size: 12.5))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .frame(height: 24)
                }
                .buttonStyle(HoverButtonStyle())
                .keyboardShortcut(.cancelAction)
                Spacer()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
    }

    private var iconStyleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsCaption(title: "Menu Bar Icon")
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

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsCaption(title: "General")
            VStack(spacing: 0) {
                SettingsToggleRow(
                    title: "Launch at Login",
                    subtitle: "Start T3Bar when you log in",
                    isOn: Binding(
                        get: { monitor.launchAtLogin },
                        set: { monitor.setLaunchAtLogin($0) }
                    )
                )
                Hairline()
                    .padding(.leading, 12)
                SettingsToggleRow(
                    title: "Notify when finished",
                    subtitle: "Alert when a thread finishes or needs you",
                    isOn: $monitor.notifyOnFinish
                )
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Palette.hairline, lineWidth: 1)
            )
        }
    }

    private var footer: some View {
        HStack(spacing: 0) {
            Text(versionLine)
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .padding(.leading, 6)
            Spacer(minLength: 8)
            FooterButton(title: "Quit T3Bar", isMuted: true) {
                monitor.quitApp()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
}

private struct SettingsCaption: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(.tertiary)
            .padding(.leading, 2)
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
            VStack(spacing: 7) {
                MenuBarLabelView(state: previewState, iconStyle: style)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.055))
                    )
                Text(style.label)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.09) : Color.primary.opacity(isHovered ? 0.06 : 0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor.opacity(0.85) : Palette.hairline,
                        lineWidth: isSelected ? 1.5 : 1
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct SettingsToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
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
