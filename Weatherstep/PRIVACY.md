> **Draft — not final legal text.** This describes the current v1 implementation.
> Have it reviewed before publishing live or submitting to the App Store,
> especially once v1 has real users or any monetization begins.

# Privacy Policy — Weatherstep

**Last updated:** 13th October, 2026

## 1. Who is responsible for your data

Tony-Ethan Quentin Lübeck, Hofeweg 10, 02828 Görlitz,
tonyluebeck15@icloud.com ("we", "us") is the data controller for Weatherstep
under the GDPR and, where applicable, other regional privacy laws.

## 2. What data we collect and why

### a) Step count and health activity (via Apple HealthKit and Core Motion)

- **Purpose:** display daily steps, walking/running distance, and active
  calories; reconcile live workout steps; and save a completed running workout
  to Apple Health when you grant write access.
- **Legal basis:** Art. 6(1)(b) and Art. 9(2)(a) GDPR (app functionality and
  explicit consent through iOS's HealthKit and Core Motion permission prompts).
- **Storage:** daily activity is read from and remains in Apple HealthKit on
  your device. Weatherstep only performs these reads after you enable Apple
  Health activity in the app. During an active session, Core Motion supplies a
  low-latency step count for the workout screen and Live Activity. At the end
  of a workout, Weatherstep can save one completed running workout containing
  its activity type, duration, GPS distance, and optionally its GPS route to
  Apple Health.
- Weatherstep does **not** write the session step count back as a separate
  HealthKit step sample, because Apple Health already receives steps from the
  iPhone and Apple Watch and an additional overlapping sample could duplicate
  totals.
- Weatherstep does not transmit HealthKit or Core Motion values to us or any
  other party, and we do not operate a server that stores them.

### b) Location data (via Apple Core Location)

- **Purpose:** obtain a location-specific forecast, calculate distance during
  an active running workout, and optionally attach the recorded route to the
  Apple Health workout.
- **Legal basis:** Art. 6(1)(b) GDPR and your explicit consent via iOS's
  location permission prompt.
- **Storage:** the one-shot dashboard weather request uses a coarse location
  fix. During an active workout, GPS fixes and route points are processed on
  your device and stop when the workout ends. Route points are sent to Apple
  Health only when you enable route export and grant the relevant permission.
- When fetching a weather forecast, the coordinate is sent to Apple's WeatherKit
  service solely to generate that forecast. When rendering the map snapshot,
  the selected map center is sent to Apple's MapKit/Maps services to return
  map imagery. Weatherstep does not operate either service. See [Apple's
  Weather & Privacy page](https://www.apple.com/legal/privacy/data/en/weather/)
  and [Apple's Privacy Policy](https://www.apple.com/legal/privacy/en-ww/)
  for Apple's handling of these requests, which is independent of us. As
  Apple operates globally, a request may be processed on servers outside your
  country of residence; refer to Apple's privacy documentation for details on
  international handling.
- Weatherstep does not store a location history or transmit the workout route
  to Weatherstep's own server.

### c) App settings/preferences (local device storage)

- **Purpose:** remember your in-app preferences, such as Apple Health access,
  comfort-forecast opt-in, route export, and development weather-source
  settings.
- **Storage:** stored locally on your device only (`UserDefaults`), never
  transmitted anywhere. Weatherstep also stores local session identifiers for
  Apple Health export journaling so a completed workout or route is not written
  twice. These identifiers are not uploaded to Weatherstep.

### d) Notifications and Live Activities

- **Purpose:** show local safety notifications and an active workout on the
  Lock Screen/Dynamic Island.
- **Storage and transmission:** notifications and Live Activity state are
  generated on the device. Weatherstep does not operate a remote push service
  or transmit notification content to its own server.

## 3. Data we do NOT collect

We do not use analytics, advertising, or tracking technology. We do not
require or create user accounts in the current version of the app. We do not
sell your data. We do not share your data with third parties beyond the
minimum Apple WeatherKit and MapKit requests described above. Development
builds may include an Open-Meteo provider for local testing; public Release
builds are configured to use WeatherKit only.

## 4. Children's privacy

Weatherstep is not directed at children under 16 and we do not knowingly
collect personal data from children under that age. If you believe a child has
 provided personal data to us, contact us using the details in Section 1 and we
 will address it.

## 5. Your rights

Depending on your location, you may have rights including access, correction,
deletion, data portability, restriction of processing, and the right to
withdraw consent at any time. Because your HealthKit data and local workout
route data are not stored by Weatherstep, you can exercise most of these
rights directly through iOS Settings, Apple Health, or by deleting the app.
For any other request, contact us at tonyluebeck15@icloud.com.

### EU/EEA and UK users

You have the right to lodge a complaint with your national data protection
supervisory authority (in Germany: the authority responsible for Saxony).

### Users outside the EU/EEA/UK

Weatherstep is available worldwide via the App Store. The processing described
above applies the same way regardless of where you use the app. If your local
law gives you additional rights not described here, contact us and we will do
our best to accommodate your request even where not strictly required.

## 6. Data retention

We do not retain data on a Weatherstep server. HealthKit data and exported
workouts remain under your control in Apple Health. Preferences and export
journal identifiers remain in the app's local storage until you change them,
delete the app, or reset the app's data. GPS route points remain in the
completed in-memory session summary until the app finishes its export flow.

## 7. Safety disclaimer

Weatherstep's weather information and alerts, including severe-weather safety
alerts, are provided for general informational purposes and are **not** a
substitute for official warnings from your national meteorological service (in
Germany: Deutscher Wetterdienst, DWD; consult your local equivalent
elsewhere). Always use your own judgment and consult official sources for
conditions that could affect your safety.

## 8. Changes to this policy

We will update this policy if what we collect or how we process it changes, and
will update the date at the top accordingly.

## 9. Contact

Tony-Ethan Quentin Lübeck
tonyluebeck15@icloud.com
Hofeweg 10, 02828 Görlitz
