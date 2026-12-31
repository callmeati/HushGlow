import Foundation

@main struct Test {
    static func main() {
        var checks = 0
        func check(_ ok: Bool, _ label: String) {
            if !ok { fatalError(label) }
            checks += 1
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let midnight = Date(timeIntervalSince1970: 1_728_000_000)
        func rule(_ mode: TriggerMode, _ minutes: Int, _ dark: Bool = false, _ sleeping: Bool? = nil,
                  _ priority: Bool = false, _ on: Int = 480, _ off: Int = 1320) -> RuleState? {
            AutomationRules.resolve(mode: mode, dark: dark, sleeping: sleeping, sleepPriority: priority,
                on: on, off: off, at: midnight.addingTimeInterval(Double(minutes * 60)), calendar: cal)
        }
        for m in 0..<1440 {
            let day = (480..<1320).contains(m)
            check(rule(.schedule,m)?.desired == day,"day")
            check(rule(.schedule,m,false,nil,false,1320,480)?.desired == !day,"night")
            check(rule(.schedule,m,true,true,true)?.desired == false,"night override")
            check(rule(.schedule,m,false,false,true)?.desired == day,"restore after sleep")
        }
        check(rule(.schedule,0,false,nil,false,480,480) == nil,"equal times")
        check(rule(.manual,0,false,true,true) == nil,"manual")
        check(rule(.sleepFocus,0) == nil,"unknown sleep")
        check(rule(.appearance,0,false,nil,true) == nil,"unknown priority")
        check(rule(.appearance,0,false,true,true)?.desired == false,"sleep off")
        check(rule(.appearance,0,true,false,true)?.desired == false,"dark after waking")
        check(rule(.appearance,0,false,false,true)?.desired == true,"light after waking")
        let schedule = rule(.schedule,600)!
        let hold = ManualHold(schedule,value:false)
        check(hold.applies(to:schedule,at:midnight.addingTimeInterval(1319*60)),"early")
        check(!hold.applies(to:schedule,at:midnight.addingTimeInterval(1320*60)),"boundary")
        check(!hold.applies(to:schedule,at:midnight.addingTimeInterval(2*86400)),"missed cycle")
        let light = rule(.appearance,0)!
        let manual = ManualHold(light,value:false)
        check(manual.applies(to:light,at:Date()),"manual until event")
        check(!manual.applies(to:rule(.appearance,0,true)!,at:Date()),"manual expires")
        check(!manual.applies(to:rule(.appearance,0,false,true,true)!,at:Date()),"sleep priority")
        check(AutomationRules.skipConfirmed(lastSuccess: midnight, lastValue: true, target: true), "confirmed same target")
        check(!AutomationRules.skipConfirmed(lastSuccess: midnight, lastValue: true, target: false), "new target")
        check(!AutomationRules.skipConfirmed(lastSuccess: nil, lastValue: true, target: true), "no confirmation")
        check(!AutomationRules.skipConfirmed(lastSuccess: midnight, lastValue: nil, target: true), "missing confirmed value")
        let cases: [(Bool, String?, String?, NetworkGate)] = [
            (false,nil,nil,.unrestricted), (true,"a","a",.home), (true,"A","a",.away),
            (true,"a","b",.away), (true,nil,"b",.unknown), (true,"a",nil,.unknown),
            (true,"a","<redacted>",.unknown), (true,"","",.unknown)
        ]
        for (enabled,saved,connected,result) in cases {
            check(NetworkGate.evaluate(enabled:enabled,saved:saved,connected:connected) == result,"network")
        }
        let sleep = #"{"data":[{"storeAssertionRecords":[{"assertionDetails":{"assertionDetailsModeIdentifier":"com.apple.sleep.sleep-mode"}}]}]}"#
        let awake = #"{"data":[{"storeInvalidationRecords":[]}]}"#
        check(TriggerEngine.parseSleepFocusActive(from:Data(sleep.utf8)) == true,"parse sleep")
        check(TriggerEngine.parseSleepFocusActive(from:Data(awake.utf8)) == false,"parse awake")
        check(TriggerEngine.parseSleepFocusActive(from:Data("{".utf8)) == nil,"invalid data")
        print("PASS",checks,"rule assertions")
    }
}
