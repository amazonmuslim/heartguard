import CoreLocation
import Foundation
import WatchKit

/// Hace la llamada de emergencia.
///
/// watchOS no permite marcar el 911 en silencio: la app abre la app Telefono con
/// el numero ya puesto y el usuario confirma el toque. Para que el aviso no
/// dependa solo de eso, en paralelo se avisa al iPhone pareado (que puede mostrar
/// una pantalla completa y marcar con un solo toque) y se manda un SMS con la
/// ubicacion al contacto configurado.
final class EmergencyDispatcher {

    struct Payload {
        var number: String
        var location: CLLocation?
        var contact: String?
        var timestamp: Date
    }

    enum DispatchResult {
        case callOpened(URL)
        case smsOpened(URL)
        case nothing(String)
    }

    /// Abre la llamada de emergencia.
    @discardableResult
    func call(number: String) -> DispatchResult {
        let clean = number.filter { $0.isNumber || $0 == "+" }
        guard !clean.isEmpty, let url = URL(string: "tel://\(clean)") else {
            return .nothing("numero-de-emergencia-invalido")
        }
        WKApplication.shared().openSystemURL(url)
        return .callOpened(url)
    }

    /// Envia un SMS con la ubicacion al contacto de emergencia.
    @discardableResult
    func sendLocationSMS(to contact: String, location: CLLocation?) -> DispatchResult {
        let clean = contact.filter { $0.isNumber || $0 == "+" }
        guard !clean.isEmpty else { return .nothing("sin-contacto") }
        var body = "Alerta de HeartGuard: posible parada cardiaca."
        if let location {
            body += " Ubicacion: \(location.coordinate.latitude), \(location.coordinate.longitude)"
        }
        let encoded = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? body
        guard let url = URL(string: "sms://\(clean)&body=\(encoded)") else {
            return .nothing("sms-invalido")
        }
        WKApplication.shared().openSystemURL(url)
        return .smsOpened(url)
    }
}
