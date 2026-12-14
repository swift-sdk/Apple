import AppleMaps
import Foundation

/// A place as typed: `here` (or nothing) for this Mac's location,
/// `52.09,5.12` for a coordinate, anything else geocoded by MapKit.
struct CLIPlace: Sendable, Encodable {
    let label: String
    let latitude: Double
    let longitude: Double

    static func resolve(_ text: String?) async throws -> CLIPlace {
        let trimmed = text?.trimmingCharacters(in: .whitespaces) ?? ""

        if trimmed.isEmpty || trimmed.lowercased() == "here" {
            let location = try await CLIAccess.location().currentLocation()
            return CLIPlace(label: "here", latitude: location.latitude, longitude: location.longitude)
        }

        let parts = trimmed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2,
           let latitude = Double(parts[0]),
           let longitude = Double(parts[1]),
           (-90...90).contains(latitude),
           (-180...180).contains(longitude)
        {
            return CLIPlace(label: trimmed, latitude: latitude, longitude: longitude)
        }

        guard let coordinate = try await MapKitGeocoder().coordinate(of: trimmed) else {
            throw CLIFailure.notFound("Place '\(trimmed)'")
        }
        return CLIPlace(label: trimmed, latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    var coordinateText: String {
        String(format: "%.5f, %.5f", latitude, longitude)
    }
}
