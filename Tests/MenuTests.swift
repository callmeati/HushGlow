import Foundation

@main struct MenuTests {
    static func main() {
        var tests = 0
        func check(_ condition: Bool, _ name: String) {
            precondition(condition, name)
            tests += 1
        }
        for manual in [true, false] {
            check(MenuPolicy.switchStyle(confirmed: nil, manual: manual) == .unknown, "Unknown state")
            check(MenuPolicy.switchStyle(confirmed: false, manual: manual) == .off, "Both off states are grey")
            check(MenuPolicy.switchStyle(confirmed: true, manual: manual) == (manual ? .manualOn : .automaticOn), "On color")
        }
        for n in 0...4 { check(MenuPolicy.showDevices(count: n) == (n > 1), "Device count") }
        for hide in [false, true] {
            check(MenuPolicy.revealOnLaunch(hidden: hide, userInitiated: true), "Reveal on open")
            check(MenuPolicy.revealOnLaunch(hidden: hide, userInitiated: false) == !hide, "Login honors preference")
        }
        func open(_ id: AEEventID = kAEOpenApplication) -> NSAppleEventDescriptor {
            NSAppleEventDescriptor(eventClass: kCoreEventClass, eventID: id, targetDescriptor: nil,
                                   returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        }
        check(!MenuPolicy.isInteractiveOpen(nil), "Focus gain is not an explicit launch")
        check(MenuPolicy.isInteractiveOpen(open()), "Explicit launch")
        check(MenuPolicy.isInteractiveOpen(open(kAEReopenApplication)), "Explicit reopen")
        check(!MenuPolicy.isInteractiveOpen(open(kAEOpenDocuments)), "No reveal on unrelated event")
        for key in [keyAELaunchedAsLogInItem, keyAELaunchedAsServiceItem] {
            let event = open()
            event.setParam(NSAppleEventDescriptor(enumCode: key), forKeyword: keyAEPropData)
            check(!MenuPolicy.isInteractiveOpen(event), "Background launches stay hidden")
            let other = open()
            other.setParam(NSAppleEventDescriptor(boolean: true), forKeyword: key)
            check(!MenuPolicy.isInteractiveOpen(other), "Explicit background parameter")
        }
        let domain = "local.HushGlow.Tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let p = Preferences(defaults: defaults)
        check(!p.homeOnly && p.homeSSID == nil && !p.needsFocus, "Opt-ins off by default")
        check(!p.toggleSavedNetwork() && !p.homeOnly, "Do not enable without network")
        for bad in ["", "<redacted>"] {
            check(!p.confirmNetwork(bad, connected: bad), "Invalid network")
        }
        check(!p.confirmNetwork("Home", connected: nil), "Disconnected during confirmation")
        check(p.confirmNetwork("Home", connected: "Home"), "First Wi-Fi confirmed")
        check(p.homeOnly && p.homeSSID == "Home", "Saved Wi-Fi")
        check(p.toggleSavedNetwork() && !p.homeOnly && p.homeSSID == "Home", "Disable without losing saved Wi-Fi")
        check(p.toggleSavedNetwork() && p.homeOnly && p.homeSSID == "Home", "Restore saved Wi-Fi")
        check(!p.confirmNetwork("Studio", connected: "Airport") && p.homeSSID == "Home", "Roam while confirming")
        check(!p.confirmNetwork("Café", connected: "Cafe\u{301}") && p.homeSSID == "Home", "SSID comparison is byte exact")
        check(p.confirmNetwork("Studio", connected: "Studio") && p.homeSSID == "Studio" && p.homeOnly, "Replace Wi-Fi")
        p.forgetNetwork()
        check(!p.homeOnly && p.homeSSID == nil, "Forget also disables restriction")
        p.mode = .sleepFocus
        p.hideMenuBarIcon = true
        p.migrateLegacyMode()
        check(p.mode == .appearance && p.sleepPriority && p.needsFocus && p.hideMenuBarIcon, "Legacy migration")
        p.mode = .manual
        p.migrateLegacyMode()
        check(!p.needsFocus && p.mode == .manual, "Manual mode cannot enable watcher")
        print("PASS",tests,"menu policy, launch and preference assertions")
    }
}
