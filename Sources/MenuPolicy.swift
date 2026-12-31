import Foundation

enum SwitchStyle: Equatable {
    case unknown, off, automaticOn, manualOn
}

enum MenuPolicy {
    static func switchStyle(confirmed: Bool?, manual: Bool) -> SwitchStyle {
        guard let confirmed else { return .unknown }
        return confirmed ? (manual ? .manualOn : .automaticOn) : .off
    }

    static func showDevices(count: Int) -> Bool { count > 1 }

    static func revealOnLaunch(hidden: Bool, userInitiated: Bool) -> Bool {
        !hidden || userInitiated
    }

    static func isInteractiveOpen(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == kCoreEventClass,
              event.eventID == kAEOpenApplication || event.eventID == kAEReopenApplication else { return false }
        let data = event.paramDescriptor(forKeyword: keyAEPropData)
        for key in [keyAELaunchedAsLogInItem, keyAELaunchedAsServiceItem] {
            if event.paramDescriptor(forKeyword: key) != nil || data?.enumCodeValue == key ||
                data?.forKeyword(key) != nil { return false }
        }
        return true
    }
}
