import Foundation
import WatchKit

/// Hapticos del protocolo de emergencia.
///
/// Etapa 1 del paper de Nature 2025: una serie de hapticos largos y cortos a maxima
/// intensidad durante 15 s, para dar al usuario oportunidad de responder (movimiento)
/// antes de pasar a la etapa 2.
final class HapticService {

    private var patternTimer: Timer?

    /// Patron de aviso por defecto: 15 s de hapticos.
    func startAlertPattern(duration: TimeInterval = 15) {
        stop()
        var elapsed: TimeInterval = 0
        // Golpe largo + golpe corto, repetido.
        WKInterfaceDevice.current().play(.notification)
        elapsed += 0.6
        scheduleNext(after: 0.6, remaining: duration - elapsed)
    }

    /// Aviso corto de confirmacion.
    func playNotification() {
        WKInterfaceDevice.current().play(.notification)
    }

    func playDirectionUp() {
        WKInterfaceDevice.current().play(.directionUp)
    }

    func playDirectionDown() {
        WKInterfaceDevice.current().play(.directionDown)
    }

    func stop() {
        patternTimer?.invalidate()
        patternTimer = nil
    }

    private func scheduleNext(after delay: TimeInterval, remaining: TimeInterval) {
        guard remaining > 0 else { return }
        patternTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            // Alterna golpe largo y golpe corto.
            if Int(remaining * 10) % 2 == 0 {
                WKInterfaceDevice.current().play(.notification)
            } else {
                WKInterfaceDevice.current().play(.directionUp)
            }
            self.scheduleNext(after: 0.6, remaining: remaining - 0.6)
        }
    }
}
