import AppleWeather
import Arguments
import Foundation

/// `apple weather [place]`: now, and the days ahead.
enum WeatherCommand: BoundArgumentCommand {
    typealias Options = WeatherOptions
    static let name = "weather"

    static func components() throws -> [CommandComponentLowerable] {
        try described(
            "Weather now and the days ahead, for here, a place or a coordinate. Uses the WeatherKit REST API when WEATHERKIT_TEAM_ID, _KEY_ID, _SERVICE_ID and _PRIVATE_KEY_PATH are set, otherwise the WeatherKit framework (which needs the WeatherKit entitlement).",
            group: Options.self
        )
    }

    static func run(_ options: Options, invocation: ParsedInvocation) async throws {
        try await WeatherRunner.run(options)
    }
}

struct WeatherOptions: Sendable, ArgumentGroup {
    @Args("place", help: "here (default), a place name or address, or lat,lon.")
    var place: [String]

    @Opt("days", default: 7, help: "Days of forecast.")
    var days: Int

    @Opt("hours", default: 0, help: "Also show this many hours ahead.")
    var hours: Int

    @Group("output")
    var output: OutputOptions

    init() {}
}

enum WeatherRunner {
    struct Report: Encodable {
        let place: CLIPlace
        let current: CurrentWeatherSnapshot
        let forecast: WeatherForecastSnapshot
    }

    static func run(_ options: WeatherOptions) async throws {
        let place = try await CLIPlace.resolve(joined(options.place))
        let coordinate = WeatherCoordinate(latitude: place.latitude, longitude: place.longitude)
        let provider = provider()

        let current: CurrentWeatherSnapshot
        do {
            current = try await provider.currentWeather(at: coordinate)
        } catch where provider is WeatherKitWeatherProvider {
            throw CLIFailure.noWeather(String(describing: error))
        }
        let forecast = try await provider.forecast(
            at: coordinate,
            hours: max(options.hours, 1),
            days: max(options.days, 1)
        )
        let report = Report(place: place, current: current, forecast: forecast)

        try options.output.emit(report) {
            print("\(place.label == "here" ? "Here" : place.label) (\(place.coordinateText))")
            printFields([
                ("now", "\(degrees(current.temperatureCelsius)), \(condition(current.conditionCode))"),
                ("feels", degrees(current.apparentTemperatureCelsius)),
                ("humidity", percent(current.humidity)),
                ("wind", String(format: "%.0f km/h", current.windSpeedMetersPerSecond * 3.6)),
            ])

            if options.hours > 0 {
                print("")
                printTable(
                    ["HOUR", "TEMP", "RAIN", "CONDITION"],
                    forecast.hourly.prefix(options.hours).map {
                        [CLIDates.display($0.date), degrees($0.temperatureCelsius), percent($0.precipitationChance), condition($0.conditionCode)]
                    }
                )
            }

            print("")
            printTable(
                ["DAY", "LOW", "HIGH", "RAIN", "CONDITION"],
                forecast.daily.prefix(options.days).map {
                    [CLIDates.day($0.date), degrees($0.lowTemperatureCelsius), degrees($0.highTemperatureCelsius), percent($0.precipitationChance), condition($0.conditionCode)]
                }
            )
        }
    }

    /// REST when its credentials are in the environment; the framework otherwise.
    static func provider() -> any AppleWeatherProvider {
        if ProcessInfo.processInfo.environment["\(WeatherKitRESTConfiguration.defaultEnvironmentPrefix)_TEAM_ID"] != nil {
            return WeatherKitRESTProvider()
        }
        return WeatherKitWeatherProvider()
    }

    static func degrees(_ celsius: Double) -> String {
        String(format: "%.0f°", celsius)
    }

    static func percent(_ fraction: Double) -> String {
        String(format: "%.0f%%", fraction * 100)
    }

    /// `mostlyCloudy` → `mostly cloudy`.
    static func condition(_ code: String) -> String {
        code.reduce(into: "") { text, character in
            if character.isUppercase, !text.isEmpty {
                text.append(" ")
            }
            text.append(Character(character.lowercased()))
        }
    }
}
