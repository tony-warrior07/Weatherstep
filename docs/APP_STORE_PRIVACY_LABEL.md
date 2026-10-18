# Weatherstep — App Store Privacy Label Working Sheet

This is a preparation sheet, not a substitute for the final App Store Connect
questionnaire. Confirm every answer against the archived binary, the final
WeatherKit/Apple service configuration, and current Apple guidance before
submission.

## Current implementation inventory

| Data or API | What Weatherstep does | Leaves the device to Weatherstep? | Third-party service involved |
|---|---|---:|---|
| HealthKit steps, distance, active calories | Reads after the user enables Apple Health activity | No | Apple HealthKit on the device |
| Core Motion session steps | Reads during an active workout | No | None |
| Workout distance and optional route | Writes a completed running workout after permission | No | Apple Health |
| Coarse dashboard location | Requests a weather coordinate | No | Apple WeatherKit in Release |
| Workout GPS fixes/route | Processes distance and optionally writes the route to Apple Health | No Weatherstep server | Apple Health; Core Location |
| Map center | Requests a static map snapshot | No Weatherstep server | Apple MapKit/Maps |
| Preferences and export journal IDs | Stores locally in `UserDefaults` | No | None |
| Notifications/Live Activity state | Generates local presentation | No | Local iOS services |

## Conservative working answers

Confirm these in App Store Connect rather than copying them blindly:

- **Data used for tracking:** No.
- **Linked to the user:** No, for the app’s own processing. There are no
  accounts, analytics identifiers, advertising identifiers, or backend user
  profiles.
- **Purpose:** App Functionality only.
- **Health & Fitness:** Review the Health and Fitness categories in the
  questionnaire. The app uses HealthKit and Core Motion, but the values remain
  on-device/inside Apple Health and are not transmitted to Weatherstep.
- **Location:** Review Precise Location versus Coarse Location carefully. The
  app obtains a coordinate and sends it to Apple-operated WeatherKit/MapKit
  services for the requested forecast/map response; Weatherstep does not run a
  location backend.
- **Third-party partners:** Account for Apple’s handling according to the
  current App Store Connect wording. Apple’s own documentation says developers
  are not responsible for data collected by Apple, but the final form should be
  checked rather than assumed.

## Submission evidence to retain

1. The final Privacy Policy URL.
2. The archived app’s privacy manifest and generated privacy report.
3. The final list of linked frameworks and any SDK privacy manifests.
4. Screenshots or notes showing HealthKit, Location, Notification, and route
   permission explanations in the app.
5. The date and person who reviewed the answers.
