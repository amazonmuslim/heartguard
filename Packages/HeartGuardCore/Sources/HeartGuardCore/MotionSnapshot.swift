import Foundation

/// Resumen de la ventana de aceleracion del acelerometro.
public struct MotionSnapshot: Sendable, Equatable {
    /// Media de |userAcceleration| en la ventana (g).
    public var activityEnergy: Double
    /// Pico a pico de |userAcceleration| en la ventana (g).
    public var peakToPeak: Double
    /// Media de |rotationRate| en la ventana (rad/s).
    public var rotationMagnitude: Double
    /// Impulso instantaneo maximo observado en la ventana (g).
    public var maxImpulse: Double

    public init(activityEnergy: Double = 0,
                peakToPeak: Double = 0,
                rotationMagnitude: Double = 0,
                maxImpulse: Double = 0) {
        self.activityEnergy = activityEnergy
        self.peakToPeak = peakToPeak
        self.rotationMagnitude = rotationMagnitude
        self.maxImpulse = maxImpulse
    }

    /// Ventana totalmente inmovil.
    public static let still = MotionSnapshot(activityEnergy: 0.001,
                                             peakToPeak: 0.004,
                                             rotationMagnitude: 0.010,
                                             maxImpulse: 0.010)

    /// Ventana con movimiento claro.
    public static let moving = MotionSnapshot(activityEnergy: 0.120,
                                               peakToPeak: 0.400,
                                               rotationMagnitude: 1.200,
                                               maxImpulse: 0.900)

    /// Movimiento suave (marcha, brazo).
    public static let walking = MotionSnapshot(activityEnergy: 0.055,
                                               peakToPeak: 0.180,
                                               rotationMagnitude: 0.500,
                                               maxImpulse: 0.300)
}
