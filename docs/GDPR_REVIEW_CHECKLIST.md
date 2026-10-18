# Weatherstep — GDPR and privacy review checklist

This checklist records the current privacy-by-design work. It does not certify
GDPR compliance; obtain legal review before public release.

## Completed in the current code

- [x] No Weatherstep account system or backend.
- [x] No analytics, advertising, tracking, or device fingerprinting code.
- [x] HealthKit reads are opt-in through Settings and iOS permission prompts.
- [x] Core Motion is used for the active running-session step metric.
- [x] Session steps are not written as a duplicate HealthKit sample.
- [x] Location permission text explains weather and workout use.
- [x] Workout location updates stop when the workout stops.
- [x] Optional route export is explicit and separately described.
- [x] Preferences and export journal identifiers stay in local storage.
- [x] Safety disclaimer appears in Settings and alongside active safety alerts.
- [x] Full Privacy Policy and Impressum are readable inside the app.
- [x] `PrivacyInfo.xcprivacy` declares the UserDefaults required reason and
  tracking disabled.

## Must be confirmed before public distribution

- [ ] Confirm controller identity, legal form, address, and contact details.
- [ ] Confirm the lawful basis for each processing activity with counsel. The
  current policy describes iOS permission/consent flows but is not legal advice.
- [ ] Confirm whether a Data Protection Impact Assessment is appropriate for
  continuous workout location and health-related processing.
- [ ] Review Apple WeatherKit, MapKit, HealthKit, and Apple Developer terms for
  the final account, entitlement, and distribution setup.
- [ ] Confirm Apple’s role and the correct App Store privacy-label treatment for
  WeatherKit/MapKit requests.
- [ ] Publish the Privacy Policy at a stable HTTPS URL and add it to App Store
  Connect.
- [ ] Provide an operational process for privacy requests sent to the listed
  email address, including identity verification and response deadlines.
- [ ] Confirm retention/deletion behavior for local export journals and Apple
  Health records in user-facing support guidance.
- [ ] Complete App Store Connect age-rating, privacy, and support metadata.
- [ ] Have the Privacy Policy, Impressum, and any future Terms of Use reviewed
  by a qualified lawyer before monetization or a broad public launch.

## Open hosting decision

`docs/privacy.html` is ready to publish, but the public host is intentionally
not selected. Resolve the GitHub account issue or use a personal domain before
adding a URL to the app or App Store Connect.
