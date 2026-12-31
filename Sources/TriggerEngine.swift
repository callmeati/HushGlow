import Cocoa

/// Event handling and timer ownership stay on the main queue. Each delayed event
/// re-reads the current rule; no old device command is replayed.
final class TriggerEngine {
    enum Event { case start, rule, wake, network, resume, retry }
    enum PauseReason: Equatable {
        case locked
        case manual
        case invalidSchedule
        case focusUnavailable
        case missingFullDiskAccess
        case manualHold
        case awayFromHome
        case unknownNetwork

        var message: String {
            switch self {
            case .locked: return L10n.tr("pause.locked")
            case .manual: return L10n.tr("pause.manual")
            case .invalidSchedule: return L10n.tr("pause.invalid_schedule")
            case .focusUnavailable: return L10n.tr("pause.focus_unavailable")
            case .missingFullDiskAccess: return L10n.tr("pause.missing_fda")
            case .manualHold: return L10n.tr("pause.manual_hold")
            case .awayFromHome: return L10n.tr("pause.away_from_home")
            case .unknownNetwork: return L10n.tr("pause.unknown_network")
            }
        }
    }

    private let p = Preferences.shared
    let network = HomeNetwork()
    var onRequest: ((Bool) -> Void)?
    var onPause: ((PauseReason) -> Void)?
    var onStatus: (() -> Void)?

    private var scheduleTimer: DispatchSourceTimer?
    private var dndDirSource: DispatchSourceFileSystemObject?
    private var dndDebounceItem: DispatchWorkItem?
    private var wakeSync: DispatchWorkItem?
    private var networkSync: DispatchWorkItem?
    private var deferredSync: DispatchWorkItem?
    private var waitingForFullScreen = false
    private var lastNetwork: NetworkGate = .unrestricted
    private var lastSleep: Bool?
    private var lastSuccess: Date?
    private var lastValue: Bool?
    private var manualInProgress = false
    private var locked = false
    private var sleepingMac = false
    private var pendingDuringManual = false
    private var manualRule: RuleState?

