import Foundation

nonisolated enum WorkoutElapsedTime {
    static func formatted(from start: Date, to end: Date) -> String {
        let interval = end.timeIntervalSince(start)
        guard interval.isFinite else { return "—" }
        let seconds = Int(min(359_999, max(0, interval)))
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
