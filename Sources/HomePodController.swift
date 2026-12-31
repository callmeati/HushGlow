import Cocoa
import ApplicationServices

enum ToggleResult {
    case changed(Bool)
    case alreadyAtTarget(Bool)
    case deferredFullScreen
    case deferredIdle(TimeInterval)
    case reevaluate
    case missingAccessibility
    case failed(String)
}

final class HomePodController {
    private static let homeID = "com.apple.Home"
    private static let homeURL = URL(fileURLWithPath: "/System/Applications/Home.app")
    private static let glowID = "AccessoryDetails.root.display.touchAndVisualization.mediaVisualizer.visualization"
    private static let panelID = "AccessoryControl.SheetView"
    private let queue = DispatchQueue(label: "com.local.HashGlow.ax", qos: .userInitiated)
    private let lock = NSLock()
    private var state: Bool?
    private var devices: [Device] = []
    var discovered: [Device] { lock.withLock { devices } }
    private var revision = 0
    // Only the serial AX queue touches these fields.
    private var executing = 0
    private var confirmedAt: Double?
    private var selected: Device?
    private var current: Bool { lock.withLock { executing == revision } }
    private var owned: NSRunningApplication?
    private var pendingQuit: DispatchWorkItem?
    private var lastWrite: Double?
    var lastKnownState: Bool? { lock.withLock { state } }

