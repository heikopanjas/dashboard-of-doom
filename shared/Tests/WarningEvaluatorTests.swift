import DoomKitLocation
import DoomKitProcess
import Foundation
import Testing

@Suite struct WarningEvaluatorTests {
    private static let hkw = Location(latitude: 52.51889, longitude: 13.36528)
    private static let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func reading(
        _ selector: ProcessSelector, current: Measurement<Dimension>? = nil, series: [ProcessValue<Dimension>] = [],
        sourceID: String? = nil, customData: [String: Any]? = nil, name: String = "Station",
        forecasts: [ProcessSelector: ProcessForecast] = [:]
    ) -> ProcessReading {
        let sensor = ProcessSensor(
            name: name, location: Self.hkw, placemark: "Tiergarten", customData: customData,
            measurements: [selector: series.isEmpty ? [ProcessValue(value: current ?? Measurement(value: 0, unit: UnitLength.meters))] : series],
            timestamp: Self.now, sourceID: sourceID, distance: 0)
        var currentValues: [ProcessSelector: ProcessValue<Dimension>] = [:]
        if let current { currentValues[selector] = ProcessValue(value: current, quality: .good, timestamp: Self.now) }
        return ProcessReading(sensor: sensor, measurements: sensor.measurements, current: currentValues, forecasts: forecasts)
    }

    /// A forecast of hourly points, `values` keyed by hours from now.
    private func forecast(_ origin: ProcessForecast.Origin, _ values: [Double: Double], _ unit: Dimension) -> ProcessForecast {
        let points = values.map { hours, value in
            ProcessForecast.Point(timestamp: Self.now.addingTimeInterval(hours * 3600), value: Measurement(value: value, unit: unit))
        }
        return ProcessForecast(origin: origin, points: points)
    }

    private func hour(_ offset: Double, _ value: Double, _ unit: Dimension, quality: ProcessQuality = .uncertain) -> ProcessValue<Dimension> {
        return ProcessValue(value: Measurement(value: value, unit: unit), quality: quality, timestamp: Self.now.addingTimeInterval(offset * 3600))
    }

    @Test func levelsFollowTheDirection() {
        let limits = WarningLimits(warning: 50, critical: 100)
        #expect(WarningEvaluator.level(49, limits: limits, direction: .above) == .normal)
        #expect(WarningEvaluator.level(50, limits: limits, direction: .above) == .warning)
        #expect(WarningEvaluator.level(100, limits: limits, direction: .above) == .critical)
        let frost = WarningLimits(warning: 0, critical: -10)
        #expect(WarningEvaluator.level(1, limits: frost, direction: .below) == .normal)
        #expect(WarningEvaluator.level(0, limits: frost, direction: .below) == .warning)
        #expect(WarningEvaluator.level(-12, limits: frost, direction: .below) == .critical)
    }

    @Test func aPollutantIsJudgedPerStationWithItsOwnKey() throws {
        let reading = self.reading(
            .particle(.pm10), current: Measurement(value: 78, unit: UnitConcentrationMass.microgramsPerCubicMeter), sourceID: "DEBE010")
        let defaults = try TemporaryUserDefaults.make()
        let assessments = WarningEvaluator.assessments(readings: [reading], defaults: defaults, now: Self.now)
        let pm10 = assessments.first { $0.key == "particle.pm10.DEBE010" }
        #expect(pm10?.level == .warning)
        #expect(pm10?.family == .particles)
        #expect(pm10?.title == "PM10 warning")
        #expect(pm10?.body == "Tiergarten: 78 µg/m³. The warning limit is 50 µg/m³.")
        // The station reports no ozone, so there is nothing to judge for it.
        #expect(assessments.contains { $0.key.hasPrefix("particle.o3") } == false)
    }

    @Test func readingsAreConvertedIntoTheRuleUnit() throws {
        // 20 m/s is 72 km/h, over the 65 km/h storm gust limit.
        let reading = self.reading(.weather(.windGust), current: Measurement(value: 20, unit: UnitSpeed.metersPerSecond))
        let defaults = try TemporaryUserDefaults.make()
        let gust = WarningEvaluator.assessments(readings: [reading], defaults: defaults, now: Self.now).first { $0.key == "weather.gust" }
        #expect(gust?.level == .warning)
        #expect(gust?.input == "current")
    }

