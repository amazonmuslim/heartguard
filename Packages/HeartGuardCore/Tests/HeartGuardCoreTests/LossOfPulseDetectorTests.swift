import XCTest
@testable import HeartGuardCore

/// Tests del motor de deteccion. Son el equivalente en Swift de los
/// escenarios que valida tools/simulate_guard.py.
final class LossOfPulseDetectorTests: XCTestCase {

    private func makeDetector() -> LossOfPulseDetector {
        LossOfPulseDetector(configuration: GuardConfiguration())
    }

    @discardableResult
    private func tick(_ detector: LossOfPulseDetector,
                      pulse: Double?,
                      motion: MotionSnapshot,
                      at t: TimeInterval) -> DetectionOutcome {
        let date = Date(timeIntervalSince1970: t)
        let sample = pulse.map { PulseSample(bpm: $0, timestamp: date) }
        return detector.update(pulse: sample, motion: motion, at: date)
    }

    // MARK: - 1. Dia normal

    func testNormalDayNeverAlerts() {
        let detector = makeDetector()
        for t in 0...120 {
            tick(detector, pulse: 78, motion: .walking, at: Double(t))
        }
        XCTAssertEqual(detector.phase, .monitoring)
    }

    // MARK: - 2. El reloj se cae: sin pulso + movimiento no se escala

    func testWatchFallingOffDoesNotAlertWhileThereIsMovement() {
        let detector = makeDetector()
        var alertTime: TimeInterval?
        for t in 0...200 {
            let time = Double(t)
            let pulse: Double? = t < 20 ? 78 : nil
            let motion: MotionSnapshot
            if t < 20 {
                motion = .walking
            } else if t < 26 {
                motion = MotionSnapshot(activityEnergy: 0.11, peakToPeak: 0.42,
                                        rotationMagnitude: 1.10, maxImpulse: t < 22 ? 0.95 : 0.30)
            } else {
                motion = .still
            }
            let outcome = tick(detector, pulse: pulse, motion: motion, at: time)
            if outcome.transitioned && outcome.phase == .hapticPrompt {
                alertTime = time
            }
        }
        // Durante el movimiento (t=20...26) no hay alerta.
        XCTAssertNil(alertTime.map { $0 < 26 } ?? nil)
        // Si la inmovilidad se mantiene, se exige el margen extra (60 s).
        XCTAssertNotNil(alertTime)
        XCTAssertGreaterThanOrEqual(alertTime ?? 0, 20 + 60)
    }

    // MARK: - 3. Paro cardiaco con la persona inmovil

    func testCardiacArrestWhileStillRunsFullProtocol() {
        let detector = makeDetector()
        var alertTime: TimeInterval?
        var dispatchTime: TimeInterval?
        for t in 0...140 {
            let time = Double(t)
            let pulse: Double? = t < 10 ? 82 : nil
            let outcome = tick(detector, pulse: pulse, motion: .still, at: time)
            if outcome.transitioned && outcome.phase == .hapticPrompt { alertTime = time }
            if outcome.transitioned && outcome.phase == .dispatching { dispatchTime = time }
        }
        XCTAssertEqual(alertTime.map { $0 - 10 } ?? -1, 18, accuracy: 1.5)
        XCTAssertEqual(dispatchTime.map { $0 - 10 } ?? -1, 53, accuracy: 1.5)
        XCTAssertEqual(detector.phase, .dispatching)
    }

    // MARK: - 4. Paro cardiaco con caida: se exige mas inmovilidad

    func testFallRequiresLongerStillnessBeforeEscalating() {
        let detector = makeDetector()
        var alertTime: TimeInterval?
        for t in 0...200 {
            let time = Double(t)
            let pulse: Double? = t < 10 ? 82 : nil
            let motion: MotionSnapshot = (t >= 10 && t < 14) ? .moving : .still
            let outcome = tick(detector, pulse: pulse, motion: motion, at: time)
            if outcome.transitioned && outcome.phase == .hapticPrompt { alertTime = time }
        }
        XCTAssertNotNil(alertTime)
        XCTAssertGreaterThanOrEqual(alertTime ?? 0, 10 + 60)
    }

    // MARK: - 5. El pulso vuelve: se resuelve sin llamar

    func testReturnOfPulseResolvesTheEvent() {
        let detector = makeDetector()
        var dispatched = false
        for t in 0...120 {
            let time = Double(t)
            let pulse: Double?
            if t < 30 { pulse = 74 }
            else if t < 52 { pulse = nil }
            else { pulse = 76 }
            let motion: MotionSnapshot = (t >= 30 && t < 45) ? .walking : .still
            let outcome = tick(detector, pulse: pulse, motion: motion, at: time)
            if outcome.phase == .dispatching { dispatched = true }
        }
        XCTAssertFalse(dispatched)
        XCTAssertEqual(detector.phase, .resolved)
    }

    // MARK: - 6. El usuario responde: se cancela y no se rearma

    func testUserResponseCancelsAndDisarmsTheProtocol() {
        let detector = makeDetector()
        var dispatched = false
        for t in 0...90 {
            let time = Double(t)
            let pulse: Double? = t < 10 ? 82 : nil
            let motion: MotionSnapshot = (t >= 30 && t < 34) ? .walking : .still
            let outcome = tick(detector, pulse: pulse, motion: motion, at: time)
            if outcome.phase == .dispatching { dispatched = true }
        }
        XCTAssertFalse(dispatched)
        XCTAssertEqual(detector.phase, .cancelled)
    }

    // MARK: - 7. El reloj nunca estuvo puesto

    func testWatchNeverWornDoesNotAlert() {
        let detector = makeDetector()
        for t in 0...90 {
            tick(detector, pulse: nil, motion: .still, at: Double(t))
        }
        XCTAssertEqual(detector.phase, .monitoring)
    }

    // MARK: - 8. Cancelacion manual

    func testManualCancelStopsTheProtocol() {
        let detector = makeDetector()
        for t in 0...30 {
            let time = Double(t)
            let pulse: Double? = t < 10 ? 82 : nil
            tick(detector, pulse: pulse, motion: .still, at: time)
        }
        XCTAssertEqual(detector.phase, .hapticPrompt)
        let outcome = detector.cancel(at: Date(timeIntervalSince1970: 31))
        XCTAssertTrue(outcome.transitioned)
        XCTAssertEqual(detector.phase, .cancelled)
    }

    // MARK: - 9. Numeros de emergencia

    func testEmergencyNumbersByRegion() {
        XCTAssertEqual(EmergencyNumbers.number(for: "US"), "911")
        XCTAssertEqual(EmergencyNumbers.number(for: "MX"), "911")
        XCTAssertEqual(EmergencyNumbers.number(for: "CO"), "123")
        XCTAssertEqual(EmergencyNumbers.number(for: "ES"), "112")
        XCTAssertEqual(EmergencyNumbers.number(for: "GB"), "999")
        XCTAssertEqual(EmergencyNumbers.number(for: nil), "112")
    }
}
