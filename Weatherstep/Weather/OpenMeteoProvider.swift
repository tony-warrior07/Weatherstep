import Foundation

/// WeatherProvider backed by Open-Meteo (https://open-meteo.com).
///
/// Why this exists: Apple WeatherKit requires the paid Apple Developer Program
/// membership plus the WeatherKit capability on the App ID, neither of which is
/// in place yet (TASKS.md Phase 0). Open-Meteo needs no API key, so
/// the app can fetch *real* weather during development instead of only fake
/// data. It is not the intended v1 release source — its free tier is
/// non-commercial (no uptime guarantee), so WeatherKit remains the release
/// provider and this one is the development/testing path.
///
/// Every request sets `timeformat=unixtime`, so timestamps arrive as plain
/// epoch seconds and there is no local-time/UTC parsing to get wrong.
final class OpenMeteoProvider: WeatherProvider {
    private let session: URLSession
    private let now: () -> Date
    private static let endpoint = URL(string: "https://api.open-meteo.com/v1/forecast")!

    init(session: URLSession = .shared, now: @escaping () -> Date = Date.init) {
        self.session = session
        self.now = now
    }

    func fetchForecast(for coordinate: Coordinate, duration: TimeInterval) async throws -> SessionForecast {
        let window = duration.clampedForecastWindow

        var components = URLComponents(url: Self.endpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(coordinate.longitude)),
            // Only parameters documented for both `current` and `hourly`; an
            // unsupported name makes Open-Meteo answer 400, not ignore it.
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m"),
            URLQueryItem(name: "hourly", value: "temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m,precipitation_probability"),
            URLQueryItem(name: "wind_speed_unit", value: "ms"),
            URLQueryItem(name: "timezone", value: "auto"),
            // Timestamps as epoch seconds: no timezone parsing involved.
            URLQueryItem(name: "timeformat", value: "unixtime"),
            // forecast_hours counts from the current hour, which is exactly the
            // window we want, and keeps the payload small.
            URLQueryItem(name: "forecast_hours", value: String(max(2, window.forecastHours + 1)))
        ]

        guard let url = components?.url else {
            throw WeatherProviderError.badResponse(reason: "could not build request URL")
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = WeatherProviderDefaults.requestTimeout

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw WeatherProviderError.requestFailed(underlying: error)
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw WeatherProviderError.badResponse(reason: "HTTP \(http.statusCode)")
        }

