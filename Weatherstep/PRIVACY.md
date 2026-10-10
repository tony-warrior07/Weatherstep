> **Draft — not final legal text.** Fill in the placeholders below, then
> have this reviewed before publishing live or submitting to the App
> Store, especially once v1 has real users or any monetization begins.

# Privacy Policy — Weatherstep

**Last updated:** 5th October, 2026

## 1. Who is responsible for your data

Tony-Ethan Quentin Lübeck, Hofeweg 10 02828 Görlitz, tonyluebeck15@icloud.com ("we", "us") is the data
controller for Weatherstep under the GDPR and, where applicable, other
regional privacy laws.

## 2. What data we collect and why

### a) Step count and health activity (via Apple HealthKit and Core Motion)
- **Purpose:** display your daily activity within the app, reconcile live
  workout steps, and save completed Weatherstep workouts to Apple Health when
  you grant write access
- **Legal basis:** Art. 6(1)(b) and Art. 9(2)(a) GDPR (explicit consent via
  iOS's HealthKit/Core Motion permission prompts)
- **Storage:** daily and historical steps are read from and remain in Apple
  HealthKit on your device. During an active session, Core Motion supplies a
  low-latency step count for the workout screen and Live Activity. At the end
  of a workout, Weatherstep can save one completed workout record containing
  its activity type, duration, and GPS distance to Apple Health. Weatherstep
  does **not** write its session step count back as a separate HealthKit step
  sample, because Apple Health already receives steps from the iPhone and
  Apple Watch and an additional overlapping sample could duplicate totals.
  Weatherstep does not transmit this data to us or any third party, and we
  do not operate a server that stores it.

### b) Location data (via Apple CoreLocation), only during an active workout session
- **Purpose:** calculate distance traveled during a session, including while
  the screen is locked after the user starts a workout, and to request a
  location-specific weather forecast
- **Legal basis:** Art. 6(1)(b) GDPR and your explicit consent via iOS's
  location permission prompt
- **Storage:** processed on your device. Location updates stop when the workout
  ends. When fetching a weather forecast,
  your approximate location is sent to Apple's WeatherKit service solely
  to generate that forecast. According to Apple's own published
  documentation, location sent for weather forecasts is generally not
  linked to your Apple Account identity for that purpose — see
  [Apple's Weather & Privacy page](https://www.apple.com/legal/privacy/data/en/weather/)
  and [Apple's Privacy Policy](https://www.apple.com/legal/privacy/en-ww/)
  for Apple's own handling of this data, which is independent of us. As
  Apple operates globally, this request may be processed on servers
  outside your country of residence; refer to Apple's privacy
  documentation for details on international handling.
- We do not otherwise store or transmit your location.

### c) App settings/preferences (local device storage)
- **Purpose:** remember your in-app preferences (e.g. the comfort-forecast
  opt-in toggle)
- **Storage:** stored locally on your device only (`UserDefaults`), never
  transmitted anywhere.

## 3. Data we do NOT collect

We do not use analytics, advertising, or tracking technology. We do not
require or create user accounts in the current version of the app. We do
not sell your data. We do not share your data with third parties beyond
the minimum WeatherKit request described in 2(b).

## 4. Children's privacy

Weatherstep is not directed at children under 16 and we do not knowingly
collect personal data from children under that age. If you believe a
child has provided personal data to us, contact us using the details in
Section 1 and we will address it.

## 5. Your rights

Depending on your location, you may have rights including access,
correction, deletion, data portability, restriction of processing, and
the right to withdraw consent at any time. Because your HealthKit and
location data stay on your device and are not stored by us, you can
exercise most of these rights directly through iOS Settings (revoking
HealthKit/Location permissions) or by deleting the app. For any other
request, contact us at tonyluebeck15@icloud.com.

### EU/EEA and UK users
You have the right to lodge a complaint with your national data protection
supervisory authority (in Germany: the authority responsible for Saxony).

### Users outside the EU/EEA/UK
Weatherstep is available worldwide via the App Store. The processing
described above (all on-device, with the single WeatherKit exception in
2(b)) applies the same way regardless of where you use the app. If your
local law gives you additional rights not described here, contact us and
we will do our best to accommodate your request even where not strictly
required.

## 6. Data retention

We do not retain any of your data ourselves, since we do not operate a
server. HealthKit and location data persist only as long as you keep them
in HealthKit / the app's local storage, under your own control via iOS
Settings or by deleting the app.

## 7. Safety disclaimer

Weatherstep's weather information and alerts, including severe-weather
safety alerts, are provided for general informational purposes and are
**not** a substitute for official warnings from your national
meteorological service (in Germany: Deutscher Wetterdienst, DWD; consult
your local equivalent elsewhere). Always use your own judgment and consult
official sources for conditions that could affect your safety.

## 8. Changes to this policy

We will update this policy if what we collect or how we process it
changes, and will update the date at the top accordingly.

## 9. Contact

Tony-Ethan Quentin Lübeck
tonyluebeck15@icloud.com
Hofeweg 10, 02828 Görlitz
