import Foundation
import Testing
@testable import Weatherstep

struct WeatherTimelineTests {
    private static let start = Date(timeIntervalSince1970: 1_759_755_600)

    @Test func timelineIncludesCurrentAndTheNextFourDistinctHours() {
        let forecast = Self.forecast(hourOffsets: [0, 1, 2, 3, 4, 5])

        let items = WeatherTimelineBuilder.items(from: forecast)

        #expect(items.count == 5)
        #expect(items.first?.isCurrent == true)
        #expect(items.map(\.date) == [
            Self.start,
            Self.start.addingTimeInterval(3600),
            Self.start.addingTimeInterval(7200),
            Self.start.addingTimeInterval(10800),
            Self.start.addingTimeInterval(14400)
        ])
    }

    @Test func timelineSortsUnorderedHourlyDataAndDoesNotDuplicateCurrentBucket() {
        let forecast = Self.forecast(hourOffsets: [3, 0, 2, 1, 0])

        let items = WeatherTimelineBuilder.items(from: forecast, futureHourLimit: 3)

        #expect(items.map(\.date) == [
            Self.start,
            Self.start.addingTimeInterval(3600),
            Self.start.addingTimeInterval(7200),
            Self.start.addingTimeInterval(10800)
        ])
    }

    private static func forecast(hourOffsets: [Int]) -> SessionForecast {
        let current = WeatherSnapshot(
            date: Self.start,
            condition: .clear,
            temperatureC: 18,
            apparentTemperatureC: 18,
            windSpeedMPS: 2,
            precipitationProbability: 0,
            isDaylight: true
        )
        let hourly = hourOffsets.map { offset in
            HourlyWeather(
                date: Self.start.addingTimeInterval(TimeInterval(offset) * 3600),
                condition: offset.isMultiple(of: 2) ? .clear : .rain,
                temperatureC: 18 + Double(offset),
                apparentTemperatureC: 18 + Double(offset),
                windSpeedMPS: 2,
                precipitationProbability: offset.isMultiple(of: 2) ? 0 : 0.8,
                isDaylight: true
            )
        }
        return SessionForecast(current: current, hourly: hourly, source: .mock)
    }
}
