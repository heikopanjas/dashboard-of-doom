import DoomKitLocation
import DoomKitProcess
import Foundation
import Testing

@Suite struct WeatherDisplayTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func series(_ values: [Double], unit: Dimension) -> [ProcessValue<Dimension>] {
        return values.enumerated().map { index, value in
            return ProcessValue(value: Measurement(value: value, unit: unit), quality: .good, timestamp: self.start.addingTimeInterval(Double(index) * 3600))
        }
    }

    private func reading(_ measurements: [ProcessSelector: [ProcessValue<Dimension>]]) -> ProcessReading {
        let sensor = ProcessSensor(name: "Forecast", location: Location(latitude: 52.51889, longitude: 13.36528), measurements: [:], timestamp: nil)
        return ProcessReading(sensor: sensor, measurements: measurements)
    }

    @Test func aDayOfFrostKeepsTheTemperatureCharts() {
        let frost = self.series([-6, -4, -2, -1, -3], unit: UnitTemperature.celsius)
        let reading = self.reading([
            .forecast(.temperature): frost,
            .forecast(.apparentTemperature): frost,
            .forecast(.dewPoint): frost,
            .forecast(.precipitationAmount): self.series([0, 0, 0, 0, 0], unit: UnitLength.millimeters),
            .forecast(.windSpeed): self.series([5, 7, 9, 6, 4], unit: UnitSpeed.kilometersPerHour)
        ])
        #expect(WeatherDisplay.selectors(in: reading) == [.temperature, .apparentTemperature, .dewPoint, .windSpeed])
    }

    @Test func aSeriesOfZerosHasNoChart() {
        let reading = self.reading([.forecast(.snowfallAmount): self.series([0, 0, 0], unit: UnitLength.millimeters)])
        #expect(WeatherDisplay.selectors(in: reading).isEmpty == true)
    }

    @Test func noReadingHasNoCharts() {
        #expect(WeatherDisplay.selectors(in: nil).isEmpty == true)
    }

    @Test func everySeriesHasATitle() {
        for selector in ProcessSelector.Forecast.allCases {
            #expect(WeatherDisplay.title(for: selector).isEmpty == false)
        }
        #expect(WeatherDisplay.title(for: .snowfallAmount) == "Snowfall Amount")
    }

    @Test func theFeltTemperatureCarriesTheHeatWarningLimit() throws {
        let defaults = try TemporaryUserDefaults.make()
        let limit = WeatherDisplay.limit(for: .apparentTemperature, unit: UnitTemperature.celsius, range: 20 ... 40, defaults: defaults)
        #expect(limit == 32)
    }

    @Test func theLineFollowsTheUsersOwnLimit() throws {
        let defaults = try TemporaryUserDefaults.make()
        defaults.set(28.0, forKey: WeatherDisplay.heatWarningKey)
        #expect(WeatherDisplay.limit(for: .apparentTemperature, unit: UnitTemperature.celsius, range: 20 ... 40, defaults: defaults) == 28)
    }

    @Test func aLimitOutsideTheRangeIsNotDrawn() throws {
        let defaults = try TemporaryUserDefaults.make()
        #expect(WeatherDisplay.limit(for: .apparentTemperature, unit: UnitTemperature.celsius, range: -8 ... 6, defaults: defaults) == nil)
        #expect(WeatherDisplay.limit(for: .apparentTemperature, unit: UnitTemperature.celsius, range: nil, defaults: defaults) == nil)
    }

    @Test func theLimitIsConvertedIntoTheChartsUnit() throws {
        let defaults = try TemporaryUserDefaults.make()
        let limit = try #require(WeatherDisplay.limit(for: .apparentTemperature, unit: UnitTemperature.fahrenheit, range: 70 ... 100, defaults: defaults))
        #expect(abs(limit - 89.6) < 0.001)
    }

    @Test func otherChartsHaveNoLimitLine() throws {
        let defaults = try TemporaryUserDefaults.make()
        #expect(WeatherDisplay.limit(for: .temperature, unit: UnitTemperature.celsius, range: 20 ... 40, defaults: defaults) == nil)
        #expect(WeatherDisplay.limit(for: .humidity, unit: UnitPercentage.percent, range: 0 ... 100, defaults: defaults) == nil)
    }

    @Test func theKeyIsTheHeatRulesWarningKey() throws {
        let rule = try #require(WarningRule.catalogue.first { $0.id == "weather.heat" })
        #expect(WeatherDisplay.heatWarningKey == WarningPreferences.warningKey(rule))
    }
}
