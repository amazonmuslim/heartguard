import Foundation

/// Fase del protocolo. La maquina de estados sigue de cerca las etapas descritas en
/// Shah et al., Nature 642 (2025): Automated loss of pulse detection on a consumer smartwatch.
public enum GuardPhase: String, Sendable, Equatable, Codable {
    /// Todavia no hay datos.
    case idle
    /// Vigilando, hay pulso.
    case monitoring
    /// Sin pulso + movimiento: el reloj se cayo o esta suelto. NO se dispara nada.
    case watchDetached
    /// Sin pulso + inmovilidad absoluta: el protocolo se activa.
    case pulselessStill
    /// Etapa 1: hapticos + notificacion, se comprueba si el usuario responde.
    case hapticPrompt
    /// Etapa 2: audio + aviso en pantalla con cuenta atras.
    case finalWarning
    /// Etapa 3: se llama a emergencias.
    case dispatching
    /// El usuario cancelo o el pulso volvio.
    case cancelled
    /// Evento resuelto: el pulso volvio durante la vigilancia.
    case resolved
}

/// Resultado de un tick del detector.
public struct DetectionOutcome: Sendable, Equatable {
    public let phase: GuardPhase
    public let previousPhase: GuardPhase
    public let transitioned: Bool
    /// Codigo corto y legible para logs (no es texto para el usuario).
    public let reason: String

    public init(phase: GuardPhase, previousPhase: GuardPhase, transitioned: Bool, reason: String) {
        self.phase = phase
        self.previousPhase = previousPhase
        self.transitioned = transitioned
        self.reason = reason
    }
}
