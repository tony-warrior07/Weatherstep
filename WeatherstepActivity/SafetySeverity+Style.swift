import SwiftUI

extension SafetyAlert {
    var tint: Color { isComfort ? .cyan : severity.color }
}

// Shared between the app target and the WeatherstepWidgets extension so the
// in-app alert banner and the Dynamic Island banner can never disagree about
// what "severe" looks like.
//
// This is the one file in WeatherstepActivity/ that imports SwiftUI: the data
// types next door stay Foundation-only so the widget pays nothing for them.

extension SafetySeverity {
    /// Tint for banners and the Live Activity. Semantic system colors rather
    /// than app palette values: widgets can't read the app's `Theme`, and these
    /// already adapt to light/dark and to accessibility settings.
    var color: Color {
        switch self {
        case .advisory: return .yellow
        case .warning: return .orange
        case .severe: return .red
        }
    }
}
