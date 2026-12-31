import Cocoa
import ServiceManagement

enum MenuPage { case main, settings, schedule, devices, network, advanced }

struct MenuRow {
    var title: String
    var enabled: Bool
    var checked: Bool?
    var child: MenuPage?
    var symbol: String?
    var shortcut: String?
    var help: String?
    var glow: SwitchStyle?
    var action: ((AppDelegate) -> Void)?

    init(_ title: String, enabled: Bool = true, checked: Bool? = nil, child: MenuPage? = nil,
         symbol: String? = nil, shortcut: String? = nil, help: String? = nil, glow: SwitchStyle? = nil,
         action: ((AppDelegate) -> Void)? = nil) {
        self.title = title
        self.enabled = enabled && (action != nil || child != nil)
        self.checked = checked
        self.child = child
        self.symbol = symbol
        self.shortcut = shortcut
        self.help = help
        self.glow = glow
        self.action = action
    }

    static var divider: Self { Self("") }
    var isLabel: Bool { action == nil && child == nil }
}

extension AppDelegate {
    func menuRows(_ page: MenuPage) -> [MenuRow] {
        let ready = !isWorking && !menu.awaitingNetwork
        let devices = controller.discovered
        let multiple = MenuPolicy.showDevices(count: devices.count)
        func back(_ title: String) -> [MenuRow] {
            [MenuRow(title, symbol: "chevron.left") { $0.menu.navigate(.settings) }, .divider]
        }
        switch page {
        case .main:
            let trusted = HomePodController.isAccessibilityTrusted()
            let style = MenuPolicy.switchStyle(confirmed: confirmed, manual: manual)
            let lastConfirmedKey: String
            switch (manual, style == .off) {
            case (true, true): lastConfirmedKey = "menu.help.last_confirmed_manual_off"
            case (true, false): lastConfirmedKey = "menu.help.last_confirmed_manual_on"
            case (false, true): lastConfirmedKey = "menu.help.last_confirmed_auto_off"
            case (false, false): lastConfirmedKey = "menu.help.last_confirmed_auto_on"
            }
            let help = isWorking ? statusText : (style == .unknown ? L10n.tr("menu.help.unknown") : L10n.tr(lastConfirmedKey))
            var rows = [MenuRow("Sound Glow", enabled: ready && trusted, help: help, glow: style) { app in
                app.menu.navigate(.main)
                if let actual = app.confirmed { app.perform(.manual(!actual)) }
                else { app.perform(.read) }
            }, .divider]
            if !trusted {
                rows.append(MenuRow(L10n.tr("menu.grant_accessibility"), symbol: "hand.raised") { $0.openPrivacy("Accessibility") })
            }
            if prefs.needsFocus && !TriggerEngine.hasFullDiskAccessForFocus() {
                rows.append(MenuRow(L10n.tr("menu.grant_focus"), symbol: "lock") { $0.openPrivacy("AllFiles") })
            } else if prefs.needsFocus && pauseReason == .focusUnavailable && (failure == nil || !trusted) {
                rows.append(MenuRow(TriggerEngine.PauseReason.focusUnavailable.message))
            }
            if failure != nil && trusted {
                rows.append(MenuRow(statusText))
                rows.append(MenuRow(L10n.tr("menu.retry"), enabled: ready, symbol: "arrow.clockwise") { $0.retry() })
                if !multiple && !prefs.homePodName.isEmpty && controller.lastKnownState == nil {
                    rows.append(MenuRow(L10n.tr("menu.reset_device"), enabled: ready, symbol: "homepod") { $0.chooseDevice("") })
                }
            }
            if manual && prefs.mode != .manual {
                rows.append(MenuRow(L10n.tr("menu.restore_auto"), enabled: ready, symbol: "arrow.counterclockwise") {
                    $0.menu.navigate(.main)
                    $0.resume()
                })
            }
            rows.append(MenuRow(L10n.tr("menu.sync_now"), enabled: ready && trusted && prefs.mode != .manual,
                symbol: "arrow.triangle.2.circlepath", shortcut: "r",
                help: L10n.tr("menu.sync_now.help")) {
                    $0.menu.navigate(.main)
                    $0.perform(.sync)
                })
            rows.append(MenuRow(L10n.tr("menu.settings"), child: .settings, symbol: "gearshape"))
            rows.append(.divider)
            rows.append(MenuRow(L10n.tr("menu.quit"), symbol: "power", shortcut: "q") { _ in NSApp.terminate(nil) })
            return rows

        case .settings:
            let saved = prefs.homeSSID != nil
            var rows: [MenuRow] = [
                MenuRow(L10n.tr("menu.section.auto_mode")),
                MenuRow(L10n.tr("menu.mode.appearance"), enabled: ready, checked: prefs.mode == .appearance,
                        help: L10n.tr("menu.mode.appearance.help")) { $0.restartMode(.appearance) },
                MenuRow(L10n.tr("menu.mode.schedule"), enabled: ready, checked: prefs.mode == .schedule, child: .schedule),
                MenuRow(L10n.tr("menu.mode.manual"), enabled: ready, checked: prefs.mode == .manual) { $0.restartMode(.manual) },
                .divider,
                MenuRow(L10n.tr("menu.defer_fullscreen"), enabled: ready, checked: prefs.deferInFullScreen,
                        help: L10n.tr("menu.defer_fullscreen.help")) {
                    $0.prefs.deferInFullScreen.toggle()
                    $0.restartMode($0.prefs.mode, resetHold: false)
                },
                MenuRow(L10n.tr("menu.wait_idle"), enabled: ready, checked: prefs.waitForIdle,
                        help: L10n.tr("menu.wait_idle.help")) {
                    $0.prefs.waitForIdle.toggle()
                    $0.restartMode($0.prefs.mode, resetHold: false)
                },
                MenuRow(L10n.tr("menu.keep_manual"), enabled: ready, checked: prefs.keepManual,
                        help: L10n.tr("menu.keep_manual.help")) {
                    $0.prefs.keepManual.toggle()
                    if !$0.prefs.keepManual && $0.manual { $0.resume() }
                    else { $0.menu.refresh() }
                },
                .divider,
                MenuRow(L10n.tr("menu.home_wifi_only"), enabled: ready, checked: prefs.homeOnly,
                        help: L10n.tr("menu.home_wifi_only.help")) {
                    if $0.prefs.toggleSavedNetwork() {
                        $0.lastNetworkMessage = nil
                        $0.restartMode($0.prefs.mode, resetHold: false)
                    } else { $0.setHomeNetwork() }
                }
            ]
            if saved { rows.append(MenuRow(L10n.tr("menu.home_network"), child: .network)) }
            else { rows += networkFeedback() }
            if multiple { rows.append(MenuRow(L10n.tr("menu.devices"), child: .devices)) }
            let login = SMAppService.mainApp.status
            rows += [.divider,
                MenuRow(L10n.tr(login == .requiresApproval ? "menu.login.approve" : "menu.login.enable"),
                        checked: login == .enabled) { $0.toggleLaunchAtLogin() }]
            if let loginError { rows.append(MenuRow(loginError)) }
            rows.append(MenuRow(L10n.tr("menu.hide_icon"), checked: prefs.hideMenuBarIcon,
                                help: L10n.tr("menu.hide_icon.help")) { $0.toggleHideMenuBarIcon() })
            if prefs.hideMenuBarIcon { rows.append(MenuRow(L10n.tr("menu.hide_now")) { $0.hideIconNow() }) }
            rows.append(MenuRow(L10n.tr("menu.advanced"), child: .advanced))
            return rows

        case .advanced:
            return back(L10n.tr("menu.advanced")) + [
                MenuRow(L10n.tr("menu.sleep_priority"), enabled: ready, checked: prefs.sleepPriority,
                        help: L10n.tr("menu.sleep_priority.help")) {
                    $0.prefs.sleepPriority.toggle()
                    $0.restartMode($0.prefs.mode, resetHold: false)
                }
            ]

        case .devices:
            guard multiple else { return back(L10n.tr("menu.devices")) }
            let target = prefs.homePodName
            let selected = devices.filter { $0.matches(target) }
            return back(L10n.tr("menu.devices")) + devices.map { device in
                let unique = devices.filter { $0.matches(device.identity) }.count == 1
                return MenuRow(device.displayName, enabled: ready && unique,
                               checked: selected.count == 1 && selected.first == device,
                               help: unique ? device.displayName : L10n.tr("menu.device.duplicate_help")) {
                    $0.chooseDevice(device.identity)
                }
            }

        case .network:
            guard let saved = prefs.homeSSID else { return back(L10n.tr("menu.home_network")) }
            let current = HomeNetwork.ssid
            let gate = NetworkGate.evaluate(enabled: prefs.homeOnly, saved: saved, connected: current)
            var rows = back(L10n.tr("menu.home_network")) + [MenuRow(L10n.fmt("menu.network.saved_format", saved))]
            if prefs.mode != .manual {
                if gate == .away { rows.append(MenuRow(L10n.tr("menu.network.away"))) }
                if gate == .unknown { rows.append(MenuRow(L10n.tr("menu.network.unknown"))) }
            }
            rows += networkFeedback()
            let different = current.map { !$0.utf8.elementsEqual(saved.utf8) } ?? false
            rows.append(MenuRow(L10n.tr("menu.network.use_current"), enabled: ready && different) { $0.setHomeNetwork() })
            rows.append(MenuRow(L10n.tr("menu.network.clear"), enabled: ready) {
                $0.prefs.forgetNetwork()
                $0.lastNetworkMessage = nil
                $0.menu.navigate(.settings)
                $0.restartMode($0.prefs.mode, resetHold: false)
            })
            return rows

        case .schedule:
            return back(L10n.tr("menu.mode.schedule"))
        }
    }

    private func networkFeedback() -> [MenuRow] {
        if menu.awaitingNetwork { return [MenuRow(L10n.tr("menu.network.reading"))] }
        var rows: [MenuRow] = []
        if let lastNetworkMessage { rows.append(MenuRow(lastNetworkMessage)) }
        if (prefs.homeSSID != nil || lastNetworkMessage != nil) && engine.network.denied {
            rows.append(MenuRow(L10n.tr("menu.network.grant_location")) { $0.openPrivacy("LocationServices") })
        }
        return rows
    }
}
