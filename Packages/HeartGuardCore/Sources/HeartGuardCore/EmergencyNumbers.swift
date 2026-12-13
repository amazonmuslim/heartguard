import Foundation

/// Numeros de emergencia por region. El valor por defecto se deduce del reloj.
public enum EmergencyNumbers {

    public static func number(for regionCode: String?) -> String {
        guard let regionCode = regionCode?.uppercased() else { return "112" }
        switch regionCode {
        case "US", "CA", "MX", "PR", "VI", "GU", "AS", "MP":
            return "911"
        case "CO", "VE", "EC", "BO", "PY", "PE", "UY":
            return "123"
        case "GB", "IE":
            return "999"
        case "AU", "NZ":
            return "000"
        case "BR":
            return "192"
        case "AR":
            return "107"
        case "CL":
            return "133"
        case "JP":
            return "119"
        case "CN":
            return "120"
        default:
            // 112 es el numero europeo de emergencias y esta disponible en gran parte del mundo.
            return "112"
        }
    }

    /// Numero de emergencias deducido de la region del sistema.
    public static func systemDefault() -> String {
        number(for: Locale.current.region?.identifier)
    }

    /// Normaliza el numero para poder construir una URL tel://.
    public static func normalized(_ raw: String) -> String {
        let allowed = raw.filter { $0.isNumber || $0 == "+" }
        return allowed.isEmpty ? raw : allowed
    }
}
