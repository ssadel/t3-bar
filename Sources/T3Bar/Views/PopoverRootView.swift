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
        .frame(width: PopoverMetrics.width)
    }

    private var showsFilter: Bool {
        monitor.isRunning && !monitor.threads.isEmpty
    }

    private var mainView: some View {
        VStack(spacing: 0) {
            header
            if showsFilter {
                ThreadFilterBar(selection: $monitor.filter)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
            }
            Hairline()
            content
            Hairline()
            footer
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("T3 Code")
                .font(.system(size: 13, weight: .semibold))
            StatusPill(state: monitor.aggregateState)
            Spacer(minLength: 8)
            if monitor.isRunning {
                IconButton(systemName: "plus", help: "New Thread") {
                    monitor.openNewThread()
                }
            }
            IconButton(systemName: "gearshape", help: "Settings") {
                monitor.isShowingSettings = true
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.top, 10)
        .padding(.bottom, showsFilter ? 8 : 10)
    }

    @ViewBuilder
    private var content: some View {
        if !monitor.isRunning {
            OfflineStateView { monitor.openT3CodeApp() }
        } else if sections.isEmpty {
            EmptyListView(filter: monitor.filter)
        } else {
            threadList
        }
    }

    private var sections: [ThreadSection] {
        [
            ThreadSection(title: "Needs Input", threads: monitor.needsInputThreads),
            ThreadSection(title: "Working", threads: monitor.workingThreads),
            ThreadSection(title: "Recent", threads: monitor.recentThreads)
        ]
        .filter { !$0.threads.isEmpty }
    }

    private func listHeight(for sections: [ThreadSection]) -> CGFloat {
        let rows = sections.reduce(0) { $0 + $1.threads.count }
        let gaps = CGFloat(max(0, sections.count - 1)) * PopoverMetrics.sectionGap
        return PopoverMetrics.listPadding * 2
            + CGFloat(sections.count) * PopoverMetrics.sectionHeaderHeight
            + CGFloat(rows) * PopoverMetrics.rowHeight
            + gaps
    }

    private var threadList: some View {
        let sections = sections
        let contentHeight = listHeight(for: sections)
        let overflows = contentHeight > PopoverMetrics.maxListHeight

        return ScrollView(.vertical) {
            VStack(spacing: 0) {
                ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                    if index > 0 {
                        Spacer().frame(height: PopoverMetrics.sectionGap)
                    }
                    SectionHeader(title: section.title, count: section.threads.count)
                    ForEach(section.threads) { thread in
                        ThreadRowView(
                            thread: thread,
                            isUnread: monitor.isEffectivelyUnread(thread),
                            now: monitor.now
                        ) {
                            monitor.openThread(thread)
                        }
                    }
                }
            }
            .padding(PopoverMetrics.listPadding)
        }
        .scrollIndicators(overflows ? .automatic : .never)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(contentHeight, PopoverMetrics.maxListHeight))
    }

    private var footer: some View {
        HStack(spacing: 0) {
            if monitor.isRunning {
                FooterButton(title: "Open T3 Code", systemImage: "arrow.up.forward.app") {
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

private struct ThreadSection: Identifiable {
    let title: String
    let threads: [ThreadItem]

    var id: String { title }
}

private struct SectionHeader: View {
    let title: String
    let count: Int

    var body: some View {
        HStack {
            Text(title.uppercased())
                .tracking(0.6)
            Spacer()
            Text("\(count)")
                .monospacedDigit()
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .frame(height: PopoverMetrics.sectionHeaderHeight)
    }
}

struct StatusPill: View {
    let state: AggregateState

    var body: some View {
        HStack(spacing: 5) {
            if let tone = state.tone {
                Circle()
                    .fill(tone.fill)
                    .frame(width: 6, height: 6)
            }
            Text(state.badgeLabel)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(state.tone?.ink ?? Color.secondary)
        .padding(.horizontal, 7)
        .frame(height: 18)
        .background(
            Capsule(style: .continuous)
                .fill(state.tone.map { $0.fill.opacity(0.14) } ?? Color.primary.opacity(0.06))
        )
        .fixedSize()
    }
}

private struct ThreadFilterBar: View {
    @Binding var selection: ThreadFilter

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ThreadFilter.allCases) { filter in
                let isSelected = filter == selection
                Button {
                    selection = filter
                } label: {
                    Text(filter.rawValue)
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 22)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Palette.raised)
                                    .shadow(color: .black.opacity(0.1), radius: 1, y: 0.5)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }
}

private struct OfflineStateView: View {
    let launch: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.primary.opacity(0.06))
                    .frame(width: 44, height: 44)
                Image(systemName: "moon.zzz")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 3) {
                Text("T3 Code isn't running")
                    .font(.system(size: 13, weight: .semibold))
                Text("Launch it to see your threads here.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Button("Launch T3 Code", action: launch)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
    }
}

private struct EmptyListView: View {
    let filter: ThreadFilter

    private var message: String {
        switch filter {
        case .all: "No threads yet"
        case .active: "Nothing running"
        case .done: "No finished threads"
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(.tertiary)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }
}
