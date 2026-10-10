import Foundation
import Combine

/// Owns the app's weather state: current location, forecast, derived safety
/// alerts, and which source answered.
///
/// Views observe this and never talk to a provider directly. Failures are
/// deliberately quiet — weather is ambient context, so a network problem must
/// leave the app fully usable rather than showing an error dialog.
final class WeatherStore: ObservableObject {
    /// Coarse state for the UI (and the debug menu).
    enum Status: Equatable {
        case idle
        case loading
        case loaded
        /// Weather is not available right now, with a short reason for the
        /// debug menu. The dashboard shows a neutral placeholder, not this text.
        case unavailable(String)

        var isUnavailable: Bool {
            if case .unavailable = self { return true }
            return false
        }
    }

    // MARK: Published state

    @Published private(set) var forecast: SessionForecast?
    /// Safety alerts for the current window, most urgent first.
    @Published private(set) var alerts: [SafetyAlert] = []
    @Published private(set) var comfortAlerts: [SafetyAlert] = []
    @Published private(set) var forecastLoadedAt: Date?
    @Published var comfortUpdatesEnabled: Bool {
        didSet { defaults.set(comfortUpdatesEnabled, forKey: "weather.comfortUpdatesEnabled") }
    }

    var sessionAlerts: [SafetyAlert] {
        alerts + (comfortUpdatesEnabled ? comfortAlerts : [])
    }

    var activityAlert: SafetyAlert? { sessionAlerts.first }
    @Published private(set) var status: Status = .idle
    /// The source that actually produced `forecast` — not necessarily the
    /// preferred one, which is how a fallback stays visible to the user.
    @Published private(set) var activeSource: WeatherSource?

    /// Changing this takes effect on the next refresh and persists immediately.
    @Published var sourcePreference: WeatherSourcePreference {
        didSet {
            guard sourcePreference != oldValue else { return }
            sourcePreference.store(in: defaults)
            // A newly chosen source invalidates the cached WeatherKit failure.
            weatherKitUnavailableThisLaunch = false
        }
    }

    // MARK: Derived

    /// The alert that should drive the Live Activity banner and the in-app
    /// banner: the most urgent one, which the evaluator already sorted first.
    var mostUrgentAlert: SafetyAlert? { alerts.first }

    /// One-line comfort summary for the weather header.
    var outfitAdvice: String? {
        forecast.map { OutfitAdvice.advice(for: $0.current) }
    }

    // MARK: Dependencies

    private let coordinateProvider: CoordinateProvider
    private let providerFactory: (WeatherSource) -> WeatherProvider
    private let evaluator: SafetyEvaluator
    private let now: () -> Date
    private let defaults: UserDefaults
    private let minimumRefreshInterval: TimeInterval

    private var lastSuccessfulLoad: Date?
    private var isLoading = false
    /// Set once a WeatherKit call fails as "unavailable". Without this, every
    /// refresh in the current state would spend a doomed request before falling
    /// back to Open-Meteo.
    private var weatherKitUnavailableThisLaunch = false

    /// Open Workout has no goal duration, so the honest window is "the next few
    /// hours" rather than a precise session length. Set-Duration Goal mode (v2)
    /// will pass a real value here.
    ///
    /// `nonisolated` so it can be used as a default argument value, which is
    /// evaluated outside the actor.
    nonisolated static let defaultForecastWindow: TimeInterval = 4 * 3600

