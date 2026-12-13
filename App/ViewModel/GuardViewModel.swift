import CoreLocation
import Foundation
import HeartGuardCore
import SwiftUI

/// Orquestador: une el pulso (HealthKit), el acelerometro (CoreMotion), el detector,
/// la voz, los hapticos y la llamada de emergencia.
@MainActor
final class GuardViewModel: ObservableObject {

    // MARK: - Estado para la interfaz

    @Published var phase: GuardPhase = .idle
    @Published var bpm: Double?
    @Published var oxygenSaturation: Double?
    @Published var countdown: Int = 0
    @Published var configuration = GuardConfiguration()
    @Published var isMonitoring = false
    @Published var authorizationGranted = false
    @Published var statusText: String = "Iniciando..."
    @Published var emergencyNumber: String = EmergencyNumbers.systemDefault()
    @Published var log: [String] = []
    @Published var showSettings = false

    // MARK: - Dependencias

    private let detector = LossOfPulseDetector()
    private let motion = MotionAnalyzer()
    private let pulse = PulseMonitor()
    private let speech = SpeechAlertService()
    private let haptics = HapticService()
    private let dispatcher = EmergencyDispatcher()
    private let locationService = LocationService()

    /// Segundos sin una lectura de pulso antes de darla por perdida.
    private let pulseStaleAfterSeconds: TimeInterval = 12

    private var tickTimer: Timer?
    private var lastMotion = MotionSnapshot()
    private var lastPulseSample: PulseSample?
    private var stageDeadline: Date?
    private var didDispatch = false

    // MARK: - Ciclo de vida

