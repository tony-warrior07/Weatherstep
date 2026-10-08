import WidgetKit
import SwiftUI

// Entry point for the WeatherstepWidgets extension.
//
// This target exists solely to host the Open Workout Live Activity: ActivityKit
// requires the Lock Screen / Dynamic Island presentation to live in a WidgetKit
// extension, so the app can't render one on its own.
//
// It deliberately contains no home-screen widgets. Everything it renders comes
// from WorkoutActivityAttributes, which is compiled into this target from the
// shared WeatherstepActivity folder.
@main
struct WeatherstepWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
    }
}