    @Test func currentRainIntensityIsAHeightPerSecond() throws {
        // 30 mm an hour, as WeatherKit reports it.
        let intensity = Measurement<Dimension>(value: 30.0 / 3_600_000, unit: UnitSpeed.metersPerSecond)
        let rule = try #require(WarningRule.catalogue.first { $0.id == "weather.rain" })
        #expect(abs((WarningEvaluator.value(intensity, in: rule) ?? 0) - 30) < 0.0001)
        // A unit of another dimension is not guessed at.
        #expect(WarningEvaluator.value(Measurement(value: 3, unit: UnitTemperature.celsius), in: rule) == nil)
    }

    @Test func theForecastCountsItsWorstHourWithinADay() throws {
        let celsius = UnitTemperature.celsius
        let series = [
            self.hour(-2, -20, celsius),  // past, does not count
            self.hour(3, 2, celsius),
            self.hour(9, -4, celsius),
            self.hour(12, -1, celsius),
            self.hour(30, -30, celsius),  // beyond the day, does not count
            self.hour(10, -40, celsius, quality: .unknown)  // a placeholder, does not count
        ]
        let reading = self.reading(.forecast(.temperature), series: series)
        let defaults = try TemporaryUserDefaults.make()
        let frost = WarningEvaluator.assessments(readings: [reading], defaults: defaults, now: Self.now).first { $0.key == "weather.frost" }
        #expect(frost?.level == .warning)
        #expect(frost?.input == "forecast")
        #expect(frost?.body.hasPrefix("Tiergarten: -4 °C expected ") == true)
    }

    @Test func currentWeatherAndForecastShareAKeyButNotAnInput() throws {
        let current = self.reading(.weather(.temperature), current: Measurement(value: 5, unit: UnitTemperature.celsius))
        let forecast = self.reading(.forecast(.temperature), series: [self.hour(4, -2, UnitTemperature.celsius)])
        let defaults = try TemporaryUserDefaults.make()
        let assessments = WarningEvaluator.assessments(readings: [current, forecast], defaults: defaults, now: Self.now)
            .filter { $0.key == "weather.frost" }
        #expect(assessments.map { $0.input } == ["current", "forecast"])
        #expect(assessments.map { $0.level } == [.normal, .warning])
    }

    @Test func pollsAreNotJudged() throws {
        let reading = self.reading(.survey(.cdu), current: Measurement(value: 30, unit: UnitPercentage.percent))
        let defaults = try TemporaryUserDefaults.make()
        #expect(WarningEvaluator.assessments(readings: [reading], defaults: defaults, now: Self.now).isEmpty)
    }

    @Test func levelMarksPreferTheFloodStages() {
        let celle = WarningEvaluator.levelMarks(["MW": 1.92, "MHW": 4.12, "M_I": 3.0, "M_II": 3.4, "HSW": 3.1, "HHW": 5.28])
        #expect(celle?.warning == LevelMarks.Mark(name: "M_I", value: 3.0))
        #expect(celle?.critical == LevelMarks.Mark(name: "M_II", value: 3.4))
    }

    @Test func withoutStagesTheCriticalMarkIsTheFirstOneAboveTheWarning() {
        // The highest navigable level lies below the mean high water here, so the record high is the critical mark.
        let marks = WarningEvaluator.levelMarks(["MHW": 4.12, "HSW": 3.1, "HHW": 5.28])
        #expect(marks?.warning == LevelMarks.Mark(name: "MHW", value: 4.12))
        #expect(marks?.critical == LevelMarks.Mark(name: "HHW", value: 5.28))
        #expect(WarningEvaluator.levelMarks(["MHW": 4.0])?.critical == nil)
        #expect(WarningEvaluator.levelMarks(["MW": 2.0, "HHW": 5.0]) == nil)
    }

