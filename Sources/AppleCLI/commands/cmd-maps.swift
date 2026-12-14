import AppleMaps
import Arguments
import Foundation

/// `apple maps …`: geocoding and travel times through MapKit.
enum MapsCommand: ArgumentCommand {
    static let name = "maps"

    static let children: [ArgumentCommandType] = [
        Geocode.self,
        Route.self,
    ]

    static func components() throws -> [CommandComponentLowerable] {
        [about("MapKit: where a place is, and how long it takes to get somewhere. Places take here, a name or address, or lat,lon.")]
    }

    enum Geocode: BoundArgumentCommand {
        typealias Options = GeocodeOptions
        static let name = "geocode"
        static let aliases = ["where"]

        static func components() throws -> [CommandComponentLowerable] {
            try described("The coordinate of a place or address.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            guard let text = joined(options.place) else {
                throw CLIFailure.missing("a place")
            }
            let place = try await CLIPlace.resolve(text)
            try options.output.emit(place) {
                print(place.coordinateText)
            }
        }
    }

    enum Route: ParsedArgumentCommand {
        typealias Options = RouteOptions
        static let name = "route"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Travel time and distance between two places.", Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            let origin = try await CLIPlace.resolve(options.from)
            let destination = try await CLIPlace.resolve(options.to)
            let route = try await MapKitDirections().route(
                from: MapsCoordinate(latitude: origin.latitude, longitude: origin.longitude),
                to: MapsCoordinate(latitude: destination.latitude, longitude: destination.longitude),
                transport: options.transport,
                departing: options.departing
            )

            try options.output.emit(RouteReport(from: origin, to: destination, transport: options.transport, route: route)) {
                let minutes = Int((route.seconds / 60).rounded())
                let duration = minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
                print("\(duration), \(String(format: "%.1f", route.meters / 1_000)) km by \(options.transport.rawValue)  (\(origin.label) → \(destination.label))")
            }
        }

        struct RouteReport: Encodable {
            let from: CLIPlace
            let to: CLIPlace
            let transport: MapsTransport
            let route: MapsRoute
        }
    }
}

struct GeocodeOptions: Sendable, ArgumentGroup {
    @Args("place", help: "A place name or address; quoting is optional.")
    var place: [String]

    @Group("output")
    var output: OutputOptions

    init() {}
}

enum TransportChoice: String, Sendable, CaseIterable, ArgumentValue {
    case driving
    case cycling
    case walking
    case transit
}

struct RouteOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let from: String
    let to: String
    let transport: MapsTransport
    let departing: Date
    let output: OutputOptions

    init(arguments: Payload) throws {
        guard let to = arguments.to else {
            throw CLIFailure.missing("--to")
        }
        guard let transport = MapsTransport(rawValue: arguments.by.rawValue) else {
            throw CLIFailure.invalid("--by")
        }
        self.from = arguments.from
        self.to = to
        self.transport = transport
        self.departing = try arguments.depart.map { try CLIDates.parse($0).date() ?? Date() } ?? Date()
        self.output = arguments.output
    }

    struct Payload: ArgumentGroup {
        @Opt("from", short: "f", default: "here", help: "Start (default: here).")
        var from: String

        @Opt("to", short: "t", help: "Destination.")
        var to: String?

        @Opt("by", short: "b", default: .driving, help: "driving, cycling, walking or transit.")
        var by: TransportChoice

        @Opt("depart", short: "d", help: "Departure, e.g. 'tomorrow 8:00' (default: now).")
        var depart: String?

        @Group("output")
        var output: OutputOptions

        init() {}
    }
}