    static func isAccessibilityTrusted(prompt: Bool = false) -> Bool {
        if !prompt { return AXIsProcessTrusted() }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    func cancel() { lock.withLock { revision += 1 } }

    func resetCache() {
        lock.withLock { state = nil; revision += 1 }
        queue.async { [self] in selected = nil; confirmedAt = nil }
    }

    func setSoundGlow(_ desired: Bool, isManual: Bool = false, completion: ((ToggleResult) -> Void)? = nil) {
        submit(desired, isManual: isManual, completion: completion)
    }

    // The unknown-position switch can request a read without guessing an initial state.
    func readSoundGlow(completion: @escaping (ToggleResult) -> Void) {
        submit(nil, isManual: true, completion: completion)
    }

    private func submit(_ desired: Bool?, isManual: Bool, completion: ((ToggleResult) -> Void)?) {
        let request = lock.withLock { revision += 1; return revision }
        queue.async { [self] in
            executing = request
            guard current else { return }
            let result = run(desired, manual: isManual)
            lock.withLock {
                guard request == revision else { return }
                switch result {
                case .changed(let on), .alreadyAtTarget(let on): state = on
                case .failed, .missingAccessibility: state = nil
                default: break
                }
            }
            DispatchQueue.main.async { [self] in
                guard lock.withLock({ request == revision }) else { return }
                completion?(result)
            }
        }
    }

    private var now: Double { ProcessInfo.processInfo.systemUptime }

    private func gate(_ desired: Bool, manual: Bool, checkFullScreen: Bool = true) -> ToggleResult? {
        guard !manual else { return nil }
        let p = Preferences.shared
        guard HomeNetwork.gate.permitsAutomatic, TriggerEngine.rule?.desired == desired,
              current else { return .reevaluate }
        if checkFullScreen, p.deferInFullScreen, isFrontmostWindowFullScreen() { return .deferredFullScreen }
        if p.waitForIdle {
            let remaining = AutomationRules.minimumIdle - Self.idleTime()
            if remaining > 0 { return .deferredIdle(remaining) }
        }
        return nil
    }

    static func idleTime() -> TimeInterval {
        let events: [CGEventType] = [.keyDown, .keyUp, .flagsChanged, .mouseMoved, .scrollWheel,
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown,
            .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        return events.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
    }

    private func run(_ desired: Bool?, manual: Bool) -> ToggleResult {
        guard Self.isAccessibilityTrusted() else { return .missingAccessibility }
        if !manual, let desired, let stamp = confirmedAt, now - stamp < 1, lastKnownState == desired {
            return .alreadyAtTarget(desired)
        }
        if let desired, let stop = gate(desired, manual: manual) { return stop }
        let target = Preferences.shared.homePodName.trimmingCharacters(in: .whitespacesAndNewlines)
        // A new Home process can briefly return the pre-write value. Only space
        // consecutive requests after an actual write. Never hold focus to do so.
        if let stamp = lastWrite {
            // A live sheet reflects the previous write immediately. Allow Home
            // to commit a reversal, but don't stall a read of that same value.
            let settle = runningHome() == nil ? 4.5 : (lastKnownState == desired ? 0 : 1.2)
            let remaining = stamp + settle - now
            if remaining > 0 { pause(remaining) }
        }
        guard current else { return .failed(L10n.tr("error.mode_changed")) }
        let running = runningHome()
        if running == nil { openHome(active: false, hide: true) }
        // Finish acquiring an in-flight launch even on cancellation so defer can clean it up.
        guard let home = wait(3, finish: true, { self.runningHome() }) else { return .failed(L10n.tr("error.cannot_launch_home")) }
        if running == nil { owned = home }
        if owned != home || (running != nil && !home.isHidden) { owned = nil }
        pendingQuit?.cancel()
        let restoreHidden = home.isHidden || owned != nil
        let startingFront = NSWorkspace.shared.frontmostApplication
        let app = AXUIElementCreateApplication(home.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.45)
        var activated = false
        var minimized: AXUIElement?
        var openedPanel: AXUIElement?
        var openedDetails: AXUIElement?
        defer {
            // Return focus before any teardown. Never reopen another app by URL.
            if activated && home.isActive {
                if let previous = startingFront, previous != home, !previous.isTerminated,
                   !previous.isHidden {
                    _ = previous.activate(options: [])
                }
                if restoreHidden { _ = home.hide() }
            }
            if let win = minimized, activated || !home.isActive {
                AXUIElementSetAttributeValue(win, "AXMinimized" as CFString, kCFBooleanTrue)
            }
            if owned == home {
                // A switch away during navigation cancels the operation. Clean up
                // the window we launched without stealing focus back.
                if activated && !home.isActive && !home.isHidden { _ = home.hide() }
                quitLater(home)
            } else {
                // Only dismiss views we opened, and only if still on the same page.
                if let win = openedDetails, let page = sheet(win), findGlow(page) != nil,
                   let close = first(page, { self.id($0) == "AccessoryDetails.Close" }) {
                    _ = press(close)
                }
                if let win = openedPanel, sheet(win) == nil,
                   let panel = first(win, { self.id($0) == Self.panelID && self.role($0) == "AXGroup" }) {
                    _ = AXUIElementPerformAction(panel, kAXCancelAction as CFString)
                }
            }
        }

        func windows() -> [AXUIElement]? {
            guard let list = attr(app, "AXWindows") as? [AXUIElement], !list.isEmpty else { return nil }
            return list
        }
        guard current else { return .failed(L10n.tr("error.mode_changed")) }
        if running != nil && windows() == nil { openHome(active: false, hide: restoreHidden) }
        guard let (win, entry) = wait(4, interval: 0.035, { () -> (AXUIElement, Entry)? in
            guard let list = windows() else { return nil }
            guard list.count == 1 else { return (list[0], .ambiguous) }
            return self.locate(list[0], target: target).map { (list[0], $0) }
        }) else { return .failed(L10n.tr("error.homepod_not_found")) }
        guard current else { return .failed(L10n.tr("error.mode_changed")) }
        var settings: AXUIElement?
        var toggle: AXUIElement?
        let device: Device
        switch entry {
        case .ambiguous: return .failed(L10n.tr("error.ambiguous_homepod"))
        case .tile(let tile, let action, let candidate):
            device = candidate
            guard id(tile) == candidate.key, current else { return .failed(L10n.tr("error.target_changed")) }
            guard AXUIElementPerformAction(tile, action as CFString) == .success else {
                return .failed(L10n.tr("error.cannot_open_panel"))
            }
            let presented = now
            settings = wait(3, interval: 0.02) { self.settingsButton(win, expected: candidate.label) }
            openedPanel = win
            // The control is exposed before the presentation animation finishes.
            // Absorb this portion while Home is still hidden.
            let transition = restoreHidden ? 0.30 : 0.70
            pause(presented + transition - now)
            // A visible window can replace its controls at the end of the animation.
            if !restoreHidden { settings = settingsButton(win, expected: device.label) ?? settings }
            guard settings != nil else { return .failed(L10n.tr("error.settings_not_found")) }
        case .control(let button, let candidate):
            device = candidate
            settings = button
        case .details(let element, let candidate):
            device = candidate
            toggle = element
        }
        guard current else { return .failed(L10n.tr("error.mode_changed")) }
        if let el = toggle, let actual = read(el), desired == nil || actual == desired {
            confirmedAt = now
            return .alreadyAtTarget(actual)
        }

        // Activate only after resolving the Catalyst control that needs the foreground.
        if let desired, let stop = gate(desired, manual: manual) { return stop }
        guard NSWorkspace.shared.frontmostApplication == startingFront else { return .failed(L10n.tr("error.front_app_changed")) }
        if (attr(win, "AXMinimized") as? NSNumber)?.boolValue == true {
            minimized = win
            AXUIElementSetAttributeValue(win, "AXMinimized" as CFString, kCFBooleanFalse)
        }
        guard current else { return .failed(L10n.tr("error.mode_changed")) }
        if !home.isActive {
            activated = true
            openHome(active: true, hide: false)
            guard wait(0.6, finish: true, { home.isActive ? true : nil }) != nil else {
                return .failed(L10n.tr("error.cannot_activate_home"))
            }
        }

        // NSRunningApplication.isActive precedes Catalyst accepting AXPress.
        if activated {
            // Reopening an existing settings sheet needs a longer focus transition.
            pause(settings == nil ? 0.45 : (restoreHidden ? 0.022 : 0.075))
        }
        if let button = settings {
            openedDetails = win
            toggle = openDetails(win, button, home, expected: device.label)
            if toggle == nil && !home.isActive { return .failed(L10n.tr("error.front_app_changed")) }
        }
        if settings == nil { toggle = glow(win) ?? toggle }
        guard let el = toggle, isGlow(el) else { return .failed(L10n.tr("error.glow_switch_not_found")) }
        guard current, matchesDetails(win, expected: device.label), let before = read(el) else {
            return .failed(L10n.tr("error.ambiguous_homepod"))
        }
        selected = device
        guard let desired, before != desired else {
            confirmedAt = now
            return .alreadyAtTarget(before)
        }
        guard home.isActive, enabled(el) else { return .failed(L10n.tr("error.glow_unavailable")) }
        if let stop = gate(desired, manual: manual, checkFullScreen: false) { return stop }
        guard current else { return .failed(L10n.tr("error.mode_changed")) }
        let result = press(el)
        guard result == .success || result == .cannotComplete else { return .failed(L10n.tr("error.toggle_failed")) }
        // Never toggle twice on an uncertain response. Catalyst may rebuild the row.
        lastWrite = now
        let confirmed = wait(0.85) { () -> Bool? in
            if self.read(el) == desired { return true }
            guard home.isActive else { return false }
            if let fresh = self.glow(win), self.read(fresh) == desired { return true }
            return nil
        }
        guard confirmed == true else { return .failed(L10n.tr("error.toggle_failed")) }
        confirmedAt = now
        return .changed(desired)
    }

    private func openDetails(_ win: AXUIElement, _ button: AXUIElement, _ home: NSRunningApplication, expected: String) -> AXUIElement? {
        guard current, home.isActive else { return nil }
        let start = now
        var seen = sheet(win) != nil
        if !seen && current { _ = press(button) }
        var retries = [start + 0.36, start + 0.98]
        repeat {
            guard current, home.isActive else { return nil }
            if let page = sheet(win) {
                seen = true
                if let el = findGlow(page), read(el) != nil, enabled(el) { return el }
            }
            // A successful AXPress can be ignored during a transition. Retry only
            // navigation, using a fresh handle while the same panel is still present.
            if !seen, let due = retries.first, now >= due, sheet(win) == nil {
                retries.removeFirst()
                if let fresh = settingsButton(win, expected: expected), sheet(win) == nil, home.isActive,
                   first(win, isGlow) == nil {
                    if current { _ = press(fresh) }
                }
            }
            Thread.sleep(forTimeInterval: 0.006)
            // Other Home builds can nest the details view inside a group.
            if now - start > 0.65, !seen, let el = first(win, isGlow), enabled(el), read(el) != nil {
                return el
            }
        } while now - start < 2.1
        return nil
    }

    // MARK: - Resolve only semantic targets in the current Home window
    struct Device: Equatable {
        let key: String
        let label: String
        let filter: String

        var identity: String { String(key.dropLast("-TileCell".count)) }
        var displayName: String {
            let suffix = "-" + label
            guard identity.hasSuffix(suffix) else { return label }
            let room = identity.dropLast(suffix.count)
            return room.isEmpty || room == label ? label : "\(room) · \(label)"
        }

        func matches(_ target: String) -> Bool {
            if target.isEmpty {
                return label.localizedCaseInsensitiveContains("HomePod") || key.localizedCaseInsensitiveContains("HomePod")
            }
            return label.caseInsensitiveCompare(target) == .orderedSame ||
                key.caseInsensitiveCompare(target + "-TileCell") == .orderedSame
        }
    }

    private enum Entry {
        case tile(AXUIElement, String, Device)
        case control(AXUIElement, Device)
        case details(AXUIElement, Device)
        case ambiguous
    }

    private func locate(_ win: AXUIElement, target: String) -> Entry? {
        // Do not infer the target from whichever settings page happens to be open.
        let known = selected.flatMap { $0.filter == target ? $0 : nil }
        if let page = sheet(win) {
            guard let el = findGlow(page), read(el) != nil else { return nil }
            guard let known, matchesDetails(win, expected: known.label) else { return .ambiguous }
            return .details(el, known)
        }
        let (candidates, panel) = inspectGrid(win, filter: target)
        if panel == nil {
            let matches = candidates.filter { candidate in
                let d = candidate.0
                return d.matches(target) && (known == nil || known == d)
            }
            if matches.count > 1 { return .ambiguous }
            guard let (device, tile, more) = matches.first else { return nil }
            return .tile(tile, more, device)
        }
        guard let panel else { return nil }
        guard let known else { return .ambiguous }
        if isGlow(panel), read(panel) != nil, matchesDetails(win, expected: known.label) {
            return .details(panel, known)
        }
        guard let button = settingsButton(win, expected: known.label) else { return nil }
        return .control(button, known)
    }

    private typealias Candidate = (Device, AXUIElement, String)

    /// Grid discovery only inspects AX attributes. Never press a tile (play/pause).
    private func inspectGrid(_ win: AXUIElement, filter: String) -> ([Candidate], AXUIElement?) {
        var candidates = [Candidate]()
        let panel = first(win) { el in
            let key = self.id(el)
            if key == Self.panelID || key == Self.glowID { return true }
            guard key.hasSuffix("-TileCell"), let desc = self.attr(el, "AXDescription") as? String,
                  let label = desc.components(separatedBy: CharacterSet(charactersIn: ",，")).first else { return false }
            let device = Device(key: key, label: label.trimmingCharacters(in: .whitespaces), filter: filter)
            guard !device.label.isEmpty, device.matches("") || device.matches(filter),
                  let more = self.actions(el).first(where: {
                      $0.contains("更多控制") || $0.localizedCaseInsensitiveContains("More Controls")
                  }) else { return false }
            candidates.append((device, el, more))
            return false
        }
        if panel == nil { lock.withLock { devices = candidates.map { $0.0 } } }
        return (candidates, panel)
    }

    private func settingsButton(_ win: AXUIElement, expected: String) -> AXUIElement? {
        var nameMatches = false
        var button: AXUIElement?
        _ = first(win) {
            guard self.id($0) == Self.panelID else { return false }
            let description = self.attr($0, "AXDescription") as? String
            let title = self.attr($0, "AXTitle") as? String
            let value = self.attr($0, "AXValue") as? String
            let label = [description, title].compactMap { $0 }.first { !$0.isEmpty } ?? ""
            let text = [description, value, title].compactMap { $0 }.first { !$0.isEmpty } ?? ""
            switch self.role($0) {
            case "AXStaticText" where text == expected: nameMatches = true
            case "AXButton" where ["设置", "設定", "Settings", "Accessory Settings"].contains(label) && self.enabled($0):
                button = $0
            default: break
            }
            return nameMatches && button != nil
        }
        return nameMatches ? button : nil
    }

    private func matchesDetails(_ win: AXUIElement, expected: String) -> Bool {
        let page = sheet(win) ?? win
        guard let field = first(page, { self.role($0) == "AXTextField" }) else { return false }
        return attr(field, "AXValue") as? String == expected
    }

    private func sheet(_ win: AXUIElement) -> AXUIElement? {
        children(win).last { self.role($0) == "AXSheet" }
    }

    private func glow(_ win: AXUIElement) -> AXUIElement? {
        if let sheet = sheet(win) { return findGlow(sheet) }
        return first(win, isGlow)
    }

    private func isGlow(_ el: AXUIElement) -> Bool {
        id(el) == Self.glowID && ["AXCheckBox", "AXSwitch"].contains(role(el))
    }

    private func findGlow(_ root: AXUIElement) -> AXUIElement? {
        // Fast path for the current Home layout. An index alone never warrants a press.
        var node = root
        for i in [0, 0, 1, 0, 0, 6, 0] {
            let parts = children(node)
            guard parts.indices.contains(i) else { break }
            node = parts[i]
        }
        return isGlow(node) ? node : first(root, isGlow)
    }

    private func read(_ el: AXUIElement) -> Bool? {
        guard let value = attr(el, "AXValue") else { return nil }
        if let n = value as? NSNumber {
            if n == 1 { return true }
            if n == 0 { return false }
        }
        if let s = value as? String {
            switch s.lowercased() {
            case "1", "true": return true
            case "0", "false": return false
            default: break
            }
        }
        return nil
    }

    // MARK: - Home lifecycle
    private func runningHome() -> NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: Self.homeID).first
    }

