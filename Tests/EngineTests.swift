import Cocoa

enum TestNetwork { static var gate: NetworkGate = .unrestricted }
@main struct Integration {
    static func main() throws {
        let domain = "HushGlowLocalTest" + String(ProcessInfo.processInfo.processIdentifier)
        defer { UserDefaults.standard.removePersistentDomain(forName: domain) }
        let prefs = Preferences.shared
        let testDir = URL(fileURLWithPath: CommandLine.arguments[1])
        let file = testDir.appendingPathComponent("Assertions.json")
        func pump(_ t: Double) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }
        func check(_ value: Bool, _ what:String) {
            guard value else { print("FAILED",what); exit(1) }
            print("PASS",what)
        }
        func write(_ text:String) throws { try text.write(to:file,atomically:true,encoding:.utf8) }
        let awake = #"{"data":[{"storeInvalidationRecords":[]}]}"#
        let sleep = #"{"data":[{"storeAssertionRecords":[{"assertionDetails":{"assertionDetailsModeIdentifier":"com.apple.sleep.sleep-mode"}}]}]}"#
        try write(awake)
        let engine = TriggerEngine()
        var writes = [Bool]()
        var pauses = [TriggerEngine.PauseReason]()
        var statusUpdates = 0
        engine.onRequest = { writes.append($0) }
        engine.onPause = { pauses.append($0) }
        engine.onStatus = { statusUpdates += 1 }
        prefs.mode = .schedule
        let m = Calendar.current.component(.hour,from:Date())*60 + Calendar.current.component(.minute,from:Date())
        prefs.onMinutes = (m + 1430) % 1440
        prefs.offMinutes = (m + 10) % 1440
        prefs.sleepPriority = true
        engine.start()
        check(writes == [true],"schedule starts on")
        engine.beginManual()
        engine.finishManual(value:false,hold:true)
        engine.evaluate(.wake)
        check(prefs.hold?.value == false && writes.count == 1, "manual hold survives wake")
        try write(sleep)
        pump(0.55)
        check(writes == [true,false] && prefs.hold == nil,"sleep overrides schedule and releases old hold")
        try write("{")
        pump(0.5)
        check(writes.count == 2,"invalid focus state cannot turn lights on")
        try write(awake)
        pump(0.55)
        check(writes == [true,false,true],"resume underlying schedule after sleep")
        engine.confirmed(true)
        let beforeStatus = statusUpdates
        engine.evaluate(.wake)
        engine.evaluate(.rule)
        engine.evaluate(.network)
        check(writes.count == 3 && statusUpdates == beforeStatus + 3,"confirmed target skips redundant wake/rule/network syncs")
        prefs.homeOnly = true
        TestNetwork.gate = .unknown
        engine.networkChanged()
        check(writes.count == 3 && pauses.last == .unknownNetwork, "wifi blip pauses without writing")
        TestNetwork.gate = .home
        engine.networkChanged()
        pump(3.45)
        check(writes.count == 3, "wifi blip recovery skips sync when confirmed target unchanged")
        TestNetwork.gate = .away
        engine.start()
        engine.evaluate(.rule)
        check(writes.count == 3 && !pauses.isEmpty,"away blocks requests")
        TestNetwork.gate = .home
        engine.networkChanged()
        engine.networkChanged()
        prefs.onMinutes = (m+10)%1440
        prefs.offMinutes = (m+20)%1440
        pump(3.45)
        check(writes == [true,false,true,false],"one fresh target on return")
        engine.deferUntilIdle(0.25)
        prefs.mode = .manual
        engine.start()
        pump(0.45)
        check(writes.count == 4,"manual cancels deferred idle")
        prefs.homeOnly = false
        prefs.sleepPriority = false
        prefs.mode = .schedule
        engine.start()
        let previous = writes.count
        engine.beginManual()
        engine.evaluate(.wake)
        engine.finishManual(value: true, hold: true)
        check(writes.count == previous && prefs.hold?.value == true, "wake during manual cannot overwrite the switch")
        engine.beginManual(readOnly: true)
        engine.finishManual(value: true, hold: false)
        check(prefs.hold?.value == true, "read-only check preserves hold")
        prefs.hold = nil
        engine.evaluate(.resume)
        check(writes.count == previous + 1 && writes.last == false, "resume synchronizes the active schedule")
        engine.beginManual(readOnly: true)
        engine.confirmed(false, clearDeferred: false)
        engine.finishManual(value: false, hold: false)
        let afterRead = writes.count
        engine.evaluate(.wake)
        check(prefs.hold == nil && writes.count == afterRead, "read-only check confirms state without manufacturing hold")
        try FileManager.default.removeItem(at: file)
        print("PASS engine integration")
    }
}
