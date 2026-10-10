import WidgetKit
import SwiftUI

// Entry point for the WeatherstepWidgets extension.
//
// This target hosts Weatherstep's ActivityKit presentations: ActivityKit
// requires the Lock Screen / Dynamic Island UI to live in a WidgetKit extension,
// so the app can't render one on its own.
//
// It deliberately contains no home-screen widgets. Add another Live Activity by
// creating its Widget and registering it beside WorkoutLiveActivity below; both
// can reuse LiveActivityTemplate.
@main
struct WeatherstepWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
    }
}
