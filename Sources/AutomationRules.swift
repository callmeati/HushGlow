import Foundation

struct RuleState: Equatable {
    let mode: TriggerMode
    let base: Bool
    let sleepOverride: Bool
    let nextBoundary: Date?
    var desired: Bool { base && !sleepOverride }
    var token: String { "\(mode.rawValue)-\(base)-\(sleepOverride)" }
}

struct ManualHold: Codable, Equatable {
    let token: String
    let until: Date?
    let value: Bool

    init(_ rule: RuleState, value: Bool) {
        token = rule.token
        until = rule.nextBoundary
        self.value = value
    }

    func applies(to rule: RuleState, at date: Date) -> Bool {
        token == rule.token && (until.map { date < $0 } ?? true)
    }
}

enum AutomationRules {
    static let minimumIdle: TimeInterval = 4

    static func resolve(mode: TriggerMode, dark: Bool, sleeping: Bool?, sleepPriority: Bool,
                        on: Int, off: Int, at date: Date, calendar: Calendar = .current) -> RuleState? {
        guard mode != .manual else { return nil }
        if (mode == .sleepFocus || sleepPriority) && sleeping == nil { return nil }
        var boundary: Date?
        let base: Bool
        switch mode {
        case .manual: return nil
        case .sleepFocus: base = sleeping == false
        case .appearance: base = !dark
        case .schedule:
            guard on != off else { return nil }
            let now = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
            base = on < off ? (on..<off).contains(now) : !(off..<on).contains(now)
            let minutes = base ? off : on
            boundary = calendar.nextDate(after: date, matching: DateComponents(hour: minutes / 60,
                minute: minutes % 60, second: 0), matchingPolicy: .nextTime)
        }
        return RuleState(mode: mode, base: base,
            sleepOverride: sleepPriority && mode != .sleepFocus && sleeping == true, nextBoundary: boundary)
    }

    /// Skip redundant automatic syncs whenever the current target has already been confirmed.
    static func skipConfirmed(lastSuccess: Date?, lastValue: Bool?, target: Bool) -> Bool {
        lastSuccess != nil && lastValue == target
    }
}