    // Explicitly main-actor isolated: the body resolves the provider factory,
    // which is main-actor isolated, so an implicitly nonisolated initializer
    // could not legally reference it.
    @MainActor
    init(
        // Dependencies default to nil rather than to a constructed instance:
        // default-argument expressions are evaluated in a nonisolated context,
        // and these types are main-actor isolated. Resolving them in the body
        // keeps every default callable.
        coordinateProvider: CoordinateProvider? = nil,
        providerFactory: ((WeatherSource) -> WeatherProvider)? = nil,
        evaluator: SafetyEvaluator? = nil,
        sourcePreference: WeatherSourcePreference? = nil,
        minimumRefreshInterval: TimeInterval = 600,
        now: @escaping () -> Date = Date.init,
        defaults: UserDefaults = .standard
    ) {
        self.coordinateProvider = coordinateProvider ?? DeviceCoordinateProvider()
        self.providerFactory = providerFactory ?? WeatherProviderFactory.make
        self.evaluator = evaluator ?? SafetyEvaluator()
        self.minimumRefreshInterval = minimumRefreshInterval
        self.now = now
        self.defaults = defaults
        self.comfortUpdatesEnabled = defaults.bool(forKey: "weather.comfortUpdatesEnabled")
        self.sourcePreference = sourcePreference ?? WeatherSourcePreference.stored(in: defaults)
    }

    // MARK: Loading

    /// Refreshes the forecast unless one was fetched within
    /// `minimumRefreshInterval` and `force` is false.
    ///
    /// Never throws: an unavailable forecast is a valid state, not an error for
    /// the caller to handle.
    func refresh(force: Bool = false, duration: TimeInterval = WeatherStore.defaultForecastWindow) async {
        if !force,
           let lastSuccessfulLoad,
           now().timeIntervalSince(lastSuccessfulLoad) < minimumRefreshInterval {
            return
        }
        // Overlapping refreshes (view appear + session loop) shouldn't stack up
        // duplicate network calls.
        guard !isLoading else { return }

        isLoading = true
        status = .loading
        defer { isLoading = false }

        do {
            let coordinate = try await coordinateProvider.currentCoordinate()
            let (forecast, source) = try await loadForecast(coordinate: coordinate, duration: duration)
            self.forecast = forecast
            self.alerts = evaluator.alerts(for: forecast)
            self.comfortAlerts = ComfortEvaluator().alerts(for: forecast, now: now())
            self.activeSource = source
            self.lastSuccessfulLoad = now()
            self.forecastLoadedAt = now()
            self.status = .loaded
        } catch {
            // Keep the last good forecast and its alerts on screen: stale weather
            // is more useful than no weather, and the header still shows it.
            self.status = .unavailable(Self.reason(for: error))
            if self.forecast == nil { self.alerts = [] }
        }
    }

    /// Seeds the store with a forecast that was produced elsewhere.
    ///
    /// Exists so SwiftUI previews (and tests) can render a specific weather
    /// state without a location fix, a network, or an async refresh. Internal,
    /// so it can't be reached from outside the module, and deliberately not
    /// DEBUG-gated because `#Preview` bodies compile in every configuration.
    func seedForecast(_ forecast: SessionForecast) {
        self.forecast = forecast
        self.alerts = evaluator.alerts(for: forecast)
        self.comfortAlerts = ComfortEvaluator().alerts(for: forecast, now: now())
        self.activeSource = forecast.source
        self.lastSuccessfulLoad = now()
        self.forecastLoadedAt = now()
        self.status = .loaded
    }

    /// Walks the candidate sources and returns the first success.
    private func loadForecast(coordinate: Coordinate, duration: TimeInterval) async throws -> (SessionForecast, WeatherSource) {
        let candidates = sourcePreference.candidateSources(weatherKitUsable: !weatherKitUnavailableThisLaunch)
        var lastError: Error = WeatherProviderError.unavailable(reason: "no weather source configured")

        for source in candidates {
            do {
                let forecast = try await providerFactory(source).fetchForecast(for: coordinate, duration: duration)
                return (forecast, source)
            } catch {
                lastError = error
                if source == .weatherKit,
                   let providerError = error as? WeatherProviderError,
                   providerError.isUnavailable {
                    weatherKitUnavailableThisLaunch = true
                }
                if !sourcePreference.allowsFallback { break }
            }
        }

        throw lastError
    }

    private static func reason(for error: Error) -> String {
        if let providerError = error as? WeatherProviderError {
            return providerError.errorDescription ?? "Weather unavailable"
        }
        return error.localizedDescription
    }
}
