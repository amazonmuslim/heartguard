import Foundation

/// Una lectura de pulso. bpm == nil significa "sin lectura"; bpm == 0 significa
/// "el sensor esta en contacto pero no detecta pulso".
public struct PulseSample: Sendable, Equatable {
    public var bpm: Double?
    public var timestamp: Date
    /// Saturacion de oxigeno en sangre (0...1), cuando el reloj la mide.
    public var oxygenSaturation: Double?

    public init(bpm: Double?, timestamp: Date, oxygenSaturation: Double? = nil) {
        self.bpm = bpm
        self.timestamp = timestamp
        self.oxygenSaturation = oxygenSaturation
    }

    /// Hay pulso valido.
    public var hasPulse: Bool {
        guard let bpm else { return false }
        return bpm > 0 && bpm < 250
    }
}