    func start() {
        emergencyNumber = configuration.emergencyNumber ?? EmergencyNumbers.systemDefault()
        detector.update(configuration: configuration)

        pulse.onSample = { [weak self] sample in
            Task { @MainActor in
                guard let self else { return }
                self.lastPulseSample = sample
                if let sample {
                    self.bpm = sample.bpm
                    self.oxygenSaturation = sample.oxygenSaturation
                }
            }
        }
        pulse.onAuthorizationChange = { [weak self] granted in
            Task { @MainActor in
                self?.authorizationGranted = granted
            }
        }

        motion.start { [weak self] snapshot in
            Task { @MainActor in
                self?.lastMotion = snapshot
            }
        }

        locationService.requestAuthorizationIfNeeded()
        PhoneBridge.shared.activate()

        Task { [weak self] in
            let granted = await self?.pulse.requestAuthorization() ?? false
            await MainActor.run {
                guard let self else { return }
                self.authorizationGranted = granted
                if granted {
                    self.pulse.startMonitoring()
                    self.pulse.startOxygenQuery()
                    self.isMonitoring = true
                    self.statusText = "Vigilando"
                    self.appendLog("vigilancia-iniciada")
                } else {
                    self.statusText = "Falta permiso de HealthKit"
                    self.appendLog("sin-permisos-healthkit")
                }
            }
        }

        tickTimer?.invalidate()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func stop() {
        tickTimer?.invalidate()
        tickTimer = nil
        pulse.stopMonitoring()
        motion.stop()
        haptics.stop()
        speech.stop()
        isMonitoring = false
    }

    // MARK: - Bucle de decision

    private func tick() {
        let now = Date()
        detector.update(configuration: configuration)
        let effectivePulse = effectivePulse(at: now)
        let outcome = detector.update(pulse: effectivePulse, motion: lastMotion, at: now)

        if outcome.transitioned {
            handle(outcome, at: now)
        }
        phase = detector.phase
        updateCountdown(now: now)
    }

    /// Devuelve la lectura de pulso solo si es reciente.
    private func effectivePulse(at now: Date) -> PulseSample? {
        guard let sample = lastPulseSample else { return nil }
        guard now.timeIntervalSince(sample.timestamp) <= pulseStaleAfterSeconds else { return nil }
        return sample
    }

    private func handle(_ outcome: DetectionOutcome, at now: Date) {
        appendLog(outcome.reason)
        switch outcome.reason {
        case "stillness-confirmed", "stillness-confirmed-after-drop":
            startHapticStage(at: now)
        case "stage-final-warning":
            startFinalWarning(at: now)
        case "stage-dispatch":
            dispatch(at: now)
        case "user-response", "user-cancel", "pulse-restored", "pulse-restored-in-alert":
            stopAlert(speakConfirmation: outcome.reason != "user-cancel")
        default:
            break
        }
    }

    // MARK: - Etapas del protocolo

    /// Etapa 1: hapticos + aviso en voz, se espera respuesta del usuario.
    private func startHapticStage(at now: Date) {
        motion.hapticsActive = true
        haptics.startAlertPattern(duration: configuration.hapticPromptSeconds)
        if configuration.voiceAlertsEnabled {
            speech.speak(.alertHeartAttackSpoken)
        }
        statusText = "Alerta: se esta comprobando tu respuesta"
    }

    /// Etapa 2: pantalla completa con cuenta atras.
    private func startFinalWarning(at now: Date) {
        motion.hapticsActive = false
        haptics.playNotification()
        stageDeadline = now.addingTimeInterval(configuration.finalWarningSeconds)
        countdown = configuration.finalWarningSeconds
        if configuration.voiceAlertsEnabled {
            speech.speak(.alertNoPulseSpoken)
        }
        statusText = "Llamando a emergencias"
    }

    /// Etapa 3: llamada de emergencia.
    private func dispatch(at now: Date) {
        guard !didDispatch else { return }
        didDispatch = true
        haptics.playNotification()
        if configuration.voiceAlertsEnabled {
            speech.speak(.alertCallingSpoken)
        }

        let number = configuration.emergencyNumber ?? EmergencyNumbers.systemDefault()
        emergencyNumber = number

        // 1) Llamada desde el reloj: abre Telefono con el numero puesto.
        _ = dispatcher.call(number: number)

        // 2) Aviso al iPhone pareado (puede marcar con un solo toque).
        PhoneBridge.shared.sendEmergency(number: number,
                                         latitude: nil,
                                         longitude: nil,
                                         timestamp: now)

        // 3) SMS con la ubicacion al contacto configurado.
        if let contact = configuration.emergencyContact, !contact.isEmpty {
            locationService.currentLocation { [weak self] location in
                guard let self else { return }
                _ = self.dispatcher.sendLocationSMS(to: contact, location: location)
                PhoneBridge.shared.sendEmergency(number: number,
                                                 latitude: location?.coordinate.latitude,
                                                 longitude: location?.coordinate.longitude,
                                                 timestamp: now)
            }
        } else {
            locationService.currentLocation { [weak self] location in
                guard let self else { return }
                PhoneBridge.shared.sendEmergency(number: number,
                                                 latitude: location?.coordinate.latitude,
                                                 longitude: location?.coordinate.longitude,
                                                 timestamp: now)
            }
        }
        statusText = "Emergencias avisadas"
        appendLog("llamada-emitida-\(number)")
    }

    // MARK: - Cancelacion

    /// Se llama cuando el usuario hace doble toque en el boton de cancelar.
    func cancelByUser() {
        let outcome = detector.cancel()
        didDispatch = false
        stageDeadline = nil
        countdown = 0
        motion.hapticsActive = false
        haptics.stop()
        if outcome.transitioned {
            appendLog("cancelado-por-usuario")
            if configuration.voiceAlertsEnabled {
                speech.speak(.alertCancelledSpoken)
            }
        }
        phase = detector.phase
        statusText = "Alerta cancelada"
    }

    private func stopAlert(speakConfirmation: Bool) {
        didDispatch = false
        stageDeadline = nil
        countdown = 0
        motion.hapticsActive = false
        haptics.stop()
        if speakConfirmation && configuration.voiceAlertsEnabled {
            speech.speak(.alertCancelledSpoken)
        }
    }

    // MARK: - Utilidades

    private func updateCountdown(now: Date) {
        guard let deadline = stageDeadline else {
            countdown = 0
            return
        }
        let remaining = Int(ceil(deadline.timeIntervalSince(now)))
        countdown = max(0, remaining)
    }

    private func appendLog(_ entry: String) {
        let stamp = ISO8601DateFormatter().string(from: Date())
        log.insert("\(stamp) \(entry)", at: 0)
        if log.count > 60 { log.removeLast() }
    }

    /// Simula una alarma para probar el protocolo sin una emergencia real.
    func simulateAlert() {
        let now = Date()
        lastPulseSample = PulseSample(bpm: 0, timestamp: now.addingTimeInterval(-30))
        detector.reset(at: now.addingTimeInterval(-60))
        detector.update(configuration: configuration)
        lastMotion = MotionSnapshot(activityEnergy: 0.001,
                                    peakToPeak: 0.003,
                                    rotationMagnitude: 0.01,
                                    maxImpulse: 0.01)
        for step in 0..<12 {
            let t = now.addingTimeInterval(Double(step) - 12)
            detector.update(pulse: lastPulseSample, motion: lastMotion, at: t)
        }
        phase = detector.phase
        startHapticStage(at: now)
    }

    /// Simula la caida del reloj: sin pulso + movimiento -> no debe disparar nada.
    func simulateWatchFellOff() {
        let now = Date()
        lastPulseSample = PulseSample(bpm: 0, timestamp: now.addingTimeInterval(-30))
        detector.reset(at: now.addingTimeInterval(-60))
        detector.update(configuration: configuration)
        for step in 0..<15 {
            let t = now.addingTimeInterval(Double(step) - 15)
            detector.update(pulse: lastPulseSample, motion: MotionSnapshot.walking, at: t)
        }
        phase = detector.phase
        statusText = "Reloj caido: sin alarma (correcto)"
        appendLog("simulacion-reloj-caido")
    }
}
