import Foundation

/// Modo de cancelacion del protocolo de emergencia.
public enum CancelMode: String, CaseIterable, Sendable, Codable {
    /// Doble toque en el boton de cancelar (opcion por defecto, la que pidio el usuario).
    case doubleTap
    /// Un solo toque en el boton de cancelar.
    case singleTap
    /// Doble toque o giro de la corona digital.
    case doubleTapOrCrown
}

/// Umbrales del detector. Todos los valores son ajustables desde la app.
///
/// Las magnitudes del acelerometro estan en multiplos de g (como CMDeviceMotion.userAcceleration)
/// y la rotacion en rad/s (CMDeviceMotion.rotationRate).
public struct GuardConfiguration: Equatable, Sendable, Codable {

    // MARK: - Deteccion de perdida de pulso

    /// Segundos de ausencia de pulso antes de considerar que hay perdida de pulso.
    /// Referencia: fase 1 (DSP gate) del algoritmo de Shah et al., Nature 2025.
    public var lossOfPulseConfirmSeconds: TimeInterval = 10

    /// Ventana maxima sin una lectura de pulso valida para seguir creyendo que el reloj
    /// esta puesto en la muñeca. Pasada esta ventana, la ausencia de pulso se ignora
    /// (el reloj simplemente no esta en la muñeca).
    public var wearWindowSeconds: TimeInterval = 300

    // MARK: - Filtro multimodal (acelerometro)

    /// Media de |aceleracion| a partir de la cual consideramos que hay movimiento.
    public var movementActivityThreshold: Double = 0.030

    /// Pico a pico a partir del cual consideramos que hay movimiento.
    public var movementPeakToPeakThreshold: Double = 0.120

    /// Velocidad de rotacion a partir de la cual consideramos que hay movimiento.
    public var rotationThreshold: Double = 0.400

    /// Umbral superior de inmovilidad (media de |aceleracion|).
    public var stillnessActivityThreshold: Double = 0.010

    /// Umbral superior de inmovilidad (pico a pico).
    public var stillnessPeakToPeakThreshold: Double = 0.040

    /// Umbral superior de inmovilidad (rotacion).
    public var stillnessRotationThreshold: Double = 0.150

    /// Segundos de inmovilidad absoluta exigidos para disparar el protocolo.
    /// Referencia: accelerometer stillness over 10 s (fase 3 del paper).
    public var stillnessConfirmSeconds: TimeInterval = 10

    /// Impulso (g) que se interpreta como "el reloj se cayo al suelo".
    public var dropImpulseThreshold: Double = 0.450

    /// Tiempo de inmovilidad que se exige cuando YA se ha visto movimiento durante la
    /// ausencia de pulso (el reloj se cayo o la persona se desplomo). Es mas largo
    /// a proposito: obliga a confirmar que la quietud se mantiene.
    public var detachedStillnessSeconds: TimeInterval = 60

    /// Umbral de movimiento que se considera respuesta del usuario durante la
    /// etapa 1 de aviso (hapticos). Por debajo de este valor el movimiento se
    /// considera ruido de los propios hapticos.
    public var responseMotionThreshold: Double = 0.020

    // MARK: - Protocolo de alerta

    /// Duracion de la etapa 1 (hapticos + comprobacion de respuesta).
    public var hapticPromptSeconds: TimeInterval = 15

    /// Duracion de la etapa 2 (audio + aviso en pantalla) antes de llamar.
    public var finalWarningSeconds: TimeInterval = 20

    /// Si es true, la inmovilidad posterior a una caida detectada tambien dispara
    /// la llamada (mas sensible, mas falsos positivos).
    public var callAfterDetectedDrop: Bool = false

    // MARK: - Interaccion

    public var cancelMode: CancelMode = .doubleTap

    /// Leer en voz alta los avisos usando el idioma del sistema.
    public var voiceAlertsEnabled: Bool = true

    /// Numero de emergencias. nil = se deduce de la region configurada en el reloj.
    public var emergencyNumber: String? = nil

    /// Contacto de emergencia adicional (recibe un SMS con la ubicacion).
    public var emergencyContact: String? = nil

    public init() {}
}
