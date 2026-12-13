import SwiftUI

struct PopoverRootView: View {
    @ObservedObject var monitor: T3StateMonitor

    var body: some View {
        Group {
            if monitor.isShowingSettings {
                SettingsView(monitor: monitor)
            } else {
                mainView
            }
        }
        // Fixed dimensions prevent macOS MenuBarExtra(.window) from leaving
        // oversized empty margins or collapsing across state changes.
        .frame(width: PopoverMetrics.width, height: PopoverMetrics.height)
    }

    private var mainView: some View {
        VStack(spacing: 0) {
            header
            Hairline()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            Hairline()
            footer
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("T3 Code")
                .font(.system(size: 13, weight: .semibold))

            Text("·")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)

            Text(monitor.aggregateState.badgeLabel)
                .font(.system(size: 12))
                .foregroundStyle(headerStatusColor)
                .lineLimit(1)

            Spacer(minLength: 8)

            IconButton(systemName: "gearshape", help: "Settings") {
                monitor.isShowingSettings = true
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(height: 40)
    }

    private var headerStatusColor: Color {
        switch monitor.aggregateState {
        case .needsInput:
            return Tone.amber.ink
        case .working, .doneUnread, .idle, .offline:
            return .secondary
        }
    }

    @ViewBuilder
    private var content: some View {
        if !monitor.isRunning {
            OfflineStateView { monitor.openT3CodeApp() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if monitor.threads.isEmpty {
            EmptyListView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            threadFeed
        }
    }

    private var threadFeed: some View {
        let active = monitor.activeThreads
        let recent = monitor.recentThreads

        return ScrollView(.vertical) {
            VStack(spacing: 1) {
                ForEach(active) { thread in
                    threadEntry(thread)
                }

                if !active.isEmpty && !recent.isEmpty {
                    Hairline()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                }

                ForEach(recent) { thread in
                    threadEntry(thread)
                }
            }
            .padding(PopoverMetrics.listPadding)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private func threadEntry(_ thread: ThreadItem) -> some View {
        ThreadRowView(
            thread: thread,
            isUnread: monitor.isEffectivelyUnread(thread),
            now: monitor.now
        ) {
            monitor.openThread(thread)
        }

        if !thread.activeSubagents.isEmpty {
            VStack(spacing: 1) {
                ForEach(thread.activeSubagents) { subagent in
                    SubagentRowView(subagent: subagent, now: monitor.now) {
                        monitor.openSubagent(subagent)
                    }
                }
            }
            .padding(.top, -3)
            .padding(.bottom, 3)
        }
    }

    private var footer: some View {
        HStack(spacing: 0) {
            if monitor.isRunning {
                FooterButton(title: "Open T3 Code") {
                    monitor.openT3CodeApp()
                }
            }
            Spacer()
            FooterButton(title: "Quit", isMuted: true) {
                monitor.quitApp()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
}

private struct OfflineStateView: View {
    let launch: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: 3) {
                Text("T3 Code isn't running")
                    .font(.system(size: 13, weight: .medium))
                Text("Launch it to see your threads here.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Button("Launch T3 Code", action: launch)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 2)
        }
    }
}

private struct EmptyListView: View {
    var body: some View {
        Text("No recent threads")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
    }
}
