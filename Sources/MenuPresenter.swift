import Cocoa

/// Both menu levels are nonactivating utility panels. Neither the app nor a
/// window resignation is a dismissal event. Home can own the foreground.
final class MenuPresenter {
    unowned let owner: AppDelegate
    private weak var anchor: NSStatusBarButton?
    private var primary: MenuPanel?
    private var secondary: MenuPanel?
    private var page = MenuPage.main
    private var monitors: [Any] = []
    private var hoverRequest: DispatchWorkItem?
    private var editor: ScheduleEditor?
    private weak var highlighted: MenuButton?
    private var confirming = false
    var awaitingNetwork = false
    var isPresented: Bool { primary != nil }

    init(owner: AppDelegate) { self.owner = owner }

    func show(at button: NSStatusBarButton) {
        guard button.window != nil else { return }
        anchor = button
        button.highlight(true)
        primary = MenuPanel()
        refresh()
        primary?.makeKeyAndOrderFront(nil)
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown), handler: { [weak self] event in
            guard let self, !self.confirming else { return event }
            if event.type == .keyDown { return self.handleKey(event) ? nil : event }
            self.outsideClick()
            return event
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            self?.outsideClick()
        }) { monitors.append(monitor) }
        // If Home took key focus, Escape may now be delivered to another app.
        if HomePodController.isAccessibilityTrusted(),
           let monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard event.keyCode == 53, let self, !self.confirming, !self.awaitingNetwork else { return }
            self.back()
        }) { monitors.append(monitor) }
    }

    private func outsideClick() {
        guard !confirming && !awaitingNetwork && !owner.isWorking else { return }
        let pointer = NSEvent.mouseLocation
        guard ![primary, secondary, anchor?.window].contains(where: { $0?.frame.contains(pointer) == true }) else { return }
        close()
    }

    func close() {
        guard !confirming else { return }
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        hoverRequest?.cancel()
        hoverRequest = nil
        editor = nil
        page = .main
        secondary?.orderOut(nil)
        secondary = nil
        primary?.orderOut(nil)
        primary = nil
        anchor?.highlight(false)
        anchor = nil
    }

    func confirm(_ alert: NSAlert, apply: @escaping () -> Void) {
        guard let panel = secondary ?? primary else { return }
        confirming = true
        alert.beginSheetModal(for: panel) { [weak self] response in
            guard let self else { return }
            self.confirming = false
            if response == .alertFirstButtonReturn { apply() }
            self.refresh()
        }
    }

    func navigate(_ next: MenuPage) {
        guard !confirming, !awaitingNetwork, isPresented, page != next else { return }
        hoverRequest?.cancel()
        page = next
        if page != .schedule { editor = nil }
        if page == .main {
            secondary?.orderOut(nil)
            secondary = nil
            primary?.makeKey()
        } else if secondary == nil { secondary = MenuPanel() }
        refresh()
        secondary?.makeKeyAndOrderFront(nil)
    }

    private func back() {
        switch page {
        case .main: close()
        case .settings: navigate(.main)
        default: navigate(.settings)
        }
    }

    func refresh() {
        guard !confirming, let primary, let anchor, let window = anchor.window, let screen = window.screen else { return }
        if page == .devices && !MenuPolicy.showDevices(count: owner.controller.discovered.count) { page = .settings }
        if page == .network && owner.prefs.homeSSID == nil { page = .settings }
        let area = screen.visibleFrame.insetBy(dx: 5, dy: 5)
        let source = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let top = min(source.minY - 5, area.maxY)
        let mainRows = owner.menuRows(.main)
        let mainWidth = MenuSurface.preferredWidth(for: mainRows, main: true, minimum: 233)
        let left = min(max(source.midX - mainWidth / 2, area.minX), area.maxX - mainWidth)
        let main = MenuSurface(width: mainWidth, rows: mainRows, presenter: self, main: true)
        primary.setFrame(NSRect(x: left, y: top - main.frame.height, width: mainWidth, height: main.frame.height), display: false)
        primary.contentView = main
        primary.invalidateShadow()
        guard let secondary, page != .main else { return }
        main.buttons.first { $0.row.child == .settings }?.hot = true
        // Preserve text selection and edits across unrelated status updates.
        if page == .schedule, let editor {
            editor.validate()
            let subWidth = secondary.frame.width
            let x = left - (subWidth + 5) >= area.minX ? left - (subWidth + 5) : min(left + mainWidth + 5, area.maxX - subWidth)
            let y = max(area.minY, top - 22 - secondary.frame.height)
            secondary.setFrameOrigin(NSPoint(x: x, y: y))
            return
        }
        let subRows = owner.menuRows(page)
        var subMin: CGFloat = 256
        if page == .schedule {
            let hintWidth = ceil((L10n.tr("schedule.same_time") as NSString)
                .size(withAttributes: [.font: NSFont.systemFont(ofSize: 12)]).width) + 36
            subMin = max(subMin, hintWidth)
        }
        let subWidth = MenuSurface.preferredWidth(for: subRows, main: false, minimum: subMin)
        let sub = MenuSurface(width: subWidth, rows: subRows, presenter: self, main: false)
        if page == .schedule {
            let form = ScheduleEditor(owner: owner, width: subWidth - 12)
            sub.append(form)
            editor = form
        }
        let x = left - (subWidth + 5) >= area.minX ? left - (subWidth + 5) : min(left + mainWidth + 5, area.maxX - subWidth)
        let y = max(area.minY, top - 22 - sub.frame.height)
        secondary.setFrame(NSRect(x: x, y: y, width: subWidth, height: sub.frame.height), display: false)
        secondary.contentView = sub
        secondary.invalidateShadow()
    }

    func select(_ row: MenuRow) {
        guard row.enabled && !confirming && !awaitingNetwork else { return }
        if let child = row.child { navigate(child) }
        else { row.action?(owner) }
    }

    func hover(_ button: MenuButton) {
        guard button.isEnabled, !confirming, !awaitingNetwork else { return }
        hoverRequest?.cancel()
        highlight(button)
        if button.row.child == .settings && page == .main {
            let item = DispatchWorkItem { [weak self, weak button] in
                guard let self, let button, self.highlighted === button, self.page == .main else { return }
                self.navigate(.settings)
            }
            hoverRequest = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: item)
        }
    }

    func leave(_ button: MenuButton) {
        if highlighted === button { highlight(nil) }
    }

    private func highlight(_ button: MenuButton?) {
        if let previous = highlighted {
            previous.hot = previous.row.child == .settings && page != .main
        }
        highlighted = button
        button?.hot = true
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard !awaitingNetwork else { return false }
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            if let main = primary?.contentView as? MenuSurface,
               let button = main.buttons.first(where: { $0.row.shortcut == event.charactersIgnoringModifiers?.lowercased() &&
                                                       $0.row.shortcut != nil }) {
                button.invoke()
                return true
            }
            return false
        }
        if event.keyCode == 53 { back(); return true }
        guard page != .schedule, let panel = secondary ?? primary, let surface = panel.contentView as? MenuSurface else {
            return false
        }
        let enabled = surface.buttons.filter(\.isEnabled)
        let index = enabled.firstIndex { $0 === highlighted }
        switch event.keyCode {
        case 123: if page != .main { back() }
        case 124:
            if let index, enabled[index].row.child != nil { enabled[index].invoke() }
            else if page == .main { navigate(.settings) }
        case 125, 126, 48:
            guard !enabled.isEmpty else { return true }
            let down = event.keyCode != 126 && !event.modifierFlags.contains(.shift)
            let next = (index ?? (down ? -1 : 0)) + (down ? 1 : -1)
            highlight(enabled[(next + enabled.count) % enabled.count])
        case 36, 49, 76:
            guard let index else { return false }
            enabled[index].invoke()
        default: return false
        }
        return true
    }
}
