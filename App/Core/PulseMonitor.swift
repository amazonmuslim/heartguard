import Foundation
import HealthKit

/// Lee el pulso del reloj con HealthKit.
///
/// Se usa una HKWorkoutSession de tipo "other" porque es la unica forma de que
/// watchOS mantenga la app viva en segundo plano con lecturas de frecuencia
/// cardiaca cada pocos segundos (mediana ~5 s segun los foros de Apple).
/// Nunca se guarda nada en HealthKit: solo se leen las muestras en vivo.
final class PulseMonitor: NSObject {

    private let healthStore = HKHealthStore()
    private var workoutSession: HKWorkoutSession?
    private var workoutBuilder: HKLiveWorkoutBuilder?
    private var oxygenQuery: HKAnchoredObjectQuery?

    /// Ultima lectura de pulso conocida (nil si el reloj no esta en la muñeca).
    private(set) var lastSample: PulseSample?
    /// Se invoca con cada nueva lectura (tambien con nil si se perdio el contacto).
    var onSample: ((PulseSample?) -> Void)?
    /// Se invoca cuando cambia el estado de autorizacion de HealthKit.
    var onAuthorizationChange: ((Bool) -> Void)?
    /// Error de la sesion en vivo, si lo hubiera.
    private(set) var lastError: Error?

    private var isAuthorized = false

    var heartRateType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .heartRate) }
    var oxygenType: HKQuantityType? { HKObjectType.quantityType(forIdentifier: .oxygenSaturation) }

    // MARK: - Autorizacion

    @discardableResult
    func requestAuthorization() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else {
            onAuthorizationChange?(false)
            return false
        }
        let readTypes: Set<HKObjectType> = [heartRateType, oxygenType].compactMap { $0 }.map { $0 as HKObjectType }
        let shareTypes: Set<HKSampleType> = [HKObjectType.workoutType()]

        do {
            try await healthStore.requestAuthorization(toShare: shareTypes, read: readTypes)
            isAuthorized = true
            onAuthorizationChange?(true)
            return true
        } catch {
            lastError = error
            isAuthorized = false
            onAuthorizationChange?(false)
            return false
        }
    }

    // MARK: - Sesion en vivo

    func startMonitoring() {
        guard workoutSession == nil else { return }

        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .other
        configuration.locationType = .indoor

        do {
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            guard let builder = session.associatedWorkoutBuilder() as? HKLiveWorkoutBuilder else { return }
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: healthStore,
                                                         workoutConfiguration: configuration)
            session.delegate = self
            builder.delegate = self
            session.startActivity(with: Date())
            builder.beginCollection(withStart: Date()) { _, _ in }
            workoutSession = session
            workoutBuilder = builder
        } catch {
            lastError = error
        }
    }

    func stopMonitoring() {
        workoutBuilder?.endCollection(withEnd: Date()) { _, _ in }
        workoutSession?.stopActivity(with: Date())
        workoutSession = nil
        workoutBuilder = nil
        stopOxygenQuery()
    }

    // MARK: - Saturacion de oxigeno (señal secundaria)

    /// Consulta la saturacion de oxigeno que el sistema escribe en HealthKit.
    /// Es una señal secundaria: sirve para confirmar, nunca para descartar.
    func startOxygenQuery() {
        guard let oxygenType else { return }
        let query = HKAnchoredObjectQuery(type: oxygenType,
                                           predicate: nil,
                                           anchor: nil,
                                           limit: HKObjectQueryNoLimit) { [weak self] _, samples, _, _ in
            guard let self, let latest = samples.last as? HKQuantitySample else { return }
            self.applyOxygen(latest)
        }
        query.updateHandler = { [weak self] _, samples, _, _ in
            guard let self, let latest = samples.last as? HKQuantitySample else { return }
            self.applyOxygen(latest)
        }
        healthStore.execute(query)
        oxygenQuery = query
    }

    private func stopOxygenQuery() {
        if let oxygenQuery { healthStore.stop(oxygenQuery) }
        oxygenQuery = nil
    }

    private func applyOxygen(_ sample: HKQuantitySample) {
        let value = sample.quantity.doubleValue(for: HKUnit.percent())
        let fraction = value > 1 ? value / 100.0 : value
        var updated = lastSample ?? PulseSample(bpm: nil, timestamp: sample.startDate)
        updated.oxygenSaturation = fraction
        lastSample = updated
        onSample?(updated)
    }
}

// MARK: - Delegados de HealthKit

extension PulseMonitor: HKWorkoutSessionDelegate {

    func workoutSession(_ workoutSession: HKWorkoutSession,
                        didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState,
                        date: Date) {
        switch toState {
        case .ended, .cancelled:
            // Si la seson se cierra sola, la app deja de tener senal: se avisa.
            onSample?(nil)
        default:
            break
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        lastError = error
        onSample?(nil)
    }
}

extension PulseMonitor: HKLiveWorkoutBuilderDelegate {

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder,
                        didCollectDataOf collectedTypes: Set<HKSampleType>) {
        for type in collectedTypes {
            guard let quantityType = type as? HKQuantityType else { continue }
            guard let statistics = workoutBuilder.statistics(for: quantityType) else { continue }

            if quantityType == heartRateType {
                let unit = HKUnit.count().unitDivided(by: .minute())
                let bpm = statistics.quantity(for: .discreteAverage)?.doubleValue(for: unit)
                let sample = PulseSample(bpm: bpm, timestamp: Date())
                lastSample = sample
                onSample?(sample)
            } else if quantityType == oxygenType {
                let fraction = statistics.quantity(for: .discreteAverage)?.doubleValue(for: .percent())
                var sample = lastSample ?? PulseSample(bpm: nil, timestamp: Date())
                sample.oxygenSaturation = fraction
                lastSample = sample
                onSample?(sample)
            }
        }
    }

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