    @Test func aGaugeIsJudgedAgainstItsOwnMarks() throws {
        let marks: [String: Any] = ["icon": "water.waves", "marks": ["M_I": 3.0, "M_II": 3.4]]
        let high = self.reading(
            .water(.level), current: Measurement(value: 345, unit: UnitLength.centimeters), sourceID: "celle", customData: marks,
            name: "CELLE")
        let defaults = try TemporaryUserDefaults.make()
        let assessment = WarningEvaluator.assessments(readings: [high], defaults: defaults, now: Self.now).first
        #expect(assessment?.key == "level.marks.celle")
        #expect(assessment?.level == .critical)
        #expect(assessment?.body == "CELLE: 3.45 m, at or above flood stage II at 3.40 m.")
        // A gauge without marks raises nothing.
        let plain = self.reading(.water(.level), current: Measurement(value: 9, unit: UnitLength.meters), sourceID: "canal")
        #expect(WarningEvaluator.assessments(readings: [plain], defaults: defaults, now: Self.now).isEmpty)
    }

    @Test func aProvidersForecastCountsItsWorstHourWithinADay() throws {
        let unit = UnitConcentrationMass.microgramsPerCubicMeter
        let uba = self.forecast(.provider("UBA"), [-2: 900, 5: 40, 8: 62, 30: 500], unit)
        let reading = self.reading(
            .particle(.pm10), current: Measurement(value: 20, unit: unit), sourceID: "DEBE010", forecasts: [.particle(.pm10): uba])
        let defaults = try TemporaryUserDefaults.make()
        let assessments = WarningEvaluator.assessments(readings: [reading], defaults: defaults, now: Self.now)
            .filter { $0.key == "particle.pm10.DEBE010" }
        // The past hour and the one beyond the day do not count; the worst hour between does, as a second input on the same key.
        #expect(assessments.map { $0.input } == ["current", "forecast"])
        #expect(assessments.map { $0.level } == [.normal, .warning])
        #expect(assessments.last?.body.hasPrefix("Tiergarten: 62 µg/m³ expected ") == true)
        #expect(assessments.last?.body.contains("(UBA forecast)") == true)
    }

    @Test func theAppsOwnEstimateNeverWarns() throws {
        let unit = UnitConcentrationMass.microgramsPerCubicMeter
        let estimate = self.forecast(.estimate("trend"), [3: 900], unit)
        let reading = self.reading(
            .particle(.pm10), current: Measurement(value: 20, unit: unit), sourceID: "DEBE010", forecasts: [.particle(.pm10): estimate])
        let defaults = try TemporaryUserDefaults.make()
        let assessments = WarningEvaluator.assessments(readings: [reading], defaults: defaults, now: Self.now)
        #expect(assessments.contains { $0.input == "forecast" } == false)
    }

    @Test func eachForecastWarnsOnlyWhileItsOwnSwitchIsOn() throws {
        let unit = UnitConcentrationMass.microgramsPerCubicMeter
        let air = self.reading(
            .particle(.pm10), current: Measurement(value: 20, unit: unit), sourceID: "DEBE010",
            forecasts: [.particle(.pm10): self.forecast(.provider("UBA"), [3: 900], unit)])
        let marks: [String: Any] = ["icon": "water.waves", "marks": ["M_I": 3.0, "M_II": 3.4]]
        let gauge = self.reading(
            .water(.level), current: Measurement(value: 2, unit: UnitLength.meters), sourceID: "celle", customData: marks, name: "CELLE",
            forecasts: [.water(.level): self.forecast(.provider("PEGELONLINE"), [3: 3.5], UnitLength.meters)])
        func forecastKeys(_ defaults: UserDefaults) -> [String] {
            return WarningEvaluator.assessments(readings: [air, gauge], defaults: defaults, now: Self.now).filter { $0.input == "forecast" }.map(
                \.key)
        }
        let everything = try TemporaryUserDefaults.make()
        #expect(forecastKeys(everything) == ["particle.pm10.DEBE010", "level.marks.celle"])
        let particlesOff = try TemporaryUserDefaults.make()
        particlesOff.set(false, forKey: ForecastFamily.particles.key)
        #expect(forecastKeys(particlesOff) == ["level.marks.celle"])
        let levelOff = try TemporaryUserDefaults.make()
        levelOff.set(false, forKey: ForecastFamily.level.key)
        #expect(forecastKeys(levelOff) == ["particle.pm10.DEBE010"])
    }

