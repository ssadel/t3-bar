import AppKit
import Combine
import Foundation
import ServiceManagement
import UserNotifications

@MainActor
final class T3StateMonitor: ObservableObject {
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var threads: [ThreadItem] = []
    @Published private(set) var environmentId: String?
    @Published private(set) var serverVersion: String?
    @Published var isShowingSettings: Bool = false
    @Published var collapsedGroupIds: Set<String> = []
    @Published private(set) var isPopoverOpen: Bool = false
    @Published var now: Date = Date()

    @Published var iconStyle: MenuBarIconStyle {
        didSet {
            UserDefaults.standard.set(iconStyle.rawValue, forKey: DefaultsKey.iconStyle)
        }
    }

    @Published var notifyOnFinish: Bool {
        didSet {
            UserDefaults.standard.set(notifyOnFinish, forKey: DefaultsKey.notifyOnFinish)
            if notifyOnFinish {
                requestNotificationPermission()
            }
        }
    }

    @Published var launchAtLogin: Bool = false

    private enum DefaultsKey {
        static let iconStyle = "t3bar.iconStyle"
        static let notifyOnFinish = "t3bar.notifyOnFinish"
    }

    private let store: T3DataStore
    private let ioQueue = DispatchQueue(label: "com.t3bar.sqlite-reader", qos: .utility)

    private var walSource: DispatchSourceFileSystemObject?
    private var dirSource: DispatchSourceFileSystemObject?
    private var fallbackTimer: DispatchSourceTimer?
    private var liveClockTimer: Timer?
    private var debounceWorkItem: DispatchWorkItem?
    private var workspaceObservers: [NSObjectProtocol] = []

    /// Tracks threads the user clicked in T3Bar so unread badges clear immediately
    /// without waiting for T3 Code to flush `lastVisitedAt` to SQLite.
    private var locallySeenCompletedAt: [String: Date] = [:]
    private var previousStatuses: [String: ThreadStatus] = [:]
    private var hasCompletedInitialLoad = false
    private let isPreviewInstance: Bool
    private var lastFingerprint: String?
    private var lastRefreshCompletedAt: Date = .distantPast

    init(store: T3DataStore = T3DataStore(), startMonitoring: Bool = true) {
        self.store = store
        self.isPreviewInstance = !startMonitoring

        if let rawStyle = UserDefaults.standard.string(forKey: DefaultsKey.iconStyle),
           let parsed = MenuBarIconStyle(rawValue: rawStyle) {
            self.iconStyle = parsed
        } else {
            self.iconStyle = .glyphAndCount
        }

        self.notifyOnFinish = UserDefaults.standard.bool(forKey: DefaultsKey.notifyOnFinish)
        self.launchAtLogin = Self.readLaunchAtLoginStatus()

        if startMonitoring {
            refreshNow()
            setupWatchers()
            setupWorkspaceObservers()
            setupFallbackTimer()
        }
    }

    /// Preview/snapshot initializer with deterministic data and no background watchers.
    static func preview(
        isRunning: Bool,
        threads: [ThreadItem],
        iconStyle: MenuBarIconStyle = .glyphAndCount,
        showingSettings: Bool = false,
        now: Date = Date()
    ) -> T3StateMonitor {
        let monitor = T3StateMonitor(startMonitoring: false)
        monitor.isRunning = isRunning
        monitor.threads = threads
        monitor.iconStyle = iconStyle
        monitor.isShowingSettings = showingSettings
        monitor.now = now
        monitor.serverVersion = "0.1.16"
        return monitor
    }

