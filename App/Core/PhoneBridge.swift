import Foundation
import WatchConnectivity

/// Envia avisos al iPhone pareado.
///
/// El iPhone es el unico sitio donde se puede dejar una llamada a emergencias
/// preconfigurada con un solo toque, asi que el reloj le manda el evento, la
/// ubicacion y el numero.
final class PhoneBridge: NSObject, WCSessionDelegate {

    static let shared = PhoneBridge()

    private override init() {
        super.init()
    }

    private var session: WCSession? {
        guard WCSession.isSupported() else { return nil }
        return WCSession.default
    }

    func activate() {
        session?.delegate = self
        session?.activate()
    }

    var isReachable: Bool {
        session?.isReachable ?? false
    }

    /// Envia el evento de emergencia al iPhone.
    func sendEmergency(number: String, latitude: Double?, longitude: Double?, timestamp: Date) {
        guard let session else { return }
        var payload: [String: Any] = [
            "type": "heartguard.emergency",
            "number": number,
            "timestamp": timestamp.timeIntervalSince1970
        ]
        if let latitude, let longitude {
            payload["latitude"] = latitude
            payload["longitude"] = longitude
        }
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil) { _ in }
        } else {
            try? session.updateApplicationContext(payload)
        }
    }
}

extension PhoneBridge: WCSessionDelegate {

    func session(_ session: WCSession,
                 activationDidCompleteWith activationState: WCSessionActivationState,
                 error: Error?) {}

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {}
}
