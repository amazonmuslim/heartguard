import Foundation

/// Maquina de estados de la deteccion de perdida de pulso.
///
/// Reglas implementadas (en este orden de prioridad):
///
/// 1. Si hay pulso -> todo bien.
/// 2. Si no hay pulso pero el reloj no esta en la muñeca (no se ha visto pulso valido
///    hace mas de wearWindowSeconds) -> se ignora.
/// 3. Sin pulso + MOVIMIENTO -> el reloj se cayo o esta suelto. NO se dispara nada.
/// 4. Sin pulso + INMOVILIDAD ABSOLUTA sostenida -> se activa el protocolo.
/// 5. La inmovilidad posterior a un impacto de caida exige mas tiempo, para no
///    llamar a emergencias por un reloj abandonado en el suelo.
///
/// Todo el codigo es puro (sin HealthKit ni CoreMotion) para poder testearlo.
public final class LossOfPulseDetector {

    // MARK: - Estado observable

    public private(set) var phase: GuardPhase = .idle
    public private(set) var lastPulseAt: Date?
    public private(set) var lastUpdateAt: Date?
    /// Tiempo acumulado sin pulso.
    public private(set) var noPulseDuration: TimeInterval = 0
    /// Tiempo acumulado de inmovilidad absoluta sin pulso.
    public private(set) var stillnessDuration: TimeInterval = 0
    /// Tiempo acumulado de movimiento sin pulso.
    public private(set) var movingDuration: TimeInterval = 0
    /// Ultimo motivo (codigo interno) de la transicion.
    public private(set) var lastReason: String = ""
    /// Impacto de caida detectado durante la ausencia de pulso actual.
    public private(set) var dropImpactDetected: Bool = false
    /// Impulso maximo observado desde la ultima lectura con pulso.
    private var maxImpulseSincePulse: Double = 0

    private var configuration: GuardConfiguration
    private var stageStartedAt: Date?

    public init(configuration: GuardConfiguration = GuardConfiguration()) {
        self.configuration = configuration
    }

    public func update(configuration: GuardConfiguration) {
        self.configuration = configuration
    }

    /// Reinicia el detector.
    public func reset(at time: Date = Date()) {
        phase = .idle
        lastPulseAt = nil
        lastUpdateAt = time
        noPulseDuration = 0
        stillnessDuration = 0
        movingDuration = 0
        dropImpactDetected = false
        maxImpulseSincePulse = 0
        stageStartedAt = nil
        lastReason = "reset"
    }

    // MARK: - Bucle principal

    /// Procesa una lectura. pulse es la ultima lectura de pulso conocida (puede ser nil).
    /// motion es el resumen de la ventana del acelerometro.
    @discardableResult
    public func update(pulse: PulseSample?, motion: MotionSnapshot, at time: Date) -> DetectionOutcome {

        let previous = phase
        let dt = previousUpdateDelta(at: time)

        // El impulso de una caida puede ocurrir mucho antes de que se confirme la
        // perdida de pulso, asi que se acumula desde la ultima lectura con pulso.
        maxImpulseSincePulse = max(maxImpulseSincePulse, motion.maxImpulse)

        // MARK: Etapa de alerta en curso
        switch phase {
        case .hapticPrompt:
            if let pulse, pulse.hasPulse {
                lastPulseAt = pulse.timestamp
                return transition(to: .cancelled, from: previous, at: time, reason: "pulse-restored")
            }
            if isUserResponsive(motion) {
                return transition(to: .cancelled, from: previous, at: time, reason: "user-response")
            }
            if elapsedSinceStageStart(at: time) >= configuration.hapticPromptSeconds {
                stageStartedAt = time
                return transition(to: .finalWarning, from: previous, at: time, reason: "stage-final-warning")
            }
            return outcome(previous, reason: "haptic-prompt")

        case .finalWarning:
            if let pulse, pulse.hasPulse {
                lastPulseAt = pulse.timestamp
                return transition(to: .cancelled, from: previous, at: time, reason: "pulse-restored")
            }
            if elapsedSinceStageStart(at: time) >= configuration.finalWarningSeconds {
                stageStartedAt = time
                return transition(to: .dispatching, from: previous, at: time, reason: "stage-dispatch")
            }
            return outcome(previous, reason: "final-warning")

        case .dispatching:
            return outcome(previous, reason: "dispatching")

        default:
            break
        }

        // MARK: Vigilancia normal
        if let pulse, pulse.hasPulse {
            lastPulseAt = pulse.timestamp
            noPulseDuration = 0
            stillnessDuration = 0
            movingDuration = 0
            dropImpactDetected = false
            maxImpulseSincePulse = 0

            if phase == .watchDetached || phase == .pulselessStill {
                return transition(to: .resolved, from: previous, at: time, reason: "pulse-restored")
            }
            if phase == .idle {
                return transition(to: .monitoring, from: previous, at: time, reason: "monitoring")
            }
            return outcome(previous, reason: "pulse-ok")
        }

        // Tras una cancelacion el protocolo queda desarmado: hace falta un pulso
        // nuevo para volver a vigilar una perdida de pulso.
        if phase == .cancelled {
            return outcome(previous, reason: "disarmed")
        }

        // MARK: Ausencia de pulso
        noPulseDuration += dt

        // El reloj tiene que estar en la muñeca para que la ausencia de pulso signifique algo.
        guard let last = lastPulseAt,
              time.timeIntervalSince(last) <= configuration.wearWindowSeconds else {
            stillnessDuration = 0
            movingDuration = 0
            dropImpactDetected = false
            maxImpulseSincePulse = 0
            if phase != .monitoring {
                return transition(to: .monitoring, from: previous, at: time, reason: "not-worn")
            }
            return outcome(previous, reason: "not-worn")
        }

        // Fase 1: confirmar que la perdida de pulso es real (10 s).
        guard noPulseDuration >= configuration.lossOfPulseConfirmSeconds else {
            if phase == .watchDetached || phase == .pulselessStill {
                return transition(to: .monitoring, from: previous, at: time, reason: "confirming-loss")
            }
            if phase == .idle {
                return transition(to: .monitoring, from: previous, at: time, reason: "monitoring")
            }
            return outcome(previous, reason: "confirming-loss")
        }

        // Impacto de caida (el reloj se solapa al suelo) -> hay que ser mas prudente.
        if maxImpulseSincePulse >= configuration.dropImpulseThreshold {
            dropImpactDetected = true
        }

        // Filtro multimodal.
        if isMoving(motion) {
            // SIN PULSO + MOVIMIENTO: el reloj se cayo o esta suelto. No se dispara nada.
            movingDuration += dt
            stillnessDuration = 0
            if phase != .watchDetached {
                return transition(to: .watchDetached, from: previous, at: time, reason: "watch-loose-or-fallen")
            }
            return outcome(previous, reason: "watch-loose-or-fallen")
        }

        if isStill(motion) {
            // SIN PULSO + INMOVILIDAD ABSOLUTA: candidato a protocolo.
            movingDuration = 0
            stillnessDuration += dt

            let required = dropImpactDetected && !configuration.callAfterDetectedDrop
                ? configuration.detachedStillnessSeconds
                : configuration.stillnessConfirmSeconds

            if stillnessDuration >= required {
                // Aqui arranca el protocolo: etapa 1 (hapticos + aviso en voz).
                stageStartedAt = time
                phase = .hapticPrompt
                lastReason = dropImpactDetected ? "stillness-confirmed-after-drop" : "stillness-confirmed"
                return DetectionOutcome(phase: .hapticPrompt, previousPhase: previous,
                                        transitioned: true, reason: lastReason)
            }
            return outcome(previous, reason: "stillness-accumulating")
        }

        // Zona intermedia: ni claramente en movimiento ni claramente inmovil.
        movingDuration += dt
        stillnessDuration = 0
        if phase != .watchDetached {
            return transition(to: .watchDetached, from: previous, at: time, reason: "ambiguous-motion")
        }
        return outcome(previous, reason: "ambiguous-motion")
    }

