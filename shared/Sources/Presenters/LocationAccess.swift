import DoomKitLocation
import Foundation

/// What the Location settings say on both platforms: whether the app may use the location, and where the readings come from.
enum LocationAccess {
    #if os(macOS)
    /// Location Services' privacy pane in System Settings.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")
    #endif

    static func access(authorization: LocationState.Authorization, scope: LocationState.AuthorizationScope) -> String {
        switch authorization {
            case .denied: return "Denied"
            case .restricted: return "Restricted"
            case .notDetermined: return "Not Granted"
            case .authorized:
                #if os(macOS)
                // macOS has no While Using: an app either may use the location or may not.
                return "Allowed"
                #else
                switch scope {
                    case .always: return "Always"
                    case .whenInUse: return "While Using the App"
                    case .unknown: return "Allowed"
                }
                #endif
        }
    }

    static func detail(
        origin: LocationState.Origin, authorization: LocationState.Authorization, scope: LocationState.AuthorizationScope, placeName: String?
    ) -> String {
        if origin == .simulated {
            let place = placeName.map { ", \($0)" } ?? ""
            return "Readings come from sensors near a simulated place\(place). \(Self.stopHint)"
        }
        let source = (origin == .fallback) ? "Readings come from sensors near the default location, HKW in Berlin." : "Readings come from sensors near you."
        switch authorization {
            case .denied: return "\(source) \(Self.allowHint)"
            case .restricted: return "\(source) \(Self.allowHint)"
            case .notDetermined: return "\(source) \(Self.allowHint)"
            case .authorized:
                #if os(macOS)
                return source
                #else
                switch scope {
                    case .always:
                        return "\(source) They follow you as you move, even while the app is in the background."
                    default:
                        return "\(source) Choose Always to keep them following you while the app is in the background."
                }
                #endif
        }
    }

    private static var stopHint: String {
        #if os(macOS)
        return "Stop the simulation with Stop Simulation in the menu bar item's right-click menu."
        #else
        return "Stop the simulation with the location icon at the top."
        #endif
    }

    private static var allowHint: String {
        #if os(macOS)
        return "Allow location access in System Settings to use where you actually are."
        #else
        return "Allow location access to use where you actually are."
        #endif
    }
}
