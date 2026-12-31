import Cocoa
import CoreLocation
import CoreWLAN
import Network

enum NetworkGate: Equatable {
    case unrestricted, home, away, unknown
    var permitsAutomatic: Bool { self == .unrestricted || self == .home }

    static func evaluate(enabled: Bool, saved: String?, connected: String?) -> Self {
        guard enabled else { return .unrestricted }
        guard let saved, !saved.isEmpty, let connected, !connected.isEmpty,
              connected != "<redacted>" else { return .unknown }
        return saved.utf8.elementsEqual(connected.utf8) ? .home : .away
    }
}

/// No location fixes or network scans. Only read the associated SSID on opt-in.
final class HomeNetwork: NSObject, CLLocationManagerDelegate, CWEventDelegate {
    private let client = CWWiFiClient.shared()
    private var location: CLLocationManager?
    private var path: NWPathMonitor?
    private var request: ((String?) -> Void)?
    var onChange: (() -> Void)?

    static var ssid: String? {
        guard let value = CWWiFiClient.shared().interface()?.ssid(), !value.isEmpty,
              value != "<redacted>" else { return nil }
        return value
    }

    static var gate: NetworkGate {
        let p = Preferences.shared
        guard p.homeOnly else { return .unrestricted }
        return .evaluate(enabled: true, saved: p.homeSSID, connected: ssid)
    }

    private func manager() -> CLLocationManager {
        if let location { return location }
        let manager = CLLocationManager()
        location = manager
        manager.delegate = self
        return manager
    }

    var denied: Bool {
        let status = manager().authorizationStatus
        return status == .denied || status == .restricted
    }

    func chooseCurrent(_ completion: @escaping (String?) -> Void) {
        let m = manager()
        if m.authorizationStatus == .notDetermined {
            request = completion
            m.requestWhenInUseAuthorization()
        } else {
            completion(Self.ssid)
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        let pending = request
        request = nil
        if let pending { pending(Self.ssid) }
        else if path != nil { onChange?() }
    }

    func monitor(_ enabled: Bool) {
        guard enabled != (path != nil) else { return }
        if !enabled {
            path?.cancel()
            path = nil
            try? client.stopMonitoringEvent(with: .ssidDidChange)
            client.delegate = nil
            return
        }
        _ = manager()
        client.delegate = self
        try? client.startMonitoringEvent(with: .ssidDidChange)
        let path = NWPathMonitor(requiredInterfaceType: .wifi)
        self.path = path
        path.pathUpdateHandler = { [weak self] _ in self?.onChange?() }
        path.start(queue: .main)
    }

    func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        DispatchQueue.main.async { [weak self] in self?.onChange?() }
    }
}
