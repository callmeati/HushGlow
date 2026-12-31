import Cocoa

final class HomePodController {
    var devices: [Device] = []
    var reads = 0
    var writes = [Bool]()
    var lastKnownState: Bool?
    var discovered: [Device] { devices }
    func cancel() {}
    func resetCache() { lastKnownState = nil }
    static func isAccessibilityTrusted(prompt: Bool = false) -> Bool { true }
    func setSoundGlow(_ desired: Bool, isManual: Bool, completion: (ToggleResult) -> Void) {
        writes.append(desired)
        lastKnownState = desired
        completion(.changed(desired))
    }
    func readSoundGlow(completion: (ToggleResult) -> Void) {
        reads += 1
        lastKnownState = true
        completion(.alreadyAtTarget(true))
    }
}
