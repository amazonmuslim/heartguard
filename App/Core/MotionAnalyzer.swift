import CoreMotion
import Foundation

/// Analiza el acelerometro del reloj y produce un resumen por ventana.
///
/// Ventana de 1 s para el estado de movimiento y ventana de 3 s para detectar
/// el impulso de una caida (el reloj golpea el suelo).
///
/// Durante la etapa 1 del protocolo (hapticos) se aplica un filtro paso bajo al
/// valor de actividad, tal como describe el paper de Nature 2025, para que los
/// propios hapticos del reloj no se confundan con una respuesta del usuario.
final class MotionAnalyzer {

    struct Sample {
        let time: Date
        let x: Double
        let y: Double
        let z: Double
        let acceleration: Double   // |userAcceleration| en g
        let rotation: Double       // |rotationRate| en rad/s
    }

    private let motionManager = CMMotionManager()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInitiated
        return q
    }()

    private var samples: [Sample] = []
    private var lastLowPass: Double = 0
    private var lastLowPassTime: Date?

    /// Cuando es true, la energia de actividad se filtra para no confundir los
    /// hapticos del propio reloj con un movimiento del usuario.
    var hapticsActive: Bool = false

    var isAvailable: Bool { motionManager.isDeviceMotionAvailable }

    func start(onUpdate: @escaping (MotionSnapshot) -> Void) {
        guard motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 25.0
        motionManager.startDeviceMotionUpdates(to: queue) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let ua = motion.userAcceleration
            let rr = motion.rotationRate
            let a = sqrt(ua.x * ua.x + ua.y * ua.y + ua.z * ua.z)
            let r = sqrt(rr.x * rr.x + rr.y * rr.y + rr.z * rr.z)
            let snapshot = self.append(x: ua.x, y: ua.y, z: ua.z,
                                       acceleration: a, rotation: r, at: Date())
            DispatchQueue.main.async { onUpdate(snapshot) }
        }
    }

    func stop() {
        motionManager.stopDeviceMotionUpdates()
        samples.removeAll()
        lastLowPass = 0
        lastLowPassTime = nil
    }

    /// Inserta una muestra y devuelve el resumen de la ventana actual.
    private func append(x: Double, y: Double, z: Double,
                        acceleration: Double, rotation: Double, at time: Date) -> MotionSnapshot {
        samples.append(Sample(time: time, x: x, y: y, z: z,
                              acceleration: acceleration, rotation: rotation))
        samples.removeAll { $0.time < time.addingTimeInterval(-3.0) }

        let window = samples.filter { $0.time >= time.addingTimeInterval(-1.0) }
        guard !window.isEmpty else { return MotionSnapshot() }

        var sum = 0.0
        var rotSum = 0.0
        var minA = Double.greatestFiniteMagnitude
        var maxA = -Double.greatestFiniteMagnitude
        var minX = Double.greatestFiniteMagnitude, maxX = -Double.greatestFiniteMagnitude
        var minY = Double.greatestFiniteMagnitude, maxY = -Double.greatestFiniteMagnitude
        var minZ = Double.greatestFiniteMagnitude, maxZ = -Double.greatestFiniteMagnitude

        for s in window {
            sum += s.acceleration
            rotSum += s.rotation
            minA = min(minA, s.acceleration)
            maxA = max(maxA, s.acceleration)
            minX = min(minX, s.x); maxX = max(maxX, s.x)
            minY = min(minY, s.y); maxY = max(maxY, s.y)
            minZ = min(minZ, s.z); maxZ = max(maxZ, s.z)
        }

        let count = Double(window.count)
        let rawActivity = sum / count
        let activity = hapticsActive ? lowPass(rawActivity, at: time) : rawActivity

        // Pico a pico: tanto de la magnitud como de cada eje (paper: std dev y pico a pico).
        let magnitudePeakToPeak = maxA - minA
        let axisPeakToPeak = max(maxX - minX, max(maxY - minY, maxZ - minZ))
        let impulse = samples.map(\.acceleration).max() ?? 0

        return MotionSnapshot(activityEnergy: activity,
                              peakToPeak: max(magnitudePeakToPeak, axisPeakToPeak),
                              rotationMagnitude: rotSum / count,
                              maxImpulse: impulse)
    }

    private func lowPass(_ value: Double, at time: Date) -> Double {
        guard let last = lastLowPassTime else {
            lastLowPass = value
            lastLowPassTime = time
            return value
        }
        let dt = max(0.001, time.timeIntervalSince(last))
        let tau = 1.2
        let alpha = dt / (tau + dt)
        lastLowPass = alpha * value + (1 - alpha) * lastLowPass
        lastLowPassTime = time
        return lastLowPass
    }
}