    private func openHome(active: Bool, hide: Bool) {
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = active
        cfg.hides = hide
        cfg.addsToRecentItems = false
        let sem = DispatchSemaphore(value: 0)
        NSWorkspace.shared.openApplication(at: Self.homeURL, configuration: cfg) { _, _ in sem.signal() }
        _ = sem.wait(timeout: .now() + (active ? 0.8 : 4))
    }

    private func quitLater(_ home: NSRunningApplication) {
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.owned == home else { return }
            self.owned = nil
            if !home.isTerminated && home.isHidden && !home.isActive { _ = home.terminate() }
        }
        pendingQuit = item
        queue.asyncAfter(deadline: .now() + 1.2, execute: item)
    }

    private func attr(_ el: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, key as CFString, &value) == .success ? value : nil
    }
    private func id(_ el: AXUIElement) -> String { attr(el, "AXIdentifier") as? String ?? "" }
    private func role(_ el: AXUIElement) -> String { attr(el, "AXRole") as? String ?? "" }
    private func enabled(_ el: AXUIElement) -> Bool { (attr(el, "AXEnabled") as? NSNumber)?.boolValue == true }
    private func press(_ el: AXUIElement) -> AXError { AXUIElementPerformAction(el, kAXPressAction as CFString) }
    private func actions(_ el: AXUIElement) -> [String] {
        var list: CFArray?
        guard AXUIElementCopyActionNames(el, &list) == .success else { return [] }
        return list as? [String] ?? []
    }
    private func children(_ el: AXUIElement) -> [AXUIElement] { attr(el, "AXChildren") as? [AXUIElement] ?? [] }
    private func first(_ el: AXUIElement, depth: Int = 0, _ match: (AXUIElement) -> Bool) -> AXUIElement? {
        if depth > 28 { return nil }
        if match(el) { return el }
        for child in children(el) {
            if let result = first(child, depth: depth + 1, match) { return result }
        }
        return nil
    }
    private func wait<T>(_ seconds: Double, interval: Double = 0.006, finish: Bool = false, _ check: () -> T?) -> T? {
        let deadline = now + seconds
        repeat {
            guard finish || current else { return nil }
            if let value = check() { return value }
            Thread.sleep(forTimeInterval: interval)
        } while now < deadline
        return nil
    }

    private func pause(_ duration: Double) {
        let deadline = now + duration
        while current {
            let remaining = deadline - now
            if remaining <= 0 { return }
            Thread.sleep(forTimeInterval: min(0.05, remaining))
        }
    }

    private func isFrontmostWindowFullScreen() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Self.homeID else { return false }
        let appEl = AXUIElementCreateApplication(front.processIdentifier)
        if let focused = attr(appEl, kAXFocusedWindowAttribute), CFGetTypeID(focused) == AXUIElementGetTypeID() {
            if let fs = attr(focused as! AXUIElement, "AXFullScreen") as? NSNumber, fs.boolValue {
                return true
            }
        }
        return false
    }

}
