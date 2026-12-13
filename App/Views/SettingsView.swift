import HeartGuardCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: GuardViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                group("Emergencias") {
                    TextField("Numero (vacio = automatico)", text: numberBinding)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.phonePad)
                    Text("Por defecto: \(EmergencyNumbers.systemDefault())")
                        .font(.caption2).foregroundStyle(.secondary)
                    TextField("Contacto para SMS con ubicacion (opcional)", text: contactBinding)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.phonePad)
                }

                group("Parar la alerta") {
                    Picker("Modo", selection: cancelModeBinding) {
                        Text("Doble toque").tag(CancelMode.doubleTap)
                        Text("Un toque").tag(CancelMode.singleTap)
                        Text("Doble toque o corona").tag(CancelMode.doubleTapOrCrown)
                    }
                    Toggle("Avisos en voz alta", isOn: voiceBinding)
                }

                group("Sensibilidad") {
                    stepper("Confirmar perdida de pulso (s)",
                            value: lossBinding, range: 5...30, step: 1)
                    stepper("Inmovilidad para disparar (s)",
                            value: stillnessBinding, range: 5...60, step: 5)
                    stepper("Aviso con hapticos (s)",
                            value: hapticBinding, range: 5...30, step: 5)
                    stepper("Cuenta atras antes de llamar (s)",
                            value: countdownBinding, range: 5...60, step: 5)
                    Toggle("Llamar tambien tras detectar caida", isOn: dropBinding)
                }

                group("Registro") {
                    ForEach(viewModel.log.prefix(12), id: \.self) { entry in
                        Text(entry).font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Ajustes")
    }

    private func group(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).bold().foregroundStyle(.secondary)
            content()
        }
    }

    private func stepper(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        VStack(alignment: .leading) {
            Text("\(title): \(Int(value.wrappedValue))").font(.caption2)
            Slider(value: value, in: range, step: step)
        }
    }

    private var numberBinding: Binding<String> {
        Binding(get: { viewModel.configuration.emergencyNumber ?? "" },
                set: { viewModel.configuration.emergencyNumber = $0.isEmpty ? nil : $0 })
    }

    private var contactBinding: Binding<String> {
        Binding(get: { viewModel.configuration.emergencyContact ?? "" },
                set: { viewModel.configuration.emergencyContact = $0.isEmpty ? nil : $0 })
    }

    private var cancelModeBinding: Binding<CancelMode> {
        Binding(get: { viewModel.configuration.cancelMode },
                set: { viewModel.configuration.cancelMode = $0 })
    }

    private var voiceBinding: Binding<Bool> {
        Binding(get: { viewModel.configuration.voiceAlertsEnabled },
                set: { viewModel.configuration.voiceAlertsEnabled = $0 })
    }

    private var dropBinding: Binding<Bool> {
        Binding(get: { viewModel.configuration.callAfterDetectedDrop },
                set: { viewModel.configuration.callAfterDetectedDrop = $0 })
    }

    private var lossBinding: Binding<Double> {
        Binding(get: { viewModel.configuration.lossOfPulseConfirmSeconds },
                set: { viewModel.configuration.lossOfPulseConfirmSeconds = $0 })
    }

    private var stillnessBinding: Binding<Double> {
        Binding(get: { viewModel.configuration.stillnessConfirmSeconds },
                set: { viewModel.configuration.stillnessConfirmSeconds = $0 })
    }

    private var hapticBinding: Binding<Double> {
        Binding(get: { viewModel.configuration.hapticPromptSeconds },
                set: { viewModel.configuration.hapticPromptSeconds = $0 })
    }

    private var countdownBinding: Binding<Double> {
        Binding(get: { viewModel.configuration.finalWarningSeconds },
                set: { viewModel.configuration.finalWarningSeconds = $0 })
    }
}
