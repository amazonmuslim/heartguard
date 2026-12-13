import Foundation
import SwiftUI
import UIKit
import WatchConnectivity

/// App iOS pareado.
///
/// El reloj no puede marcar el 911 sin confirmacion del usuario, asi que el iPhone
/// recibe el evento y muestra una pantalla completa con un solo toque para llamar.
final class CompanionBridge: NSObject, ObservableObject, WCSessionDelegate {

    struct Emergency: Identifiable {
        let id = UUID()
        let number: String
        let latitude: Double?
        let longitude: Double?
        let date: Date
    }

    @Published var emergency: Emergency?

    override init() {
        super.init()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func session(_ session: WCSession,
                 activationDidCompleteWith state: WCSessionActivationState,
                 error: Error?) {}

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handle(message)
    }

    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        handle(context)
    }

    private func handle(_ message: [String: Any]) {
        guard (message["type"] as? String) == "heartguard.emergency" else { return }
        let number = message["number"] as? String ?? EmergencyNumbersBridge.defaultNumber
        let latitude = message["latitude"] as? Double
        let longitude = message["longitude"] as? Double
        let stamp = (message["timestamp"] as? TimeInterval).map { Date(timeIntervalSince1970: $0) } ?? Date()
        DispatchQueue.main.async {
            self.emergency = Emergency(number: number,
                                       latitude: latitude,
                                       longitude: longitude,
                                       date: stamp)
        }
    }
}

enum EmergencyNumbersBridge {
    static var defaultNumber: String {
        switch Locale.current.region?.identifier {
        case "US", "CA", "MX": return "911"
        case "CO": return "123"
        case "GB", "IE": return "999"
        default: return "112"
        }
    }
}

struct CompanionView: View {
    @StateObject private var bridge = CompanionBridge()

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            VStack(spacing: 14) {
                Image(systemName: "heart.slash.fill")
                    .font(.system(size: 54))
                    .foregroundStyle(.red)
                Text("HeartGuard").font(.title2).bold()
                Text("Conectado con el reloj").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            .padding()

            if let emergency = bridge.emergency {
                emergencyOverlay(emergency)
            }
        }
    }

    private func emergencyOverlay(_ emergency: CompanionBridge.Emergency) -> some View {
        ZStack {
            Color.red.opacity(0.94).ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 46))
                Text("Alerta de HeartGuard").font(.headline)
                Text("Posible parada cardiaca en la persona que lleva el reloj.")
                    .font(.caption).multilineTextAlignment(.center)
                if let lat = emergency.latitude, let lon = emergency.longitude {
                    Text(String(format: "%.5f, %.5f", lat, lon))
                        .font(.system(size: 11, design: .monospaced))
                }
                Button {
                    let clean = emergency.number.filter { $0.isNumber || $0 == "+" }
                    if let url = URL(string: "tel://\(clean)") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("LLAMAR \(emergency.number)")
                        .font(.title3).bold()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .background(.white, in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.red)
                Button("Descartar") { bridge.emergency = nil }
                    .font(.caption)
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
        }
    }
}

@main
struct HeartGuardCompanionApp: App {
    var body: some Scene {
        WindowGroup {
            CompanionView()
        }
    }
}
