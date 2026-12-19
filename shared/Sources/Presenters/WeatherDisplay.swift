import DoomKitProcess
import Foundation

/// What both Weather screens show of WeatherKit's forecast: which charts, their titles, and the warning limit drawn across a chart.
enum WeatherDisplay {
    /// The rule whose warning limit is drawn across the felt temperature chart.
    static let heatRule = WarningRule.catalogue.first { $0.id == "weather.heat" }

    /// Where the heat warning limit is stored, so a chart can observe it and redraw its line when the user changes the limit.
    static let heatWarningKey = Self.heatRule.map { WarningPreferences.warningKey($0) } ?? "warning.weather.heat.warning"

    static func title(for selector: ProcessSelector.Forecast) -> String {
        switch selector {
            case .temperature: return "Temperature (actual)"
            case .apparentTemperature: return "Temperature (feels like)"
            case .dewPoint: return "Dew Point"
            case .humidity: return "Humidity"
            case .precipitationChance: return "Precipitation Chance"
            case .precipitationAmount: return "Precipitation Amount"
            case .snowfallAmount: return "Snowfall Amount"
            case .pressure: return "Pressure"
            case .visibility: return "Visibility"
            case .cloudCover: return "Cloud Cover"
            case .windSpeed: return "Wind Speed"
            case .windGust: return "Wind Gusts"
        }
    }

    /// The value a series must exceed somewhere for its chart to show. Temperatures are data at any value: with the default of zero, a
    /// day of frost hid the temperature, felt temperature and dew point charts. The other series are only worth a chart once one of their
    /// values is above zero.
    static func threshold(for selector: ProcessSelector.Forecast) -> Double {
        switch selector {
            case .temperature: return -.infinity
            case .apparentTemperature: return -.infinity
            case .dewPoint: return -.infinity
            default: return 0.0
        }
    }

    /// The forecast series that have a chart, in the order the screens show them.
    static func selectors(in reading: ProcessReading?) -> [ProcessSelector.Forecast] {
        guard let reading else {
            return []
        }
        return ProcessSelector.Forecast.allCases.filter { reading.isAvailable(selector: .forecast($0), treshold: Self.threshold(for: $0)) }
    }

    /// The warning limit to draw across a chart, in the unit of its values, or nil. Only the felt temperature has one, the user's own heat
    /// warning limit, which is the value the heat notice is judged against. It is left out when it lies outside the chart's range: the y
    /// scale is pinned to the range, and a line outside it would be drawn over the axis labels instead of stretching the chart.
    static func limit(for selector: ProcessSelector.Forecast, unit: Dimension?, range: ClosedRange<Double>?, defaults: UserDefaults = .standard) -> Double? {
        guard selector == .apparentTemperature else {
            return nil
        }
        guard let rule = Self.heatRule else {
            return nil
        }
        guard let ruleUnit = rule.unit else {
            return nil
        }
        guard let unit else {
            return nil
        }
        guard let range else {
            return nil
        }
        let warning = WarningPreferences.limits(for: rule, defaults: defaults).warning
        let value = Measurement<Dimension>(value: warning, unit: ruleUnit).converted(to: unit).value
        if range.contains(value) == false {
            return nil
        }
        return value
    }
}
