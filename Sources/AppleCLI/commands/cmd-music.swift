import AppleMusic
import Arguments

/// `apple music …`: Music.app and the local library. Bare `apple music` shows what is playing.
enum MusicCommand: ArgumentCommand {
    static let name = "music"
    static var defaultChild: Now.Type { Now.self }

    static let children: [ArgumentCommandType] = [
        Now.self,
        Search.self,
        Play.self,
        Pause.self,
        Next.self,
        Previous.self,
        Stop.self,
        Volume.self,
    ]

    static func components() throws -> [CommandComponentLowerable] {
        [about("Music.app: what is playing, the local library, and playback. Music.app is scripted, so macOS asks once to let the terminal control it.")]
    }

    enum Now: BoundArgumentCommand {
        typealias Options = OutputOptions
        static let name = "now"

        static func components() throws -> [CommandComponentLowerable] {
            try described("What is playing.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            try MusicRunner.show(try await ScriptingBridgeMusicProvider().nowPlaying(), options)
        }
    }

    enum Search: BoundArgumentCommand {
        typealias Options = MusicSearchOptions
        static let name = "search"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Search the local library; play a result by its ID.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            guard let query = joined(options.query) else {
                throw CLIFailure.missing("a search")
            }
            let results = try await ScriptingBridgeMusicProvider().search(
                MusicSearchQuery(query: query, limit: options.limit)
            )
            try options.output.emit(results) {
                guard !results.isEmpty else {
                    print("Nothing found.")
                    return
                }
                printTable(
                    ["ID", "TITLE", "ARTIST", "ALBUM"],
                    results.map { [$0.identifier, $0.title, $0.artist, $0.album ?? ""] }
                )
            }
        }
    }

    enum Play: BoundArgumentCommand {
        typealias Options = MusicPlayOptions
        static let name = "play"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Play a track by ID (from `apple music search`), or resume.", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            let provider = ScriptingBridgeMusicProvider()
            let snapshot: MusicPlaybackSnapshot
            if !options.identifier.isEmpty {
                snapshot = try await provider.play(options.identifier)
            } else {
                snapshot = try await provider.control(.play)
            }
            try MusicRunner.show(snapshot, options.output)
        }
    }

    enum Pause: RunnableArgumentCommand {
        static let name = "pause"

        static func run(_ invocation: ParsedInvocation) async throws {
            try await MusicRunner.control(.pause)
        }
    }

    enum Next: RunnableArgumentCommand {
        static let name = "next"

        static func run(_ invocation: ParsedInvocation) async throws {
            try await MusicRunner.control(.next)
        }
    }

    enum Previous: RunnableArgumentCommand {
        static let name = "previous"
        static let aliases = ["prev"]

        static func run(_ invocation: ParsedInvocation) async throws {
            try await MusicRunner.control(.previous)
        }
    }

    enum Stop: RunnableArgumentCommand {
        static let name = "stop"

        static func run(_ invocation: ParsedInvocation) async throws {
            try await MusicRunner.control(.stop)
        }
    }

    enum Volume: BoundArgumentCommand {
        typealias Options = MusicVolumeOptions
        static let name = "volume"

        static func components() throws -> [CommandComponentLowerable] {
            try described("Show the volume, or set it (0–100).", group: Options.self)
        }

        static func run(_ options: Options, invocation: ParsedInvocation) async throws {
            let provider = ScriptingBridgeMusicProvider()
            let snapshot: MusicPlaybackSnapshot
            if !options.level.isEmpty {
                guard let level = Int(options.level), (0...100).contains(level) else {
                    throw CLIFailure.invalid("volume '\(options.level)'; use 0–100")
                }
                snapshot = try await provider.setVolume(level)
            } else {
                snapshot = try await provider.nowPlaying()
            }
            print("volume \(snapshot.volume)")
        }
    }
}

struct MusicSearchOptions: Sendable, ArgumentGroup {
    @Args("query", help: "Title, artist or album; quoting is optional.")
    var query: [String]

    @Opt("limit", default: 10, help: "At most this many results.")
    var limit: Int

    @Group("output")
    var output: OutputOptions

    init() {}
}

struct MusicPlayOptions: Sendable, ArgumentGroup {
    @Arg("id", help: "Track ID; resume when absent.", default: "")
    var identifier: String

    @Group("output")
    var output: OutputOptions

    init() {}
}

struct MusicVolumeOptions: Sendable, ArgumentGroup {
    @Arg("level", help: "0–100; show the volume when absent.", default: "")
    var level: String

    init() {}
}

enum MusicRunner {
    static func control(_ action: MusicControlAction) async throws {
        try show(try await ScriptingBridgeMusicProvider().control(action), OutputOptions())
    }

    static func show(_ snapshot: MusicPlaybackSnapshot, _ output: OutputOptions) throws {
        try output.emit(snapshot) {
            guard let track = snapshot.track else {
                print(snapshot.state)
                return
            }
            let position = Int(snapshot.positionSeconds)
            print("\(snapshot.state)  \(track.title) — \(track.artist)\(track.album.map { " (\($0))" } ?? "")  \(position / 60):\(String(format: "%02d", position % 60))  volume \(snapshot.volume)")
        }
    }
}