        return try Self.makeForecast(from: data, window: window, now: now())
    }

    // MARK: - Pure decoding (unit-tested without a network call)

    /// Turns an Open-Meteo payload into a `SessionForecast`.
    ///
    /// Split out from the network call on purpose: this is where every piece of
    /// provider-specific knowledge lives (WMO codes, epoch timestamps, the
    /// zipped hourly arrays), so `OpenMeteoProviderTests` can pin it down with a
    /// JSON fixture instead of a live request.
    static func makeForecast(from data: Data, window: TimeInterval, now: Date) throws -> SessionForecast {
        let payload: APIResponse
        do {
            payload = try JSONDecoder().decode(APIResponse.self, from: data)
        } catch {
            throw WeatherProviderError.badResponse(reason: "could not decode payload: \(error.localizedDescription)")
        }

        let hourly = makeHourly(payload.hourly, window: window, now: now)
        guard let current = makeCurrent(payload.current, fallingBackTo: hourly.first) else {
            throw WeatherProviderError.badResponse(reason: "no usable current conditions")
        }

        return SessionForecast(current: current, hourly: hourly, source: .openMeteo)
    }

    private static func makeCurrent(_ block: APIResponse.CurrentBlock?, fallingBackTo hour: HourlyWeather?) -> WeatherSnapshot? {
        if let block, let temperature = block.temperature2m, let code = block.weatherCode {
            let condition = condition(forWMOCode: code)
            return WeatherSnapshot(
                date: Date(timeIntervalSince1970: block.time),
                condition: condition,
                temperatureC: temperature,
                apparentTemperatureC: block.apparentTemperature ?? temperature,
                windSpeedMPS: block.windSpeed10m ?? 0,
                // `current` cannot report precipitation probability, so carry it
                // over from the matching hour rather than inventing a value.
                precipitationProbability: hour?.precipitationProbability ?? 0,
                isDaylight: (block.isDay ?? 1) == 1
            )
        }
        guard let hour else { return nil }
        return WeatherSnapshot(
            date: hour.date,
            condition: hour.condition,
            temperatureC: hour.temperatureC,
            apparentTemperatureC: hour.apparentTemperatureC,
            windSpeedMPS: hour.windSpeedMPS,
            precipitationProbability: hour.precipitationProbability,
            isDaylight: hour.isDaylight
        )
    }

    private static func makeHourly(_ block: APIResponse.HourlyBlock?, window: TimeInterval, now: Date) -> [HourlyWeather] {
        guard let block else { return [] }

        // The arrays are parallel but any element can be null, so a missing
        // temperature or code means "drop this hour", not "crash later".
        let count = block.time.count
        var hours: [HourlyWeather] = []
        hours.reserveCapacity(count)

        for index in 0..<count {
            guard let temperature = block.value(block.temperature2m, at: index),
                  let code = block.value(block.weatherCode, at: index) else { continue }

            let date = Date(timeIntervalSince1970: block.time[index])
            let isDaylight = (block.value(block.isDay, at: index) ?? 1) == 1
            hours.append(HourlyWeather(
                date: date,
                condition: condition(forWMOCode: code),
                temperatureC: temperature,
                apparentTemperatureC: block.value(block.apparentTemperature, at: index) ?? temperature,
                windSpeedMPS: block.value(block.windSpeed10m, at: index) ?? 0,
                precipitationProbability: (block.value(block.precipitationProbability, at: index) ?? 0) / 100,
                isDaylight: isDaylight
            ))
        }

        // Trim to the session window. forecast_hours already starts at the
        // current hour, so only the upper bound needs clipping.
        let end = now.addingTimeInterval(window)
        return hours.filter { $0.date <= end }
    }

    /// Maps a WMO weather interpretation code (the `weather_code` field) to our
    /// own condition vocabulary.
    ///
    /// Reference: Open-Meteo's WMO code table. Unknown codes degrade to
    /// `.overcast` — visually neutral and triggers no safety rule — rather than
    /// being treated as clear sky.
    static func condition(forWMOCode code: Int) -> WeatherCondition {
        switch code {
        case 0:              return .clear
        case 1:              return .mostlyClear
        case 2:              return .partlyCloudy
        case 3:              return .overcast
        case 45, 48:         return .fog
        case 51, 53, 55,     // drizzle
             56, 57:         return .drizzle   // freezing drizzle
        case 61, 63,         // light/moderate rain
             66:             return .rain      // freezing rain
        case 65, 67:         return .heavyRain // heavy rain / heavy freezing rain
        case 71, 73, 75, 77, // snow fall, snow grains
             85, 86:         return .snow      // snow showers
        case 80, 81:         return .rain      // rain showers
        case 82:             return .heavyRain // violent rain showers
        case 95, 96, 99:     return .thunderstorm
        default:             return .overcast
        }
    }

    // MARK: - Wire types

    private struct APIResponse: Decodable {
        let current: CurrentBlock?
        let hourly: HourlyBlock?

        struct CurrentBlock: Decodable {
            let time: Double
            let temperature2m: Double?
            let apparentTemperature: Double?
            let weatherCode: Int?
            let isDay: Int?
            let windSpeed10m: Double?

            enum CodingKeys: String, CodingKey {
                case time
                case temperature2m = "temperature_2m"
                case apparentTemperature = "apparent_temperature"
                case weatherCode = "weather_code"
                case isDay = "is_day"
                case windSpeed10m = "wind_speed_10m"
            }
        }

        struct HourlyBlock: Decodable {
            let time: [Double]
            let temperature2m: [Double?]?
            let apparentTemperature: [Double?]?
            let weatherCode: [Int?]?
            let isDay: [Int?]?
            let windSpeed10m: [Double?]?
            let precipitationProbability: [Double?]?

            enum CodingKeys: String, CodingKey {
                case time
                case temperature2m = "temperature_2m"
                case apparentTemperature = "apparent_temperature"
                case weatherCode = "weather_code"
                case isDay = "is_day"
                case windSpeed10m = "wind_speed_10m"
                case precipitationProbability = "precipitation_probability"
            }

            /// Bounds-checked, optional-preserving read of a parallel array.
            func value<T>(_ array: [T?]?, at index: Int) -> T? {
                guard let array, index >= 0, index < array.count else { return nil }
                return array[index]
            }
        }
    }
}
