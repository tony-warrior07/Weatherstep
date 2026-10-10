import Foundation

/// Allow queued main-actor sensor/notification callbacks to complete, including
/// callbacks that are expected to be ignored. No real services are involved.
@MainActor
func settleCallbacks() async {
    try? await Task.sleep(for: .milliseconds(20))
}