    init() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(lockScreen), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        ws.addObserver(self, selector: #selector(unlock), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        for event in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            ws.addObserver(self, selector: #selector(spaceChanged), name: event, object: nil)
        }
        let dc = DistributedNotificationCenter.default()
        dc.addObserver(self, selector: #selector(lockScreen), name: .init("com.apple.screenIsLocked"), object: nil)
        dc.addObserver(self, selector: #selector(unlock), name: .init("com.apple.screenIsUnlocked"), object: nil)
        dc.addObserver(self, selector: #selector(appearance), name: .init("AppleInterfaceThemeChangedNotification"), object: nil)
        for event in [Notification.Name.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(clockChanged), name: event, object: nil)
        }
        network.onChange = { [weak self] in self?.networkChanged() }
    }

    deinit {
        stopSleepFocusWatcher()
        scheduleTimer?.cancel()
        network.monitor(false)
    }

    static var rule: RuleState? {
        let p = Preferences.shared
        return AutomationRules.resolve(mode: p.mode, dark: isSystemDarkMode(),
            sleeping: p.needsFocus ? isSleepFocusActive() : nil, sleepPriority: p.sleepPriority,
            on: p.onMinutes, off: p.offMinutes, at: Date())
    }

    static func isSystemDarkMode() -> Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    var ruleIssue: PauseReason {
        if p.mode == .manual { return .manual }
        if p.mode == .schedule && p.onMinutes == p.offMinutes { return .invalidSchedule }
        return Self.hasFullDiskAccessForFocus() ? .focusUnavailable : .missingFullDiskAccess
    }

    func start(evaluateImmediately: Bool = true) {
        clearDeferred()
        wakeSync?.cancel()
        networkSync?.cancel()
        networkSync = nil
        manualInProgress = false
        pendingDuringManual = false
        invalidateConfirmation()
        if !p.keepManual || p.mode == .manual { p.hold = nil }
        stopSleepFocusWatcher()
        if p.needsFocus {
            lastSleep = Self.isSleepFocusActive()
            startSleepFocusWatcher()
        }
        network.monitor(p.homeOnly && p.mode != .manual)
        lastNetwork = HomeNetwork.gate
        armTimer()
        if evaluateImmediately { evaluate(.start) }
    }

    func evaluate(_ event: Event) {
        if manualInProgress { pendingDuringManual = true; return }
        guard p.mode != .manual else { return }
        if locked || sleepingMac { onPause?(.locked); return }
        guard let rule = Self.rule else { onPause?(ruleIssue); return }
        if let hold = p.hold {
            if p.keepManual && hold.applies(to: rule, at: Date()) {
                onPause?(.manualHold)
                return
            }
            p.hold = nil
        }
        let gate = HomeNetwork.gate
        guard gate.permitsAutomatic else {
            lastNetwork = gate
            clearDeferred()
            onPause?(gate == .away ? .awayFromHome : .unknownNetwork)
            return
        }
        if networkSync != nil { return }
        if AutomationRules.skipConfirmed(lastSuccess: lastSuccess, lastValue: lastValue, target: rule.desired) {
            clearDeferred()
            onStatus?()
            return
        }
        clearDeferred()
        onRequest?(rule.desired)
    }

    func beginManual(readOnly: Bool = false) {
        if !readOnly { clearDeferred() }
        manualInProgress = true
        pendingDuringManual = false
        manualRule = Self.rule
    }

    func finishManual(value: Bool?, hold: Bool) {
        manualInProgress = false
        if let value, hold, p.keepManual, let rule = manualRule {
            p.hold = ManualHold(rule, value: value)
        }
        manualRule = nil
        if pendingDuringManual {
            pendingDuringManual = false
            evaluate(.rule)
        }
    }

    func invalidateConfirmation() {
        lastSuccess = nil
        lastValue = nil
    }

    func confirmed(_ value: Bool, clearDeferred: Bool = true) {
        lastSuccess = Date()
        lastValue = value
        if clearDeferred { self.clearDeferred() }
    }

    func clearDeferred() {
        deferredSync?.cancel()
        deferredSync = nil
        waitingForFullScreen = false
    }

    func deferUntilIdle(_ seconds: TimeInterval) {
        clearDeferred()
        let work = DispatchWorkItem { [weak self] in self?.evaluate(.retry) }
        deferredSync = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.2, seconds), execute: work)
    }

    func deferFullScreen() {
        clearDeferred()
        waitingForFullScreen = true
    }

    @objc private func spaceChanged() {
        guard waitingForFullScreen else { return }
        deferredSync?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.evaluate(.retry) }
        deferredSync = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: item)
    }

    @objc private func appearance() {
        if p.mode == .appearance { evaluate(.rule) }
    }

    @objc private func clockChanged() {
        guard p.mode == .schedule else { return }
        armTimer()
        evaluate(.wake)
    }

    private func armTimer() {
        scheduleTimer?.cancel()
        scheduleTimer = nil
        guard p.mode == .schedule,
              let next = AutomationRules.resolve(mode: .schedule, dark: false, sleeping: nil,
                sleepPriority: false, on: p.onMinutes, off: p.offMinutes, at: Date())?.nextBoundary else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + max(0.25, next.timeIntervalSinceNow + 0.1), leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            guard let self, self.p.mode == .schedule else { return }
            self.armTimer()
            self.evaluate(.rule)
        }
        timer.resume()
        scheduleTimer = timer
    }

    @objc private func willSleep() {
        sleepingMac = true
        suspend()
    }

    @objc private func lockScreen() {
        locked = true
        suspend()
    }

    private func suspend() {
        wakeSync?.cancel()
        networkSync?.cancel()
        networkSync = nil
        clearDeferred()
        if p.mode != .manual && !manualInProgress { onPause?(.locked) }
    }

    @objc private func unlock() {
        locked = false
        wake()
    }

    @objc private func wake() {
        sleepingMac = false
        guard p.mode != .manual else { return }
        armTimer()
        wakeSync?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.locked else { return }
            self.refreshPermissions()
            self.evaluate(.wake)
        }
        wakeSync = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: item)
    }

    func networkChanged() {
        guard p.homeOnly, p.mode != .manual else { return }
        let gate = HomeNetwork.gate
        guard gate != lastNetwork || networkSync != nil else { return }
        lastNetwork = gate
        networkSync?.cancel()
        networkSync = nil
        if !gate.permitsAutomatic { evaluate(.network); return }
        let work = DispatchWorkItem { [weak self] in
            self?.networkSync = nil
            self?.evaluate(.network)
        }
        networkSync = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    func refreshPermissions(evaluateChanges: Bool = true) {
        guard p.needsFocus else { return }
        if dndDirSource == nil { startSleepFocusWatcher() }
        if evaluateChanges { focusChanged() }
    }

    private func focusChanged() {
        guard p.needsFocus else { return }
        let sleeping = Self.isSleepFocusActive()
        guard sleeping != lastSleep else { return }
        lastSleep = sleeping
        evaluate(.rule)
    }

    private static let dndDBDir: URL = {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/DoNotDisturb/DB")
    }()
    private static let assertionsURL: URL = {
        dndDBDir.appendingPathComponent("Assertions.json")
    }()

    // MARK: - Sleep Focus (Zero-polling kqueue Directory Watcher)

    static func hasFullDiskAccessForFocus() -> Bool {
        FileManager.default.isReadableFile(atPath: assertionsURL.path)
    }

    /// Returns true if Sleep Focus ("com.apple.sleep.sleep-mode") is active, false if not, nil if unreadable (no FDA).
    static func isSleepFocusActive() -> Bool? {
        guard let data = try? Data(contentsOf: assertionsURL) else { return nil }
        return parseSleepFocusActive(from: data)
    }

    static func parseSleepFocusActive(from data: Data) -> Bool? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = root["data"] as? [[String: Any]], !entries.isEmpty else { return nil }
        var sleeping = false
        for entry in entries {
            // macOS can omit the active list when only invalidation records remain.
            if entry["storeAssertionRecords"] == nil {
                let keys: Set<String> = ["storeInvalidationRecords", "storeInvalidationRequestRecords"]
                guard !entry.isEmpty, entry.allSatisfy({ keys.contains($0.key) && $0.value is [[String: Any]] })
                else { return nil }
                continue
            }
            guard let records = entry["storeAssertionRecords"] as? [[String: Any]] else { return nil }
            for record in records {
                guard let details = record["assertionDetails"] as? [String: Any],
                      let mode = details["assertionDetailsModeIdentifier"] as? String,
                      !mode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                if mode == "com.apple.sleep.sleep-mode" { sleeping = true }
            }
        }
        return sleeping
    }

    private func startSleepFocusWatcher() {
        stopSleepFocusWatcher()
        let fd = open(Self.dndDBDir.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .extend],
            queue: .main
        )
        src.setEventHandler { [weak self] in
            guard let self, self.p.needsFocus else { return }
            self.dndDebounceItem?.cancel()
            let item = DispatchWorkItem { [weak self] in self?.focusChanged() }
            self.dndDebounceItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
        }
        src.setCancelHandler {
            close(fd)
        }
        src.resume()
        dndDirSource = src
    }

    private func stopSleepFocusWatcher() {
        dndDebounceItem?.cancel()
        dndDebounceItem = nil
        dndDirSource?.cancel()
        dndDirSource = nil
    }

}
