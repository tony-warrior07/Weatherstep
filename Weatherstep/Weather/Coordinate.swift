import Foundation
import CoreLocation

/// A plain latitude/longitude pair.
///
/// Deliberately not `CLLocationCoordinate2D`: weather providers, the store, and
/// the unit tests then have no CoreLocation dependency at all, and converting at
/// the single CoreLocation boundary (`CoordinateProvider`) keeps the
/// "is this Sendable / which actor owns it" question out of the data layer.
struct Coordinate: Equatable, Codable, Sendable {
    let latitude: Double
    let longitude: Double

    /// Bridging initializer from the CoreLocation boundary.
    init(_ coordinate: CLLocationCoordinate2D) {
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
    }

    init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Back to CoreLocation for map work.
    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
