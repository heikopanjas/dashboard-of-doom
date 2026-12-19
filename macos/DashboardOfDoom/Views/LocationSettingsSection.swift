import DoomKitLocation
import SwiftUI

/// The Location section of the General settings tab: whether the app may use the location and where the readings come from, the macOS
/// counterpart of the iOS Location card.
struct LocationSettingsSection: View {
    @Environment(\.openURL) private var openURL
    @State private var state = AppLocation.shared.state

    var body: some View {
        Section("Location") {
            LabeledContent("Access", value: LocationAccess.access(authorization: self.state.authorization, scope: self.state.authorizationScope))
            Text(
                LocationAccess.detail(
                    origin: self.state.origin, authorization: self.state.authorization, scope: self.state.authorizationScope, placeName: nil)
            )
            .font(.footnote)
            .foregroundColor(.gray)
            if self.state.authorization != .authorized {
                Button("Open System Settings") {
                    if let url = LocationAccess.settingsURL {
                        self.openURL(url)
                    }
                }
            }
        }
        .task {
            for await state in AppLocation.shared.updates() {
                guard Task.isCancelled == false else { return }
                self.state = state
            }
        }
    }
}
