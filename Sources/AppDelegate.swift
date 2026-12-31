import Cocoa
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    let controller = HomePodController()
    let engine = TriggerEngine()
    let prefs = Preferences.shared
    lazy var menu = MenuPresenter(owner: self)
    var statusText = L10n.tr("status.not_synced")
    var pauseReason: TriggerEngine.PauseReason?
    var failure: Action?
    var running: Action?
    var lastNetworkMessage: String?
    var loginError: String?
    private var manualChange = false
    private var startup: DispatchWorkItem?
    private static let reveal = Notification.Name("com.local.HashGlow.revealMenuBar")

    enum Action: Equatable {
        case read, manual(Bool), sync, automatic(Bool)
        var explicit: Bool {
            if case .automatic = self { return false }
            return true
        }
    }

    var manual: Bool { prefs.mode == .manual || prefs.hold != nil || manualChange }
    var isWorking: Bool { running != nil }
    var confirmed: Bool? { failure == nil ? controller.lastKnownState : nil }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let interactive = MenuPolicy.isInteractiveOpen(NSAppleEventManager.shared().currentAppleEvent)
        // A duplicate login-item launch must never reveal a running hidden app.
        let center = DistributedNotificationCenter.default()
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
            if interactive {
                center.postNotificationName(Self.reveal, object: nil, userInfo: nil, deliverImmediately: true)
            }
            NSApp.terminate(nil)
            return
        }
        center.addObserver(self, selector: #selector(revealIcon), name: Self.reveal, object: nil)
        // Accessory apps can receive a reopen while still active. No activation
        // or window-visibility heuristic is needed to unhide the icon.
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(reopen(_:reply:)),
            forEventClass: kCoreEventClass, andEventID: kAEReopenApplication)
        prefs.migrateLegacyMode()
        if MenuPolicy.revealOnLaunch(hidden: prefs.hideMenuBarIcon, userInitiated: interactive) {
            showStatusItem()
        }

        engine.onRequest = { [weak self] value in self?.perform(.automatic(value)) }
        engine.onPause = { [weak self] reason in self?.pause(reason) }
        engine.onStatus = { [weak self] in self?.clearTransientPause() }
        let item = DispatchWorkItem { [weak self] in
            self?.startup = nil
            self?.engine.start()
        }
        startup = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: item)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event == nil || MenuPolicy.isInteractiveOpen(event) { showStatusItem() }
        return false
    }

    @objc private func reopen(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        if MenuPolicy.isInteractiveOpen(event) { showStatusItem() }
    }

    @objc private func revealIcon() {
        DispatchQueue.main.async { [weak self] in self?.showStatusItem() }
    }

    private func showStatusItem() {
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let btn = item.button {
                btn.target = self
                btn.action = #selector(statusItemClicked(_:))
                btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }
            statusItem = item
        }
        updateStatusIcon()
    }

    private func hideStatusItem() {
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    @objc func statusItemClicked(_ sender: NSStatusBarButton) {
        guard !menu.isPresented else { menu.close(); return }
        // Re-arm a newly authorized focus watcher without requesting a Home action.
        if startup == nil { engine.refreshPermissions(evaluateChanges: false) }
        menu.show(at: sender)
    }

    // MARK: - Operations

    func clearTransientPause() {
        guard running?.explicit != true else { return }
        if pauseReason == .manual {
            updateStatusIcon()
            return
        }
        if running != nil {
            controller.cancel()
            running = nil
        }
        failure = nil
        pauseReason = nil
        statusText = controller.lastKnownState.map {
            L10n.tr($0 ? "status.glow_on" : "status.glow_off")
        } ?? L10n.tr("status.not_synced")
        updateStatusIcon()
    }

    func pause(_ reason: TriggerEngine.PauseReason) {
        if running?.explicit == true { return }
        controller.cancel()
        running = nil
        failure = nil
        pauseReason = reason
        statusText = reason.message
        updateStatusIcon()
    }

    func perform(_ action: Action) {
        if running == action { return }
        if running?.explicit == true && !action.explicit { return }
        if action.explicit, let startup {
            startup.cancel()
            self.startup = nil
            engine.start(evaluateImmediately: false)
        }
        let desired: Bool?
        switch action {
        case .read: desired = nil
        case .manual(let value), .automatic(let value): desired = value
        case .sync:
            guard let rule = TriggerEngine.rule else {
                let issue = engine.ruleIssue
                pauseReason = issue
                statusText = issue.message
                failure = action
                updateStatusIcon()
                return
            }
            prefs.hold = nil
            desired = rule.desired
        }
        if action.explicit { engine.beginManual(readOnly: action == .read) }
        running = action
        failure = nil
        pauseReason = nil
        statusText = desired.map { L10n.tr($0 ? "status.turning_on" : "status.turning_off") } ?? L10n.tr("status.reading")
        updateStatusIcon()
        let completion: (ToggleResult) -> Void = { [weak self] result in
            guard let self else { return }
            self.running = nil
            var actual: Bool?
            switch result {
            case .changed(let value), .alreadyAtTarget(let value):
                actual = value
                self.engine.confirmed(value, clearDeferred: action != .read)
                if action != .read {
                    self.manualChange = action == .manual(value)
                }
                self.statusText = L10n.tr(value ? "status.glow_on" : "status.glow_off")
            case .deferredFullScreen:
                self.statusText = L10n.tr("status.deferred_fullscreen")
                self.engine.deferFullScreen()
            case .deferredIdle(let remaining):
                self.statusText = L10n.tr("status.deferred_idle")
                self.engine.deferUntilIdle(remaining)
            case .reevaluate:
                self.engine.evaluate(.rule)
            case .missingAccessibility:
                self.engine.invalidateConfirmation()
                self.statusText = L10n.tr("status.missing_accessibility")
                self.failure = action
            case .failed(let msg):
                self.engine.invalidateConfirmation()
                self.statusText = msg
                self.failure = action
            }
            if action.explicit {
                self.engine.finishManual(value: actual, hold: action != .sync && action != .read)
            }
            self.updateStatusIcon()
        }
        if let desired {
            controller.setSoundGlow(desired, isManual: action.explicit, completion: completion)
        } else {
            controller.readSoundGlow(completion: completion)
        }
    }

    func updateStatusIcon() {
        menu.refresh()
        guard let btn = statusItem?.button else { return }
        let state = confirmed
        btn.appearsDisabled = false
        btn.image = Self.makeMenuBarIcon(lit: state == true)
        btn.toolTip = "HushGlow · " + statusText
        btn.setAccessibilityLabel(btn.toolTip)
    }

    /// Custom monochrome vector silhouette ("03") menu bar icon matching macOS SF Symbols style.
    /// Both on and off states render as solid 100% opaque template images with identical body/top
    /// coordinates; only the three glow rays appear when Sound Glow is confirmed on.
    private static let menuBarOnSVG = Data("""
    <svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 18 18">
      <path d="M9 4.13c-4.54 0-5.77 1.2-5.77 4.71v3.82c0 3.51 1.23 4.71 5.77 4.71s5.77-1.2 5.77-4.71V8.84c0-3.51-1.23-4.71-5.77-4.71ZM9 5.64c1.95 0 3.46.5 3.46 1.19S10.95 8.02 9 8.02s-3.46-.5-3.46-1.19S7.05 5.64 9 5.64Z" fill="#000" fill-rule="evenodd"/>
      <path d="M9 .9v1.5M4.2 1.47l.96 1.08M13.8 1.47L12.84 2.55" fill="none" stroke="#000" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
    </svg>
    """.utf8)

    private static let menuBarOffSVG = Data("""
    <svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 18 18">
      <path d="M9 4.13c-4.54 0-5.77 1.2-5.77 4.71v3.82c0 3.51 1.23 4.71 5.77 4.71s5.77-1.2 5.77-4.71V8.84c0-3.51-1.23-4.71-5.77-4.71ZM9 5.64c1.95 0 3.46.5 3.46 1.19S10.95 8.02 9 8.02s-3.46-.5-3.46-1.19S7.05 5.64 9 5.64Z" fill="#000" fill-rule="evenodd"/>
    </svg>
    """.utf8)

    private static let iconOn: NSImage = renderMenuBarIcon(data: menuBarOnSVG, fallbackSymbol: "homepod.fill")
    private static let iconOff: NSImage = renderMenuBarIcon(data: menuBarOffSVG, fallbackSymbol: "homepod")

    private static func renderMenuBarIcon(data: Data, fallbackSymbol: String) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        guard let vector = NSImage(data: data) else {
            let fallback = NSImage(systemSymbolName: fallbackSymbol, accessibilityDescription: "HushGlow") ?? NSImage()
            fallback.isTemplate = true
            return fallback
        }
        let img = NSImage(size: size, flipped: false) { rect in
            NSGraphicsContext.current?.imageInterpolation = .high
            vector.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "HushGlow"
        return img
    }

    private static func makeMenuBarIcon(lit: Bool) -> NSImage {
        lit ? iconOn : iconOff
    }

    func resume() {
        prefs.hold = nil
        manualChange = false
        engine.evaluate(.resume)
        updateStatusIcon()
    }

    func retry() {
        guard let action = failure else { return }
        if action.explicit { perform(action) } else { engine.evaluate(.retry) }
    }

    func restartMode(_ mode: TriggerMode, resetHold: Bool = true) {
        startup?.cancel()
        startup = nil
        controller.cancel()
        if resetHold {
            prefs.hold = nil
            manualChange = false
        }
        prefs.mode = mode
        failure = nil
        running = nil
        pauseReason = mode == .manual ? .manual : nil
        statusText = mode == .manual ? L10n.tr("pause.manual") : L10n.tr("status.checking_rules")
        engine.start()
        updateStatusIcon()
    }

    func chooseDevice(_ filter: String) {
        prefs.homePodName = filter
        controller.resetCache()
        restartMode(prefs.mode)
    }

    func setHomeNetwork() {
        guard !menu.awaitingNetwork else { return }
        lastNetworkMessage = nil
        menu.awaitingNetwork = true
        menu.refresh()
        engine.network.chooseCurrent { [weak self] ssid in
            guard let self else { return }
            self.menu.awaitingNetwork = false
            guard self.menu.isPresented else { return }
            guard let ssid, !self.engine.network.denied else {
                self.lastNetworkMessage = L10n.tr("alert.network.read_failed")
                self.menu.refresh()
                return
            }
            let saved = self.prefs.homeSSID
            guard saved?.utf8.elementsEqual(ssid.utf8) != true else { self.menu.refresh(); return }
            let alert = NSAlert()
            alert.messageText = L10n.tr(saved == nil ? "alert.network.set_title" : "alert.network.replace_title")
            let name = saved.map { L10n.fmt("alert.network.replace_format", $0, ssid) }
                ?? L10n.fmt("alert.network.set_format", ssid)
            alert.informativeText = name + "\n" + L10n.tr("alert.network.info_suffix")
            alert.addButton(withTitle: L10n.tr(saved == nil ? "alert.network.confirm_set" : "alert.network.confirm_replace"))
            alert.addButton(withTitle: L10n.tr("alert.cancel")).keyEquivalent = "\u{1b}"
            self.menu.confirm(alert) { [weak self] in
                guard let self else { return }
                guard self.prefs.confirmNetwork(ssid, connected: HomeNetwork.ssid) else {
                    self.lastNetworkMessage = L10n.tr("alert.network.changed")
                    self.menu.refresh()
                    return
                }
                self.restartMode(self.prefs.mode, resetHold: false)
            }
        }
    }

    func toggleHideMenuBarIcon() {
        prefs.hideMenuBarIcon.toggle()
        if prefs.hideMenuBarIcon { hideIconNow() } else { showStatusItem() }
    }

    func hideIconNow() {
        menu.close()
        hideStatusItem()
    }

    func toggleLaunchAtLogin() {
        loginError = nil
        do {
            switch SMAppService.mainApp.status {
            case .requiresApproval:
                menu.close()
                SMAppService.openSystemSettingsLoginItems()
            case .enabled: try SMAppService.mainApp.unregister()
            default: try SMAppService.mainApp.register()
            }
        } catch { loginError = L10n.tr("error.login_item") }
        menu.refresh()
    }

    func openPrivacy(_ pane: String) {
        menu.close()
        if pane == "Accessibility" { _ = HomePodController.isAccessibilityTrusted(prompt: true) }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + pane) {
            NSWorkspace.shared.open(url)
        }
    }
}
