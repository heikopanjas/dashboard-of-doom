import DoomKitLocation
import Foundation
import Testing

@Suite struct LocationAccessTests {
    @Test func aRefusedAccessSaysSo() {
        #expect(LocationAccess.access(authorization: .denied, scope: .unknown) == "Denied")
        #expect(LocationAccess.access(authorization: .restricted, scope: .unknown) == "Restricted")
        #expect(LocationAccess.access(authorization: .notDetermined, scope: .unknown) == "Not Granted")
    }

    @Test func theFallbackIsNamedAndAccessIsAskedFor() {
        let detail = LocationAccess.detail(origin: .fallback, authorization: .denied, scope: .unknown, placeName: nil)
        #expect(detail.hasPrefix("Readings come from sensors near the default location, HKW in Berlin.") == true)
        #expect(detail.contains("Allow location access") == true)
    }

    @Test func aSimulationNamesItsPlaceAndHowToStop() {
        let detail = LocationAccess.detail(origin: .simulated, authorization: .authorized, scope: .always, placeName: "Dresden")
        #expect(detail.hasPrefix("Readings come from sensors near a simulated place, Dresden.") == true)
        #expect(detail.contains("Stop the simulation") == true)
        #expect(LocationAccess.detail(origin: .simulated, authorization: .authorized, scope: .always, placeName: nil).contains("place.") == true)
    }

    #if os(macOS)
    @Test func macOSHasNoWhileUsing() {
        #expect(LocationAccess.access(authorization: .authorized, scope: .always) == "Allowed")
        #expect(LocationAccess.access(authorization: .authorized, scope: .whenInUse) == "Allowed")
        #expect(LocationAccess.detail(origin: .measured, authorization: .authorized, scope: .always, placeName: nil) == "Readings come from sensors near you.")
        #expect(LocationAccess.settingsURL != nil)
    }
    #else
    @Test func iOSNamesTheScope() {
        #expect(LocationAccess.access(authorization: .authorized, scope: .always) == "Always")
        #expect(LocationAccess.access(authorization: .authorized, scope: .whenInUse) == "While Using the App")
        #expect(LocationAccess.detail(origin: .measured, authorization: .authorized, scope: .whenInUse, placeName: nil).contains("Choose Always") == true)
    }
    #endif
}
