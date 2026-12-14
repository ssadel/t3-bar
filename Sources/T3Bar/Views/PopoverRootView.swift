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
        .environment(\.isPopoverOpen, monitor.isPopoverOpen)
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
        let groups = monitor.groupedSections
        let ungrouped = monitor.ungroupedThreads
        let activeGroups = groups.filter(\.isActive)
        let idleGroups = groups.filter { !$0.isActive }
        let activeUngrouped = ungrouped.filter(\.isActive)
        let idleUngrouped = ungrouped.filter { !$0.isActive }

        let hasActiveBlock = !activeGroups.isEmpty || !activeUngrouped.isEmpty
        let hasIdleBlock = !idleGroups.isEmpty || !idleUngrouped.isEmpty

        return ScrollView(.vertical) {
            VStack(spacing: 2) {
                // Active groups & active ungrouped threads stay immediately visible at top
                ForEach(activeGroups) { group in
                    groupSection(group)
                }
                ForEach(activeUngrouped) { thread in
                    threadEntry(thread)
                }

                if hasActiveBlock && hasIdleBlock {
                    Hairline()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                }

                // Remaining sidebar groups, then ungrouped sidebar threads
                ForEach(idleGroups) { group in
                    groupSection(group)
                }

                if !idleGroups.isEmpty && !idleUngrouped.isEmpty {
                    Hairline()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                }

                ForEach(idleUngrouped) { thread in
                    threadEntry(thread)
                }
            }
            .padding(PopoverMetrics.listPadding)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private func groupSection(_ group: T3StateMonitor.ThreadGroupSection) -> some View {
        let collapsed = monitor.isGroupCollapsed(group.id)
        VStack(spacing: 1) {
            GroupHeaderRow(
                name: group.name,
                count: group.threads.count,
                isCollapsed: collapsed,
                dotTone: collapsed ? (group.hasNeedsInput ? .amber : (group.hasWorking ? .sky : nil)) : nil
            ) {
                monitor.toggleGroupCollapsed(group.id)
            }

            if !collapsed {
                ForEach(group.threads) { thread in
                    threadEntry(thread, indented: true)
                }
            }
        }
    }

    @ViewBuilder
    private func threadEntry(_ thread: ThreadItem, indented: Bool = false) -> some View {
        ThreadRowView(
            thread: thread,
            isUnread: monitor.isEffectivelyUnread(thread),
            now: monitor.now
        ) {
            monitor.openThread(thread)
        }
        .padding(.leading, indented ? 8 : 0)

        if !thread.activeSubagents.isEmpty {
            VStack(spacing: 1) {
                ForEach(thread.activeSubagents) { subagent in
                    SubagentRowView(subagent: subagent, now: monitor.now) {
                        monitor.openSubagent(subagent)
                    }
                }
            }
            .padding(.leading, indented ? 8 : 0)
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

private struct GroupHeaderRow: View {
    let name: String
    let count: Int
    let isCollapsed: Bool
    let dotTone: Tone?
    let toggle: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 5) {
                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 11)

                Text(name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)

                if let dotTone {
                    Circle()
                        .fill(dotTone.fill)
                        .frame(width: 6, height: 6)
                }

                Text("\(count)")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.045 : 0))
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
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
        Text("All caught up")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
    }
}