    deinit {
        walSource?.cancel()
        dirSource?.cancel()
        fallbackTimer?.cancel()
        liveClockTimer?.invalidate()
        for obs in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    // MARK: - Derived State

    var aggregateState: AggregateState {
        guard isRunning else { return .offline }
        let needsCount = threads.filter { $0.status == .needsInput }.count
        if needsCount > 0 { return .needsInput(count: needsCount) }

        let workingCount = threads.filter { $0.status == .working }.count
        if workingCount > 0 { return .working(count: workingCount) }

        let unreadCount = threads.filter { ($0.status == .done || $0.status == .failed) && isEffectivelyUnread($0) }.count
        if unreadCount > 0 { return .doneUnread(count: unreadCount) }

        return .idle
    }

    struct ThreadGroupSection: Identifiable, Equatable {
        let id: String
        let name: String
        let threads: [ThreadItem]

        var hasNeedsInput: Bool { threads.contains { $0.status == .needsInput } }
        var hasWorking: Bool { threads.contains { $0.status == .working } }
        var isActive: Bool { hasNeedsInput || hasWorking }
        var latestUpdatedAt: Date { threads.map(\.updatedAt).max() ?? .distantPast }
    }

    var groupedSections: [ThreadGroupSection] {
        var buckets: [String: (name: String, threads: [ThreadItem])] = [:]
        for thread in threads {
            guard let gid = thread.groupId, let gname = thread.groupName else { continue }
            var entry = buckets[gid] ?? (name: gname, threads: [])
            entry.threads.append(thread)
            buckets[gid] = entry
        }
        return buckets.map { id, entry in
            ThreadGroupSection(id: id, name: entry.name, threads: entry.threads)
        }
        .sorted { lhs, rhs in
            if lhs.hasNeedsInput != rhs.hasNeedsInput { return lhs.hasNeedsInput }
            if lhs.hasWorking != rhs.hasWorking { return lhs.hasWorking }
            return lhs.latestUpdatedAt > rhs.latestUpdatedAt
        }
    }

    var ungroupedThreads: [ThreadItem] {
        threads.filter { $0.groupId == nil || $0.groupName == nil }
    }

    func toggleGroupCollapsed(_ groupId: String) {
        if collapsedGroupIds.contains(groupId) {
            collapsedGroupIds.remove(groupId)
        } else {
            collapsedGroupIds.insert(groupId)
        }
    }

    func isGroupCollapsed(_ groupId: String) -> Bool {
        collapsedGroupIds.contains(groupId)
    }

    func isEffectivelyUnread(_ thread: ThreadItem) -> Bool {
        guard thread.isUnread else { return false }
        if thread.status == .needsInput { return true }
        if let seenAt = locallySeenCompletedAt[thread.id] {
            let completed = thread.completedAt ?? thread.updatedAt
            if completed <= seenAt.addingTimeInterval(1.0) {
                return false
            }
        }
        return true
    }

    // MARK: - Popover Lifecycle (keeps CPU at ~0% when closed)

    func setPopoverVisible(_ visible: Bool) {
        isPopoverOpen = visible
        if visible {
            now = Date()
            refreshNow()
            updateLiveClockTimer()
        } else {
            liveClockTimer?.invalidate()
            liveClockTimer = nil
            isShowingSettings = false
        }
    }

    private func updateLiveClockTimer() {
        guard !isPreviewInstance else { return }
        let hasWorking = threads.contains { $0.status == .working || !$0.activeSubagents.isEmpty }
        if isPopoverOpen && hasWorking {
            if liveClockTimer == nil {
                liveClockTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        self?.now = Date()
                    }
                }
            }
        } else {
            liveClockTimer?.invalidate()
            liveClockTimer = nil
        }
    }

    // MARK: - Actions

    func openThread(_ thread: ThreadItem) {
        if thread.status == .done || thread.status == .failed {
            locallySeenCompletedAt[thread.id] = thread.completedAt ?? thread.updatedAt
            objectWillChange.send()
        }
        openThreadById(thread.id)
    }

    func openSubagent(_ subagent: SubagentItem) {
        openThreadById(subagent.childThreadId ?? subagent.parentThreadId)
    }

    private func openThreadById(_ threadId: String) {
        if let envId = environmentId,
           let encodedEnv = envId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let encodedThread = threadId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let url = URL(string: "t3code://threads/\(encodedEnv)/\(encodedThread)") {
            NSWorkspace.shared.open(url)
            activateT3CodeApp()
        } else {
            openT3CodeApp()
        }
    }

    func openT3CodeApp() {
        if activateT3CodeApp() { return }

        let candidatePaths = [
            "/Applications/T3 Code.app",
            "/Applications/T3 Code (Beta).app",
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/T3 Code.app").path,
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/T3 Code (Beta).app").path
        ]
        for path in candidatePaths where FileManager.default.fileExists(atPath: path) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: config)
            return
        }
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.t3tools.t3code") {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: config)
        }
    }

    @discardableResult
    private func activateT3CodeApp() -> Bool {
        for bundleId in T3DataStore.t3BundleIdentifiers {
            if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
                app.activate(options: [.activateAllWindows])
                return true
            }
        }
        return false
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard !isPreviewInstance else {
            launchAtLogin = enabled
            return
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = Self.readLaunchAtLoginStatus()
        } catch {
            launchAtLogin = Self.readLaunchAtLoginStatus()
        }
    }

    private static func readLaunchAtLoginStatus() -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Event-Driven Watching (Ultra-Lean)

    func refreshNow(force: Bool = true) {
        let store = self.store
        let previousFingerprint = self.lastFingerprint
        let previousRunning = self.isRunning
        ioQueue.async { [weak self] in
            let fp = store.dataFingerprint()
            let running = store.checkRunningQuick()
            if !force, fp == previousFingerprint, running == previousRunning {
                return
            }
            let snapshot = store.loadSnapshot()
            Task { @MainActor [weak self] in
                self?.lastFingerprint = fp
                self?.lastRefreshCompletedAt = Date()
                self?.applySnapshot(snapshot)
            }
        }
    }

    private func scheduleDebouncedRefresh() {
        debounceWorkItem?.cancel()
        let elapsed = Date().timeIntervalSince(lastRefreshCompletedAt)
        // Coalesce burst WAL writes during streaming so we query at most ~1x/sec
        let delay = elapsed < 1.0 ? max(0.45, 1.1 - elapsed) : 0.45
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.refreshNow(force: false)
            }
        }
        debounceWorkItem = work
        ioQueue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func applySnapshot(_ snapshot: T3Snapshot) {
        if hasCompletedInitialLoad && notifyOnFinish {
            for thread in snapshot.threads {
                if previousStatuses[thread.id] == .working && (thread.status == .done || thread.status == .needsInput) {
                    sendLocalNotification(for: thread)
                }
            }
        }

        previousStatuses = Dictionary(uniqueKeysWithValues: snapshot.threads.map { ($0.id, $0.status) })
        hasCompletedInitialLoad = true

        if isRunning != snapshot.isRunning {
            isRunning = snapshot.isRunning
        }
        if environmentId != snapshot.environmentId {
            environmentId = snapshot.environmentId
        }
        if serverVersion != snapshot.runtime?.serverVersion {
            serverVersion = snapshot.runtime?.serverVersion
        }
        if threads != snapshot.threads {
            threads = snapshot.threads
        }
        updateLiveClockTimer()
    }

    private func setupWatchers() {
        attachWALWatcher()
        attachDirectoryWatcher()
    }

    private func attachWALWatcher() {
        walSource?.cancel()
        walSource = nil

        let walPath = store.walURL.path
        let fd = open(walPath, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename, .delete],
            queue: ioQueue
        )
        source.setEventHandler { [weak self] in
            let flags = source.data
            Task { @MainActor in
                self?.scheduleDebouncedRefresh()
                if flags.contains(.delete) || flags.contains(.rename) {
                    self?.attachWALWatcher()
                }
            }
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        walSource = source
    }

    private func attachDirectoryWatcher() {
        dirSource?.cancel()
        dirSource = nil

        let dirPath = store.userdataURL.path
        let fd = open(dirPath, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename],
            queue: ioQueue
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor in
                // Only act on directory changes when WAL watcher isn't attached yet
                // (avoids waking up on unrelated log/attachment writes in ~/.t3/userdata)
                if self?.walSource == nil {
                    self?.attachWALWatcher()
                    self?.scheduleDebouncedRefresh()
                }
            }
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        dirSource = source
    }

    private func setupWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        let launchObs = nc.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleId = app.bundleIdentifier,
                  T3DataStore.t3BundleIdentifiers.contains(bundleId) else { return }
            Task { @MainActor in
                self?.scheduleDebouncedRefresh()
            }
        }
        let termObs = nc.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bundleId = app.bundleIdentifier,
                  T3DataStore.t3BundleIdentifiers.contains(bundleId) else { return }
            Task { @MainActor in
                self?.scheduleDebouncedRefresh()
            }
        }
        workspaceObservers = [launchObs, termObs]
    }

    /// Low-frequency safety net (every 15s, with 3s leeway for macOS App Nap / timer coalescing)
    /// in case SQLite checkpoints or rotates WAL without firing a write event.
    private func setupFallbackTimer() {
        let timer = DispatchSource.makeTimerSource(queue: ioQueue)
        timer.schedule(deadline: .now() + 15, repeating: 15, leeway: .seconds(3))
        timer.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.refreshNow(force: false)
            }
        }
        timer.resume()
        fallbackTimer = timer
    }

    // MARK: - Optional Notifications

    private func requestNotificationPermission() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendLocalNotification(for thread: ThreadItem) {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        let content = UNMutableNotificationContent()
        content.title = thread.status == .needsInput ? "T3 Code needs input" : "T3 Code finished"
        content.body = thread.title
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "t3bar.\(thread.id).\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
