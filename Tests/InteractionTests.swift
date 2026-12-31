import Cocoa

enum TestNetwork { static var gate: NetworkGate = .unrestricted }

// The actual menu actions and application delegate run with an in-memory
// speaker, no visible surfaces, and a separate user defaults domain.
@main struct InteractionTests {
    static func main() {
        let domain = "HushGlowLocalTest" + String(ProcessInfo.processInfo.processIdentifier)
        defer { UserDefaults.standard.removePersistentDomain(forName: domain) }
        let rootDir = URL(fileURLWithPath: CommandLine.arguments[1]).deletingLastPathComponent().deletingLastPathComponent()
        let zhBundle = Bundle(path: rootDir.appendingPathComponent("Resources/zh-Hans.lproj").path)!
        let enBundle = Bundle(path: rootDir.appendingPathComponent("Resources/en.lproj").path)!
        L10n.bundle = zhBundle

        let app = AppDelegate(), p = app.prefs, pod = app.controller
        var tests = 0
        func check(_ value: Bool, _ detail: String) { precondition(value, detail); tests += 1 }
        func row(_ page: MenuPage, _ title: String) -> MenuRow? {
            app.menuRows(page).first { $0.title == title }
        }
        func tap(_ page: MenuPage, _ title: String) {
            guard let r = row(page, title), r.enabled, let f = r.action else { fatalError("Disabled " + title) }
            f(app)
        }
        func style() -> SwitchStyle? { row(.main, "Sound Glow")?.glow }
        p.mode = .appearance
        check(app.menuRows(.main).map(\.title).filter { !$0.isEmpty } == ["Sound Glow", "立即同步", "设置", "退出 HushGlow"], "Short root menu")
        check(row(.main, "设置")?.child == .settings && row(.settings, "高级设置")?.child == .advanced, "Submenus")
        check(row(.settings, "自定义定时")?.child == .schedule, "Custom schedule")
        check(row(.settings, "睡眠专注期间自动关闭") == nil && row(.advanced, "睡眠专注期间自动关闭")?.checked == false, "Advanced only")
        check(row(.settings,"控制设备") == nil && row(.settings,"家庭网络") == nil, "Unconfigured menu")
        // Exercise real AppKit layout and hit testing in both zh-Hans and en without creating a window.
        for (langName, bundle) in [("zh-Hans", zhBundle), ("en", enBundle)] {
            L10n.bundle = bundle
            for page in [MenuPage.main, .settings, .advanced, .schedule] {
                let root = page == .main
                let rows = app.menuRows(page)
                var minWidth: CGFloat = root ? 233 : 256
                if page == .schedule {
                    let hintWidth = ceil((L10n.tr("schedule.same_time") as NSString)
                        .size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width) + 36
                    minWidth = max(minWidth, hintWidth)
                }
                let width = MenuSurface.preferredWidth(for: rows, main: root, minimum: minWidth)
                let surface = MenuSurface(width: width, rows: rows, presenter: app.menu, main: root)
                if page == .schedule {
                    let form = ScheduleEditor(owner: app, width: width - 12)
                    check(form.apply.isEnabled, "\(langName) Initial schedule")
                    form.end.dateValue = form.start.dateValue
                    form.validate()
                    check(!form.apply.isEnabled, "\(langName) Reject equal times")
                    form.end.dateValue = Date(timeIntervalSinceReferenceDate: 60)
                    form.validate()
                    check(form.apply.isEnabled, "\(langName) Allow overnight schedule")
                    surface.append(form)
                }
                for button in surface.buttons {
                    check(surface.bounds.contains(button.frame), "\(langName) Clipped row")
                    // hitTest takes a point in the non-flipped parent coordinate system.
                    let point = NSPoint(x: button.frame.maxX - 16, y: surface.frame.height - button.frame.midY)
                    check(surface.hitTest(point) === button, "\(langName) Clicking an accessory should activate its row")
                    for label in button.subviews.compactMap({ $0 as? NSTextField }) {
                        check(label.intrinsicContentSize.width <= label.frame.width, "\(langName) Clipped title or shortcut: \(label.stringValue)")
                    }
                }
            }
        }
        // Verify English root menu labels resolve cleanly
        L10n.bundle = enBundle
        check(app.menuRows(.main).map(\.title).filter { !$0.isEmpty } == ["Sound Glow", "Sync Now", "Settings", "Quit HushGlow"], "English root menu")
        L10n.bundle = zhBundle
        check(style() == .unknown, "Cold start")
        tap(.main, "Sound Glow")
        check(pod.reads == 1 && pod.writes.isEmpty && style() == .automaticOn && p.hold == nil, "Initial tap reads only")
        tap(.main, "Sound Glow")
        check(style() == .off && p.hold?.value == false && pod.writes == [false], "Hand off")
        check(row(.main, "恢复自动控制")?.enabled == true, "Restore after manual off")
        tap(.main, "Sound Glow")
        check(style() == .manualOn && pod.writes == [false,true] && p.hold?.value == true, "Hand on")
        tap(.main, "恢复自动控制")
        check(row(.main, "恢复自动控制") == nil && p.hold == nil && style() == .automaticOn, "Restore clears hold")
        tap(.main, "Sound Glow")
        tap(.main, "立即同步")
        check(p.hold == nil && row(.main, "恢复自动控制") == nil && pod.writes.last == TriggerEngine.rule?.desired, "Sync applies rule")
        tap(.settings, "仅手动")
        check(row(.main, "立即同步")?.enabled == false && row(.main, "恢复自动控制") == nil, "Explicit manual mode")
        tap(.main, "Sound Glow")
        check(row(.main, "恢复自动控制") == nil, "No automatic rule in manual mode")
        pod.devices = [.init(key:"卧室-HomePod-TileCell", label:"HomePod", filter:"")]
        check(row(.settings, "控制设备") == nil, "One speaker")
        pod.devices.append(.init(key:"书房-HomePod-TileCell", label:"HomePod", filter:""))
        check(row(.settings, "控制设备")?.child == .devices, "Two speakers")
        tap(.devices, "书房 · HomePod")
        check(p.homePodName == "书房-HomePod" && row(.devices, "书房 · HomePod")?.checked == true && style() == .unknown, "New speaker invalidates previous state")
        pod.devices.append(pod.devices[1])
        check(row(.devices, "书房 · HomePod")?.enabled == false, "Duplicate identity disabled")
        p.confirmNetwork("Home", connected:"Home")
        check(row(.settings, "家庭网络")?.child == .network, "Saved network controls")
        tap(.settings, "仅在家庭 Wi-Fi 下自动调整")
        check(!p.homeOnly && p.homeSSID == "Home" && row(.settings, "家庭网络") != nil, "Wi-Fi saved when disabled")
        p.hideMenuBarIcon = true
        check(row(.settings,"立即收起图标")?.enabled == true, "Temporary reveal")
        app.running = .read
        check(row(.main,"Sound Glow")?.enabled == false && row(.settings,"仅手动")?.enabled == false, "Busy disables conflicts")
        app.running = nil
        app.failure = .read
        check(row(.main,"重试")?.enabled == true && style() == .unknown, "Failure and retry")
        app.pause(.unknownNetwork)
        check(app.failure == nil && app.pauseReason == .unknownNetwork && row(.main, "重试") == nil, "Pause clears stale failure")
        pod.lastKnownState = true
        app.clearTransientPause()
        check(app.pauseReason == nil && app.statusText == L10n.tr("status.glow_on"), "Transient pause clears on status refresh")
        app.running = .automatic(false)
        app.statusText = L10n.tr("status.turning_off")
        app.clearTransientPause()
        check(app.running == nil && app.statusText == L10n.tr("status.glow_on"), "Clear transient pause cancels in-flight automatic sync and restores text")
        app.pauseReason = .focusUnavailable
        app.failure = .sync
        app.clearTransientPause()
        check(app.failure == nil && app.pauseReason == nil && app.confirmed == true && row(.main, "重试") == nil, "Clear transient pause clears stale sync failure")
        app.pause(.manual)
        app.clearTransientPause()
        check(app.pauseReason == .manual && app.statusText == L10n.tr("pause.manual"), "Manual pause preserved on status refresh")
        print("PASS",tests,"menu and action integration assertions")
    }
}
