import Arguments

/// `apple location`: where this Mac is.
enum LocationCommand: BoundArgumentCommand {
    typealias Options = OutputOptions
    static let name = "location"
    static let aliases = ["here"]

    static func components() throws -> [CommandComponentLowerable] {
        try described("This Mac's current location, from Location Services.", group: Options.self)
    }

    static func run(_ options: Options, invocation: ParsedInvocation) async throws {
        let location = try await CLIAccess.location().currentLocation()
        try options.emit(location) {
            printFields([
                ("latitude", String(location.latitude)),
                ("longitude", String(location.longitude)),
                ("accuracy", "\(Int(location.horizontalAccuracyMeters.rounded())) m"),
                ("altitude", "\(Int(location.altitudeMeters.rounded())) m"),
                ("at", CLIDates.display(location.timestamp)),
            ])
        }
    }
}