    @Test func aGaugesForecastIsJudgedAgainstItsMarks() throws {
        let marks: [String: Any] = ["icon": "water.waves", "marks": ["M_I": 3.0, "M_II": 3.4]]
        let wv = self.forecast(.provider("PEGELONLINE"), [2: 2.8, 6: 3.2, 12: 3.1, 40: 5.0], UnitLength.meters)
        let gauge = self.reading(
            .water(.level), current: Measurement(value: 250, unit: UnitLength.centimeters), sourceID: "celle", customData: marks,
            name: "CELLE", forecasts: [.water(.level): wv])
        let defaults = try TemporaryUserDefaults.make()
        let assessments = WarningEvaluator.assessments(readings: [gauge], defaults: defaults, now: Self.now)
        #expect(assessments.map { $0.key } == ["level.marks.celle", "level.marks.celle"])
        #expect(assessments.map { $0.input } == ["current", "forecast"])
        #expect(assessments.map { $0.level } == [.normal, .warning])
        let body = assessments.last?.body ?? ""
        #expect(body.hasPrefix("CELLE: 3.20 m expected ") == true)
        #expect(body.hasSuffix(", at or above flood stage I at 3.00 m (PEGELONLINE forecast).") == true)
        // An estimate for the same gauge would not count.
        let estimated = self.reading(
            .water(.level), current: Measurement(value: 250, unit: UnitLength.centimeters), sourceID: "celle", customData: marks,
            name: "CELLE", forecasts: [.water(.level): self.forecast(.estimate("trend"), [6: 3.9], UnitLength.meters)])
        #expect(WarningEvaluator.assessments(readings: [estimated], defaults: defaults, now: Self.now).map { $0.input } == ["current"])
    }

    @Test func hazardsAreJudgedBySeverityOnePerWarning() throws {
        func hazard(_ id: String, _ severity: Hazard.Severity) -> Hazard {
            return Hazard(
                id: id, feed: .dwd, event: nil, headline: "Sturmböen", description: "", instruction: nil, severity: severity, sent: Self.now,
                expires: nil, areaDescription: "Berlin", location: Self.hkw, distance: 0, placemark: nil)
        }
        let defaults = try TemporaryUserDefaults.make()
        let assessments = WarningEvaluator.assessments(
            hazards: [hazard("a", .minor), hazard("b", .moderate), hazard("c", .extreme)], defaults: defaults)
        #expect(assessments.map { $0.key } == ["hazard.a", "hazard.b", "hazard.c"])
        #expect(assessments.map { $0.level } == [.normal, .warning, .critical])
        #expect(assessments[1].title == "Sturmböen")
        #expect(assessments[1].body == "Moderate · Berlin")
    }

    @Test func fuelIsJudgedByTheCheapestOpenStation() throws {
        func station(_ id: String, _ e5: Double, open: Bool = true, distance: Double = 1000) -> FuelStation {
            return FuelStation(
                id: id, name: id, brand: nil, street: nil, houseNumber: nil, location: Self.hkw, distance: distance, isOpen: open,
                prices: [.e5: e5])
        }
        let stations = [station("shut", 1.50, open: false), station("far", 2.059, distance: 5000), station("near", 2.059), station("dear", 2.30)]
        let defaults = try TemporaryUserDefaults.make()
        let assessments = WarningEvaluator.assessments(stations: stations, fuel: .e5, radius: 10, defaults: defaults)
        #expect(assessments.count == 1)
        #expect(assessments.first?.key == "fuel.price")
        #expect(assessments.first?.level == .warning)
        #expect(assessments.first?.body.hasPrefix("Cheapest Super E5 within 10 km: 2.059 €/l at near.") == true)
        #expect(WarningEvaluator.assessments(stations: [], fuel: .e5, radius: 10, defaults: defaults).isEmpty)
        // With Open Stations Only off, as on the map, a closed station counts too.
        let withClosed = WarningEvaluator.assessments(stations: stations, fuel: .e5, radius: 10, openOnly: false, defaults: defaults)
        #expect(withClosed.first?.body.contains("at shut.") == true)
        #expect(withClosed.first?.level == .normal)
    }
}
