import HeartGuardCore
import SwiftUI

struct RootView: View {
    @StateObject private var viewModel = GuardViewModel()

    var body: some View {
        Group {
            switch viewModel.phase {
            case .hapticPrompt, .finalWarning, .dispatching, .pulselessStill:
                AlertView(viewModel: viewModel)
            default:
                MonitoringView(viewModel: viewModel)
            }
        }
        .sheet(isPresented: $viewModel.showSettings) {
            SettingsView(viewModel: viewModel)
        }
        .onAppear { viewModel.start() }
        .onDisappear { viewModel.stop() }
    }
}