    /// Cancela el protocolo a peticion del usuario (doble toque en el boton).
    @discardableResult
    public func cancel(at time: Date = Date(), reason: String = "user-cancel") -> DetectionOutcome {
        let previous = phase
        if phase == .hapticPrompt || phase == .finalWarning || phase == .dispatching || phase == .pulselessStill {
            stageStartedAt = nil
            return transition(to: .cancelled, from: previous, at: time, reason: reason)
        }
        return outcome(previous, reason: "cancel-noop")
    }

    /// El usuario ha confirmado que esta bien.
    @discardableResult
    public func confirmUserIsFine(at time: Date = Date()) -> DetectionOutcome {
        cancel(at: time, reason: "user-response")
    }

    // MARK: - Utilidades

    private func previousUpdateDelta(at time: Date) -> TimeInterval {
        defer { lastUpdateAt = time }
        guard let last = lastUpdateAt else { return 0 }
        return max(0, min(time.timeIntervalSince(last), 5))
    }

    private func elapsedSinceStageStart(at time: Date) -> TimeInterval {
        guard let start = stageStartedAt else { return 0 }
        return time.timeIntervalSince(start)
    }

    private func isMoving(_ motion: MotionSnapshot) -> Bool {
        if motion.activityEnergy >= configuration.movementActivityThreshold { return true }
        if motion.peakToPeak >= configuration.movementPeakToPeakThreshold { return true }
        if motion.rotationMagnitude >= configuration.rotationThreshold { return true }
        return false
    }

    private func isStill(_ motion: MotionSnapshot) -> Bool {
        if motion.activityEnergy > configuration.stillnessActivityThreshold { return false }
        if motion.peakToPeak > configuration.stillnessPeakToPeakThreshold { return false }
        if motion.rotationMagnitude > configuration.stillnessRotationThreshold { return false }
        return true
    }

    private func isUserResponsive(_ motion: MotionSnapshot) -> Bool {
        if motion.activityEnergy >= configuration.responseMotionThreshold { return true }
        if motion.rotationMagnitude >= configuration.rotationThreshold { return true }
        return false
    }

    private func outcome(_ phase: GuardPhase, reason: String) -> DetectionOutcome {
        DetectionOutcome(phase: phase, previousPhase: phase, transitioned: false, reason: reason)
    }

    private func transition(to newPhase: GuardPhase, from previous: GuardPhase, at time: Date, reason: String) -> DetectionOutcome {
        phase = newPhase
        lastReason = reason
        if newPhase == .hapticPrompt || newPhase == .finalWarning {
            stageStartedAt = time
        }
        if newPhase == .monitoring || newPhase == .resolved {
            noPulseDuration = 0
            stillnessDuration = 0
            movingDuration = 0
            dropImpactDetected = false
        }
        return DetectionOutcome(phase: newPhase, previousPhase: previous, transitioned: true, reason: reason)
    }
}
