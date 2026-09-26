import SwiftUI
import MapKit

// Static Apple Maps snapshot placeholder for the future live route map.
// Renders a real map image via MKMapSnapshotter — no live map view, no
// annotation/polyline work. The snapshot is requested at the card's actual
// display size (2x for retina), so the image fills the card exactly with no
// cropping. Replacing this view with a live Map later requires no changes to
// the layouts around it.
struct MapSnapshotCard: View {
    // Optional center for the snapshot. The session manager supplies its last
    // GPS fix while tracking; when absent the card falls back to a default region.
    let coordinate: CLLocationCoordinate2D?

    // Requests a fresh snapshot whenever the coordinate actually moves,
    // throttled so GPS jitter doesn't re-render the map every fix.
    private let refreshDistanceMeters: CLLocationDistance = 50
    // Snapshot pixels per display point; 2x keeps the map crisp on retina.
    private let renderScale: CGFloat = 2

    @State private var snapshotImage: UIImage?
    // Tracks the last requested center + pixel size so redundant snapshot
    // work is skipped when the task key changes only cosmetically.
    @State private var lastRequestedCenter: CLLocationCoordinate2D?
    @State private var lastRequestedPixelSize: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            content
                // Restarts on coordinate movement or a meaningfully new card size.
                .task(id: taskKey(displaySize: geo.size)) {
                    await loadSnapshot(displaySize: geo.size)
                }
        }
    }

    private var content: some View {
        ZStack {
            if let snapshotImage {
                Image(uiImage: snapshotImage)
                    .resizable()
                    .scaledToFill() // aspect-matched request, so this fills without cropping
            } else {
                // Graceful placeholder while loading or on failure.
                ZStack {
                    Rectangle().fill(Theme.accent.opacity(0.15))
                    Image(systemName: "map")
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(Theme.accent)
                }
            }

            // Route chip anchoring the card's purpose.
            VStack {
                HStack {
                    Label("Route", systemImage: "location.fill")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .foregroundStyle(.primary)
                    Spacer()
                }
                Spacer()
            }
            .padding(12)
        }
        .clipped() // self-contained: overflowing image never bleeds past the card
    }

    // Key the .task restarts on: the coordinate on a ~50 m grid plus the card
    // size on a coarse point grid, so sub-threshold GPS jitter or minor layout
    // adjustments don't restart snapshot work.
    private func taskKey(displaySize: CGSize) -> String {
        let coordPart: String
        if let coordinate {
            let scale = refreshDistanceMeters / 111_000 // approx degrees per meter
            coordPart = String(format: "%.3f,%.3f", coordinate.latitude / scale, coordinate.longitude / scale)
        } else {
            coordPart = "default"
        }
        return "\(coordPart)|\(Int(displaySize.width / 8))x\(Int(displaySize.height / 8))"
    }

    // Fetches a static map sized to the card's exact aspect (2x pixels),
    // centered on the coordinate (or the default region when none is known).
    private func loadSnapshot(displaySize: CGSize) async {
        // Skip layout passes that haven't produced a real size yet.
        guard displaySize.width > 10, displaySize.height > 10 else { return }

        let region: MKCoordinateRegion
        if let coordinate {
            region = MKCoordinateRegion(
                center: coordinate,
                latitudinalMeters: 800,
                longitudinalMeters: 800
            )
        } else {
            // Neutral default (Hamburg) so the card shows a real map before any fix arrives.
            region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 53.5511, longitude: 9.9937),
                latitudinalMeters: 3000,
                longitudinalMeters: 3000
            )
        }

        let pixelSize = CGSize(
            width: min(displaySize.width * renderScale, 1400),
            height: min(displaySize.height * renderScale, 1400)
        )

        // Skip duplicate work when neither center nor size meaningfully changed.
        if let lastRequestedCenter,
           abs(lastRequestedCenter.latitude - region.center.latitude) < 1e-4,
           abs(lastRequestedCenter.longitude - region.center.longitude) < 1e-4,
           abs(lastRequestedPixelSize.width - pixelSize.width) < 1,
           abs(lastRequestedPixelSize.height - pixelSize.height) < 1 {
            return
        }

        let options = MKMapSnapshotter.Options()
        options.region = region
        options.size = pixelSize
        options.pointOfInterestFilter = .excludingAll
        options.showsBuildings = true

        let snapshotter = MKMapSnapshotter(options: options)
        do {
            let snapshot = try await snapshotter.start()
            snapshotImage = snapshot.image
            lastRequestedCenter = region.center
            lastRequestedPixelSize = pixelSize
        } catch {
            // Keep the current image (or the placeholder) on failure; snapshots
            // are cosmetic here, so no user-facing error surface is warranted.
        }
    }
}

#Preview {
    MapSnapshotCard(coordinate: nil)
        .frame(height: 240)
        .themedCard(padding: 0)
        .padding()
        .background(Color(.systemBackground))
}
