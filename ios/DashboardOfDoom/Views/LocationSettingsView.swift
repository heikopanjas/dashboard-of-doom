import DoomKitLocation
import SwiftUI

struct LocationSettingsView: View {
    @Environment(SimulationPresenter.self) private var simulation
    @State private var state = AppLocation.shared.state

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Location")
                .font(.headline)
                .foregroundColor(.primary)
                .padding(.bottom, 4)
            VStack(spacing: 12) {
                HStack {
                    Text("Access")
                    Spacer()
                    Text(self.accessValue)
                        .foregroundColor(.gray)
                }
                HStack {
                    Text(self.detail)
                        .font(.footnote)
                        .foregroundColor(.gray)
                    Spacer()
                }
                HStack {
                    Button("Open iOS Settings") {
                        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                        UIApplication.shared.open(url)
                    }
                    Spacer()
                }
            }
            .padding()
            .background(Color(.systemGray6))
            .cornerRadius(10)
        }
        .task {
            for await state in AppLocation.shared.updates() {
                guard Task.isCancelled == false else { return }
                self.state = state
            }
        }
    }

    private var accessValue: String {
        return LocationAccess.access(authorization: self.state.authorization, scope: self.state.authorizationScope)
    }

    private var detail: String {
        return LocationAccess.detail(
            origin: self.state.origin, authorization: self.state.authorization, scope: self.state.authorizationScope, placeName: self.simulation.placeName)
    }
}
