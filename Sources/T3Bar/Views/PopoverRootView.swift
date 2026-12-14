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
        .frame(width: PopoverMetrics.width, height: PopoverMetrics.height)
        .environment(\.isPopoverOpen, monitor.isPopoverOpen)
    }

    private var mainView: some View {
        VStack(spacing: 0) {
            header
            Hairline()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Button {
                monitor.openT3CodeApp()
            } label: {
                HStack(spacing: 4) {
                    Text("T3 Code")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 6)
                .frame(height: 26)
            }
            .buttonStyle(HoverButtonStyle())
            .help(monitor.isRunning ? "Open T3 Code" : "Launch T3 Code")

            Spacer(minLength: 8)

            if let headerStatus {
                Text(headerStatus)
                    .font(.system(size: 12))
                    .foregroundStyle(headerStatusColor)
                    .lineLimit(1)
            }

            IconButton(systemName: "gearshape", help: "Settings") {
                monitor.isShowingSettings = true
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 40)
    }

    private var headerStatus: String? {
        switch monitor.aggregateState {
        case .needsInput, .working, .doneUnread:
            return monitor.aggregateState.badgeLabel
        case .idle, .offline:
            return nil
        }
    }

    private var headerStatusColor: Color {
        if case .needsInput = monitor.aggregateState {
            return Tone.amber.ink
        }
        return .secondary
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
        VStack(spacing: 12) {
            Text("Not running")
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
            Button("Launch", action: launch)
                .buttonStyle(PrimaryButtonStyle())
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
