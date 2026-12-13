import HeartGuardCore
import SwiftUI

struct MonitoringView: View {
    @ObservedObject var viewModel: GuardViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                header

                bpmCard

                statusCard

                if viewModel.phase == .watchDetached {
                    detachedBanner
                }

                buttons
            }
            .padding(.horizontal, 4)
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: "waveform.path.ecg")
                .foregroundStyle(.red)
            Text("HeartGuard")
                .font(.headline)
            Spacer()
            Button {
                viewModel.showSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
        }
    }

    private var bpmCard: some View {
        VStack(spacing: 2) {
            Text(viewModel.bpm.map { String(Int($0)) } ?? "--")
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(viewModel.bpm == nil ? .secondary : .red)
            Text("ppm").font(.caption).foregroundStyle(.secondary)
            if let spo2 = viewModel.oxygenSaturation {
                Text("SpO2 \(Int(spo2 * 100))%").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(viewModel.statusText).font(.footnote).bold()
            if !viewModel.authorizationGranted {
                Text("Autoriza HealthKit y el movimiento en Ajustes del reloj.")
                    .font(.caption2).foregroundStyle(.orange)
            }
            if !viewModel.isMonitoring {
                Text("Vigilancia detenida").font(.caption2).foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var detachedBanner: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Reloj posiblemente caido o suelto")
                .font(.caption).bold()
            Text("No se ha detectado pulso, pero hay movimiento. No se llamara a emergencias.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .background(Color.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
    }

    private var buttons: some View {
        VStack(spacing: 6) {
            Button {
                viewModel.simulateAlert()
            } label: {
                Text("Simular alerta").font(.caption)
            }
            .tint(.orange)

            Button {
                viewModel.simulateWatchFellOff()
            } label: {
                Text("Simular reloj caido").font(.caption)
            }
            .tint(.orange)
        }
    }
}
