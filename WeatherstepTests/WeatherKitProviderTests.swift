import Foundation
import Testing
@testable import Weatherstep

/// WeatherKit values are difficult to construct in a unit test because the SDK
/// owns their initializers. These tests exercise the provider's pure mapping
/// seam with the same primitive fields the SDK exposes.
struct WeatherKitProviderTests {
    private let detailsURL = URL(string: "https://alerts.example.test/warning/42")!
    private let requestDate = Date(timeIntervalSince1970: 1_759_755_600)
    private let expirationDate = Date(timeIntervalSince1970: 1_759_759_200)

    @Test func governmentSeverityMapsWithoutGuessingUnknownValues() {
        #expect(WeatherKitProvider.safetySeverity(forGovernmentSeverity: "minor") == .advisory)
        #expect(WeatherKitProvider.safetySeverity(forGovernmentSeverity: "moderate") == .warning)
        #expect(WeatherKitProvider.safetySeverity(forGovernmentSeverity: "severe") == .severe)
        #expect(WeatherKitProvider.safetySeverity(forGovernmentSeverity: "extreme") == .severe)
        #expect(WeatherKitProvider.safetySeverity(forGovernmentSeverity: "future-value") == .advisory)
    }

    @Test func primitiveAlertMappingPreservesOfficialFieldsAndRequestMetadata() {
        let warning = WeatherKitProvider.makeOfficialAlert(
            summary: "Avertissement de pluie",
            source: "Météo-France",
            detailsURL: detailsURL,
            severityRawValue: "unknown",
            expirationDate: expirationDate,
            metadataDate: requestDate
        )

        #expect(warning.summary == "Avertissement de pluie")
        #expect(warning.source == "Météo-France")
        #expect(warning.detailsURL == detailsURL)
        #expect(warning.expirationDate == expirationDate)
        #expect(warning.metadataDate == requestDate)
        #expect(warning.severity == .advisory)
        #expect(warning.id == OfficialWeatherAlert.stableID(source: warning.source, detailsURL: warning.detailsURL))
    }

    @Test func officialIdentityIsStableAndChangesWithItsSourceOrURL() {
        let first = OfficialWeatherAlert.stableID(source: "Source A", detailsURL: detailsURL)
        let same = OfficialWeatherAlert.stableID(source: "Source A", detailsURL: detailsURL)
        let otherSource = OfficialWeatherAlert.stableID(source: "Source B", detailsURL: detailsURL)
        let otherURL = OfficialWeatherAlert.stableID(
            source: "Source A",
            detailsURL: URL(string: "https://alerts.example.test/warning/43")!
        )

        #expect(first == same)
        #expect(first != otherSource)
        #expect(first != otherURL)
        #expect(first.hasPrefix("official."))
    }

    @Test func appleAttributionCarriesBothMarksAndLegalPage() {
        let attribution = WeatherAttributionMetadata(
            serviceName: "Apple Weather",
            combinedMarkLightURL: URL(string: "https://weather.example.test/light")!,
            combinedMarkDarkURL: URL(string: "https://weather.example.test/dark")!,
            legalPageURL: URL(string: "https://weather.example.test/legal")!
        )

        #expect(attribution.serviceName == "Apple Weather")
        #expect(attribution.combinedMarkLightURL.absoluteString.hasSuffix("/light"))
        #expect(attribution.combinedMarkDarkURL.absoluteString.hasSuffix("/dark"))
        #expect(attribution.legalPageURL.absoluteString.hasSuffix("/legal"))
    }
}
