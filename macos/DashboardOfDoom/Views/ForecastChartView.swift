import Charts
import DoomKitProcess
import SwiftUI

struct ForecastChartView: View {
    @Environment(ForecastPresenter.self) private var presenter
    @State private var timestamp: Date?
    // Observed so that the limit line follows a change in the Notify settings at once.
    @AppStorage(WeatherDisplay.heatWarningKey) private var heatWarning: Double = 32
    let selector: ProcessSelector

    /// The forecast series this chart draws, for its title and its warning limit.
    private var forecast: ProcessSelector.Forecast? {
        if case .forecast(let forecast) = self.selector {
            return forecast
        }
        return nil
    }

    /// The user's warning limit across the chart, where the chart has one and it lies in the chart's range.
    private var limit: Double? {
        guard let forecast = self.forecast else {
            return nil
        }
        let unit = self.presenter.measurements[self.selector]?.first?.value.unit
        return WeatherDisplay.limit(for: forecast, unit: unit, range: self.presenter.range[self.selector])
    }

    var body: some View {
        VStack {
            HStack(alignment: .bottom) {
                Text(self.forecast.map { WeatherDisplay.title(for: $0) } ?? "")
                Spacer()
            }
            let _ = self.heatWarning
            Chart {
                ForEach(presenter.measurements[selector] ?? []) { measurement in
                    AreaMark(
                        x: .value("Date", Date.round(from: measurement.timestamp, strategy: .previousHour) ?? Date.now),
                        yStart: .value("Forecast", presenter.range[selector]?.lowerBound ?? 0.0),
                        yEnd: .value("Forecast", measurement.value.value)
                    )
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(Gradient.linear)
                }

                // The heat warning limit, where the chart's range reaches it.
                if let limit = self.limit {
                    RuleMark(y: .value("Heat Warning", limit))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .foregroundStyle(Color.red.opacity(0.67))
                        .accessibilityLabel("Heat warning limit")
                }

                if let measurement = presenter.current[selector] {
                    RuleMark(x: .value("Date", measurement.timestamp))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                    PointMark(
                        x: .value("Date", measurement.timestamp),
                        y: .value("Forecast", measurement.value.value)
                    )
                    .symbolSize(CGSize(width: 7, height: 7))
                    .annotation(position: .topTrailing, spacing: 0, overflowResolution: .init(x: .fit, y: .fit)) {
                        VStack {
                            Text(String(format: "%@ %@", measurement.timestamp.dateString(), measurement.timestamp.timeString()))
                                .font(.footnote)
                            HStack {
                                if let icon = measurement.customData?["icon"] as? String {
                                    Image(systemName: icon)
                                }
                                Text(String(format: "%.1f%@", measurement.value.value, measurement.value.unit.symbol))
                                if let icon = presenter.trend[selector] {
                                    Image(systemName: icon)
                                }
                            }
                            .font(.headline)
                        }
                        .padding(7)
                        .padding(.horizontal, 7)
                        .quality(measurement.quality, opaque: false)
                    }
                }

                if let timestamp = self.timestamp {
                    if let measurement = presenter.measurements[selector]?.first(where: { $0.timestamp == timestamp }) {
                        RuleMark(x: .value("Date", Date.round(from: timestamp, strategy: .previousHour) ?? Date.now))
                            .lineStyle(StrokeStyle(lineWidth: 1))
                        PointMark(
                            x: .value("Date", timestamp),
                            y: .value("Forecast", measurement.value.value)
                        )
                        .symbolSize(CGSize(width: 7, height: 7))
                        .annotation(position: .bottomTrailing, spacing: 0, overflowResolution: .init(x: .fit, y: .fit)) {
                            VStack {
                                Text(String(format: "%@ %@", timestamp.dateString(), timestamp.timeString()))
                                    .font(.footnote)
                                HStack {
                                    if let icon = measurement.customData?["icon"] as? String {
                                        Image(systemName: icon)
                                    }
                                    Text(String(format: "%.1f%@", measurement.value.value, measurement.value.unit.symbol))
                                        .font(.headline)
                                }
                            }
                            .padding(7)
                            .padding(.horizontal, 7)
                            .quality(measurement.quality)
                        }
                    }
                }
            }
            .chartYScale(domain: presenter.range[selector] ?? 0.0 ... 0.0)
            .chartOverlay { geometryProxy in
                GeometryReader { geometryReader in
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    let horizontalAmount = abs(value.translation.width)
                                    let verticalAmount = abs(value.translation.height)
                                    if horizontalAmount > verticalAmount * 2.0 {
                                        if let plotFrame = geometryProxy.plotFrame {
                                            let x = value.location.x - geometryReader[plotFrame].origin.x
                                            if let source: Date = geometryProxy.value(atX: x) {
                                                if let target = Date.round(from: source, strategy: .previousHour) {
                                                    self.timestamp = target
                                                }
                                            }
                                        }
                                    }
                                }
                                .onEnded { value in
                                    self.timestamp = nil
                                }
                        )
                }
            }
        }
    }
}
