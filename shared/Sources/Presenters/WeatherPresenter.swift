import CoreLocation
import DoomKitLocation
import DoomKitProcess
import DoomKitTools
import MapKit
import SwiftUI

@Observable class WeatherPresenter: ProcessPresenter, ProcessRefreshable {
    @ObservationIgnored private var subscription: ConditionalSubscription?
    @ObservationIgnored private let fetch: @MainActor (Location) async throws -> [ProcessSensor]

    init(
        defaults: UserDefaults = .standard,
        register: (@MainActor (any ProcessRefreshable, TimeInterval) -> Void)? = nil,
        remove: (@MainActor (UUID) -> Void)? = nil,
        fetch: (@MainActor (Location) async throws -> [ProcessSensor])? = nil
    ) {
        self.fetch = fetch ?? { location in return try await WeatherController().refreshData(for: location) }
        super.init(coordinator: register == nil ? AppProcess.shared : nil)
        let id = self.id
        // Weather always updates, so there is no switch, only the interval, which applies at once when it changes.
        self.subscription = ConditionalSubscription(
            defaults: defaults, enableKey: nil, intervalKey: "weatherRefreshInterval", fallback: 5,
            register: { [weak self] interval in
                guard let self else { return }
                if let register {
                    register(self, interval)
                }
                else {
                    AppProcess.shared.add(subscriber: self, timeout: interval)
                }
            },
            remove: {
                if let remove {
                    remove(id)
                }
                else if register == nil {
                    AppProcess.shared.remove(id: id)
                }
            })
    }

    func refreshData(location: Location) async -> Void {
        do {
            let sensors = try await self.fetch(location)
            try Task.checkCancellation()
            let readings = try ProcessReading.render(sensors: sensors, transformer: { WeatherTransformer() })
            try Task.checkCancellation()
            self.publish(readings: readings, map: .always)
        }
        catch is CancellationError { return }
        catch {
            guard Task.isCancelled == false else { return }
            trace.error("Error refreshing data: %@", error.localizedDescription)
        }
    }
}
