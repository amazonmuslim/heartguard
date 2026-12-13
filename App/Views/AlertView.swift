import HeartGuardCore
import SwiftUI

/// Pantalla de alerta: es la que se ve cuando el protocolo se dispara.
///
/// Para parar el protocolo hay que hacer DOBLE TOQUE en el boton grande
/// (o un toque si se cambio el modo en ajustes). Tambien se puede cancelar
/// con el boton "Estoy bien" (un toque) y, si esta activado, girando la corona.
struct AlertView: View {
    @ObservedObject var viewModel: GuardViewModel
    @State private var crownValue: Double = 0

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "heart.slash.fill")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white)

            Text(LocalizedPhrases.text(for: .alertHeartAttackSpoken))
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)

            Text(viewModel.countdown > 0
                 ? String(format: NSLocalizedString("alert.countdown", comment: "Cuenta atras"), viewModel.countdown)
                 : String(format: NSLocalizedString("alert.callingNow", comment: "Llamando ahora"), viewModel.emergencyNumber))
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.9))

            Spacer(minLength: 0)

            cancelButton

            Button {
                viewModel.cancelByUser()
            } label: {
                Text(LocalizedPhrases.text(for: .alertImFine))
                    .font(.caption)
                    .frame(maxWidth: .infinity)
            }
            .tint(.white.opacity(0.25))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Color.red)
        .ignoresSafeArea()
    }

    /// Boton de parada. El doble toque es el mecanismo principal.
    private var cancelButton: some View {
        VStack(spacing: 2) {
            Text(cancelLabel)
                .font(.caption2).bold()
                .multilineTextAlignment(.center)
            Text("STOP")
                .font(.title3).bold()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 10))
        .foregroundStyle(.red)
        .contentShape(Rectangle())
        .onTapGesture(count: tapCount) {
            viewModel.cancelByUser()
        }
        .modifier(CrownModifier(value: $crownValue, enabled: viewModel.configuration.cancelMode == .doubleTapOrCrown) {
            viewModel.cancelByUser()
        })
    }

    private var tapCount: Int {
        viewModel.configuration.cancelMode == .singleTap ? 1 : 2
    }

    private var cancelLabel: String {
        viewModel.configuration.cancelMode == .singleTap
            ? String(format: NSLocalizedString("alert.cancel.singleTap", comment: "Cancelar con un toque"),
                     viewModel.emergencyNumber)
            : String(format: NSLocalizedString("alert.cancel.doubleTap", comment: "Cancelar con doble toque"),
                     viewModel.emergencyNumber)
    }
}

/// Gira la corona digital para cancelar (opcional).
private struct CrownModifier: ViewModifier {
    @Binding var value: Double
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .digitalCrownRotation($value)
                .onChange(of: value) { newValue in
                    if abs(newValue) > 0.6 {
                        action()
                        value = 0
                    }
                }
        } else {
            content
        }
    }
}
