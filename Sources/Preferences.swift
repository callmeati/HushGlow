import Foundation

enum TriggerMode: String {
    case appearance = "appearance"
    case schedule   = "schedule"
    case sleepFocus = "sleepFocus"
    case manual     = "manual"
}

final class Preferences {
    static let shared = Preferences()
    private let d: UserDefaults
    init(defaults: UserDefaults = .standard) { d = defaults }

    func migrateLegacyMode() {
        guard mode == .sleepFocus else { return }
        sleepPriority = true
        mode = .appearance
        // Old hold tokens describe a different base rule.
        hold = nil
    }

    @discardableResult
    func toggleSavedNetwork() -> Bool {
        guard let homeSSID, !homeSSID.isEmpty, homeSSID != "<redacted>" else { return false }
        homeOnly.toggle()
        return true
    }

    /// A network change while the confirmation is open must not save the wrong SSID.
    @discardableResult
    func confirmNetwork(_ candidate: String, connected: String?) -> Bool {
        guard !candidate.isEmpty, candidate != "<redacted>", let connected,
              candidate.utf8.elementsEqual(connected.utf8) else { return false }
        homeSSID = candidate
        homeOnly = true
        return true
    }

    func forgetNetwork() {
        homeOnly = false
        homeSSID = nil
    }

    var mode: TriggerMode {
        get { TriggerMode(rawValue: d.string(forKey: "mode") ?? "") ?? .appearance }
        set { d.set(newValue.rawValue, forKey: "mode") }
    }

    /// Minutes from midnight (default 08:00 = 480)
    var onMinutes: Int {
        get { d.object(forKey: "onMinutes") != nil ? d.integer(forKey: "onMinutes") : 8 * 60 }
        set { d.set(max(0, min(1439, newValue)), forKey: "onMinutes") }
    }

    /// Minutes from midnight (default 22:00 = 1320)
    var offMinutes: Int {
        get { d.object(forKey: "offMinutes") != nil ? d.integer(forKey: "offMinutes") : 22 * 60 }
        set { d.set(max(0, min(1439, newValue)), forKey: "offMinutes") }
    }

    /// Defer automatic switch when user is in a fullscreen Space (default true)
    var deferInFullScreen: Bool {
        get { d.object(forKey: "deferInFullScreen") != nil ? d.bool(forKey: "deferInFullScreen") : true }
        set { d.set(newValue, forKey: "deferInFullScreen") }
    }

    /// Hide menu bar icon by default (including on login); reopen app via Spotlight/Finder to reveal
    var hideMenuBarIcon: Bool {
        get { d.bool(forKey: "hideMenuBarIcon") }
        set { d.set(newValue, forKey: "hideMenuBarIcon") }
    }

    /// A room-qualified tile key, or the exact name from an earlier installation.
    var homePodName: String {
        get { d.string(forKey: "homePodName") ?? "" }
        set { d.set(newValue, forKey: "homePodName") }
    }

    var waitForIdle: Bool {
        get { d.object(forKey: "waitForIdle") as? Bool ?? true }
        set { d.set(newValue, forKey: "waitForIdle") }
    }

    var keepManual: Bool {
        get { d.object(forKey: "keepManual") as? Bool ?? true }
        set { d.set(newValue, forKey: "keepManual") }
    }

    var sleepPriority: Bool {
        get { d.bool(forKey: "sleepPriority") }
        set { d.set(newValue, forKey: "sleepPriority") }
    }

    var needsFocus: Bool { mode == .sleepFocus || (mode != .manual && sleepPriority) }

    var homeOnly: Bool {
        get { d.bool(forKey: "homeOnly") }
        set { d.set(newValue, forKey: "homeOnly") }
    }

    var homeSSID: String? {
        get { d.string(forKey: "homeSSID") }
        set { d.set(newValue, forKey: "homeSSID") }
    }

    var hold: ManualHold? {
        get { d.data(forKey: "manualHold").flatMap { try? JSONDecoder().decode(ManualHold.self, from: $0) } }
        set { d.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "manualHold") }
    }

    static func formatTime(_ minutes: Int) -> String {
        String(format: "%02d:%02d", (minutes / 60) % 24, minutes % 60)
    }
}
