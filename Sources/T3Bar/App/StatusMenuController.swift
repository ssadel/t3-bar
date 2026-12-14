import AppKit
import Combine

@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    private static let threadTitleLimit = 44
    private static let subagentTitleLimit = 40

    private let monitor: T3StateMonitor
    private let statusItem: NSStatusItem?
    let menu = NSMenu()
    private var renderedIcon: (state: AggregateState, style: MenuBarIconStyle)?
    private var isMenuOpen = false
    private var liveItems: [(item: NSMenuItem, subtitle: (Date) -> String)] = []
    private var liveClock: Timer?
    private var monitorChanges: AnyCancellable?

    init(monitor: T3StateMonitor, attachToStatusBar: Bool = true) {
        self.monitor = monitor
        self.statusItem = attachToStatusBar
            ? NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            : nil
        super.init()

        menu.delegate = self
        menu.autoenablesItems = false
        statusItem?.menu = menu
        updateIcon()

        monitorChanges = monitor.objectWillChange
            .debounce(for: .milliseconds(10), scheduler: DispatchQueue.main)
            .sink { [weak self] in
                MainActor.assumeIsolated { self?.monitorDidChange() }
            }
    }

    private func monitorDidChange() {
        updateIcon()
        if isMenuOpen {
            rebuildMenu()
        }
    }

    private func updateIcon() {
        let state = monitor.aggregateState
        let style = monitor.iconStyle
        if let renderedIcon, renderedIcon.state == state, renderedIcon.style == style { return }
        statusItem?.button?.image = MenuBarIconRenderer.image(for: state, style: style)
        renderedIcon = (state, style)
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        monitor.now = Date()
        rebuildMenu()
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
        monitor.refreshNow()
        updateLiveClock()
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
        updateLiveClock()
    }

    // MARK: - Menu Construction

    private func rebuildMenu() {
        liveItems = []
        menu.removeAllItems()
        let items = monitor.isRunning ? runningItems() : offlineItems()
        items.forEach(menu.addItem)
        updateLiveClock()
    }

    private func offlineItems() -> [NSMenuItem] {
        [
            .disabled("Not running"),
            ActionMenuItem("Launch T3 Code", keyEquivalent: "o") { [monitor] in monitor.openT3CodeApp() },
            .separator(),
            settingsItem(),
            quitItem()
        ]
    }

    private func runningItems() -> [NSMenuItem] {
        let groups = monitor.groupedSections
        let ungrouped = monitor.ungroupedThreads

        let blocks: [[NSMenuItem]] = [
            groups.filter(\.isActive).flatMap(groupItems),
            ungrouped.filter(\.isActive).flatMap(threadItems),
            groups.filter { !$0.isActive }.flatMap(groupItems),
            ungrouped.filter { !$0.isActive }.flatMap(threadItems)
        ].filter { !$0.isEmpty }

        var items: [NSMenuItem] = []
        if blocks.isEmpty {
            items = [.disabled("All caught up")]
        } else {
            for (index, block) in blocks.enumerated() {
                if index > 0 {
                    items.append(.separator())
                }
                items.append(contentsOf: block)
            }
        }

        items += [
            .separator(),
            ActionMenuItem("Open T3 Code", keyEquivalent: "o") { [monitor] in monitor.openT3CodeApp() },
            settingsItem(),
            .separator(),
            quitItem()
        ]
        return items
    }

    private func groupItems(_ group: T3StateMonitor.ThreadGroupSection) -> [NSMenuItem] {
        [.sectionHeader(title: group.name)] + group.threads.flatMap(threadItems)
    }

    private func threadItems(_ thread: ThreadItem) -> [NSMenuItem] {
        let item = ActionMenuItem(thread.title.truncated(to: Self.threadTitleLimit)) { [monitor] in
            monitor.openThread(thread)
        }
        item.image = StatusGlyph(status: thread.status, isUnread: monitor.isEffectivelyUnread(thread)).image()
        item.toolTip = thread.title
        attachSubtitle(to: item, live: thread.showsElapsedTime) { Self.subtitle(for: thread, at: $0) }

        return [item] + thread.activeSubagents.map(subagentItem)
    }

    private func subagentItem(_ subagent: SubagentItem) -> NSMenuItem {
        let item = ActionMenuItem(subagent.title.truncated(to: Self.subagentTitleLimit)) { [monitor] in
            monitor.openSubagent(subagent)
        }
        item.indentationLevel = 1
        item.image = StatusGlyph(status: subagent.status, isUnread: true).image(compact: true)
        item.toolTip = subagent.title
        attachSubtitle(to: item, live: subagent.status == .working) { Self.subtitle(for: subagent, at: $0) }
        return item
    }

    private func attachSubtitle(to item: NSMenuItem, live: Bool, _ subtitle: @escaping (Date) -> String) {
        item.setSubtitle(subtitle(monitor.now))
        if live {
            liveItems.append((item, subtitle))
        }
    }

    private func settingsItem() -> NSMenuItem {
        let submenu = NSMenu()
        submenu.autoenablesItems = false

        let count = ActionMenuItem("Count") { [monitor] in monitor.iconStyle = .glyphAndCount }
        count.state = monitor.iconStyle == .glyphAndCount ? .on : .off

        let dot = ActionMenuItem("Dot") { [monitor] in monitor.iconStyle = .glyphAndDot }
        dot.state = monitor.iconStyle == .glyphAndDot ? .on : .off

        let launchAtLogin = ActionMenuItem("Open at Login") { [monitor] in
            monitor.setLaunchAtLogin(!monitor.launchAtLogin)
        }
        launchAtLogin.state = monitor.launchAtLogin ? .on : .off

        let notify = ActionMenuItem("Notify When Finished") { [monitor] in
            monitor.notifyOnFinish.toggle()
        }
        notify.state = monitor.notifyOnFinish ? .on : .off

        submenu.items = [
            .sectionHeader(title: "Menu Bar Icon"),
            count,
            dot,
            .separator(),
            launchAtLogin,
            notify
        ]

        let item = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    private func quitItem() -> NSMenuItem {
        ActionMenuItem("Quit", keyEquivalent: "q") { [monitor] in monitor.quitApp() }
    }

    // MARK: - Live Elapsed Time

    private func updateLiveClock() {
        let shouldTick = isMenuOpen && !liveItems.isEmpty
        guard shouldTick != (liveClock != nil) else { return }

        if shouldTick {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tickLiveItems() }
            }
            RunLoop.main.add(timer, forMode: .common)
            liveClock = timer
        } else {
            liveClock?.invalidate()
            liveClock = nil
        }
    }

    private func tickLiveItems() {
        monitor.now = Date()
        for (item, subtitle) in liveItems {
            item.setSubtitle(subtitle(monitor.now))
        }
    }

    // MARK: - Subtitles

    private static func subtitle(for thread: ThreadItem, at now: Date) -> String {
        var parts = [thread.displayProject]
        switch thread.status {
        case .needsInput:
            parts.append(thread.attentionHint ?? "Needs input")
        case .working:
            parts.append(contentsOf: [thread.shortModelLabel].compactMap { $0 })
            if thread.showsElapsedTime {
                parts.append(thread.elapsedText(referenceDate: now))
            }
        case .done:
            parts.append(contentsOf: [thread.shortModelLabel, thread.relativeTimeText(referenceDate: now)].compactMap { $0 })
        case .failed:
            parts.append(contentsOf: [thread.shortModelLabel, "Failed"].compactMap { $0 })
        }
        return parts.joined(separator: " · ")
    }

    private static func subtitle(for subagent: SubagentItem, at now: Date) -> String {
        let status = subagent.status == .needsInput
            ? subagent.attentionHint ?? "Needs input"
            : subagent.elapsedText(referenceDate: now)
        return [subagent.shortModelLabel, status].compactMap { $0 }.joined(separator: " · ")
    }
}

private extension ThreadItem {
    var showsElapsedTime: Bool {
        status == .working && (isParentRunActive || activeSubagents.isEmpty)
    }
}
