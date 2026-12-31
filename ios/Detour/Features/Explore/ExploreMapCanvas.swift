import MapKit
import SwiftUI

struct ExploreMapCanvas: View {
    @Binding var camera: MapCameraPosition
    var origin: ExploreOrigin?
    var matches: [ExploreMatch]
    var selectedMatchId: String?
    var onSelect: (ExploreMatch) -> Void
    var onDropPin: (ExplorePoint) -> Void

    var body: some View {
        MapReader { proxy in
            Map(position: $camera) {
                if let origin {
                    Annotation("Starting place", coordinate: origin.point.coordinate) {
                        ExploreOriginPin()
                    }
                }
                ForEach(matches) { match in
                    Annotation(match.place.name, coordinate: match.place.point.coordinate) {
                        Button {
                            onSelect(match)
                        } label: {
                            ExploreLimePin(selected: match.id == selectedMatchId)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(match.place.name), \(match.quest.title)")
                        .accessibilityHint("Selects this real place idea")
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .mapControls {
                MapCompass()
            }
            .onTapGesture { position in
                if let coordinate = proxy.convert(position, from: .local) {
                    onDropPin(ExplorePoint(coordinate))
                }
            }
        }
        .frame(height: 320)
        .clipShape(RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.photoRadius, style: .continuous)
                .strokeBorder(.white, lineWidth: 6)
                .allowsHitTesting(false)
        )
        .accessibilityLabel("Explore map")
        .accessibilityHint("Tap the map to drop a pin without using GPS")
    }
}
