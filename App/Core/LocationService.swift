import CoreLocation
import Foundation

/// Ubicacion aproximada para enviarla al contacto de emergencia.
final class LocationService: NSObject, CLLocationManagerDelegate {

    private let manager = CLLocationManager()
    private var lastLocation: CLLocation?
    private var pendingCompletion: ((CLLocation?) -> Void)?

    var authorizationDenied: Bool {
        manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestAuthorizationIfNeeded() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        default:
            break
        }
    }

    /// Pide una lectura rapida de la ubicacion.
    func currentLocation(timeout: TimeInterval = 8, completion: @escaping (CLLocation?) -> Void) {
        pendingCompletion = completion
        manager.requestLocation()
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
            self?.finish(location: self?.lastLocation)
        }
    }

    private func finish(location: CLLocation?) {
        guard let completion = pendingCompletion else { return }
        pendingCompletion = nil
        completion(location)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        lastLocation = locations.last
        finish(location: lastLocation)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(location: lastLocation)
    }
}
