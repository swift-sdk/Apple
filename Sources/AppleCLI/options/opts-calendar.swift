import AppleCalendar
import AppleTime
import Arguments
import Foundation

/// An event as the command line names it: REF plus, for a repeating event, `--on`.
struct EventReferenceOptions: Sendable, ArgumentGroup {
    @Arg("ref", help: "The event's REF or identifier.", default: "")
    var ref: String

    @Opt("on", help: "The occurrence of a repeating event: its day, or its start.")
    var on: String?

    init() {}

    func reference() throws -> CalendarEventReference {
        guard !ref.isEmpty else {
            throw CLIFailure.missing("an event REF")
        }
        return CalendarEventReference(
            identifier: ref,
            occurrence: try CLIDates.wire(on)
        )
    }
}

struct EventsOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let query: CalendarEventQuery
    let output: OutputOptions

    init(arguments: Payload) throws {
        let calendar = Calendar.autoupdatingCurrent
        let day = arguments.day.isEmpty ? nil : try CLIDates.parse(arguments.day)
        let from = try arguments.from.map(CLIDates.parse)
            ?? day.flatMap { $0.date() }.map { AppleDateValue.day(of: $0) }
            ?? AppleDateValue.day(of: Date())

        guard let start = from.date() else {
            throw CLIFailure.invalid("start")
        }

        let end: Date
        if let to = try arguments.to.map(CLIDates.parse) {
            guard let date = to.date() else {
                throw CLIFailure.invalid("end")
            }
            // a day includes all of it
            end = to.isDay ? calendar.date(byAdding: .day, value: 1, to: date) ?? date : date
        } else {
            let days = arguments.days ?? (day == nil ? 7 : 1)
            let base = from.isDay ? start : calendar.startOfDay(for: start)
            end = calendar.date(byAdding: .day, value: max(days, 1), to: base) ?? start
        }

        self.query = CalendarEventQuery(
            startDate: from.text,
            endDate: AppleDateValue.string(end),
            limit: arguments.limit,
            calendars: arguments.calendars.isEmpty ? nil : arguments.calendars,
            match: arguments.match
        )
        self.output = arguments.output
    }

    struct Payload: ArgumentGroup {
        @Arg("day", help: "One day to list, e.g. today, tomorrow, fri, 2026-12-15.", default: "")
        var day: String

        @Opt("from", help: "Start (default: today).")
        var from: String?

        @Opt("to", help: "End; a day includes that whole day.")
        var to: String?

        @Opt("days", help: "Days from the start when --to is absent (default 7, or 1 with a day).")
        var days: Int?

        @Opts("calendar", short: "c", help: "Only this calendar (title or identifier); repeatable.")
        var calendars: [String]

        @Opt("match", short: "m", help: "Only events whose title, location or notes contain this text.")
        var match: String?

        @Opt("limit", default: 200, help: "At most this many events (max 200).")
        var limit: Int

        @Group("output")
        var output: OutputOptions

        init() {}
    }
}

struct EventShowOptions: Sendable, ArgumentGroup {
    @Group("event")
    var event: EventReferenceOptions

    @Group("output")
    var output: OutputOptions

    init() {}
}

struct EventAddOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let creation: CalendarEventCreation
    let output: OutputOptions

    init(arguments: Payload) throws {
        guard let title = joined(arguments.title) else {
            throw CLIFailure.missing("a title")
        }
        guard let startText = arguments.start else {
            throw CLIFailure.missing("--start")
        }
        if arguments.end != nil, arguments.duration != nil {
            throw CLIFailure.conflicting("--end and --duration")
        }

        let start = try CLIDates.parse(startText)
        var end = try CLIDates.wire(arguments.end)
        if let duration = arguments.duration {
            end = EventSpan.end(start: start, duration: try AppleDuration.parse(duration))
        }

        self.creation = CalendarEventCreation(
            title: title,
            startDate: start.text,
            endDate: end,
            calendar: arguments.calendar,
            location: arguments.location,
            notes: arguments.notes,
            url: arguments.url
        )
        self.output = arguments.output
    }

    struct Payload: ArgumentGroup {
        @Args("title", help: "Title; quoting is optional.")
        var title: [String]

        @Opt("start", short: "s", help: "Start, e.g. 'tomorrow 14:00', or fri for an all-day event.")
        var start: String?

        @Opt("end", short: "e", help: "End; for an all-day event its last day.")
        var end: String?

        @Opt("duration", short: "d", help: "Length instead of --end, e.g. 45m, 1h30m, 2d (default 1h).")
        var duration: String?

        @Opt("calendar", short: "c", help: "Calendar title or identifier (default: the default calendar).")
        var calendar: String?

        @Opt("location", short: "l", help: "Location.")
        var location: String?

        @Opt("notes", short: "n", help: "Notes.")
        var notes: String?

        @Opt("url", help: "Link.")
        var url: String?

        @Group("output")
        var output: OutputOptions

        init() {}
    }
}

struct EventEditOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let reference: CalendarEventReference
    let title: String?
    let start: AppleDateValue?
    let end: String?
    /// Applied from the (new) start; needs the event when the start stays.
    let duration: TimeInterval?
    let calendar: String?
    let location: String?
    let notes: String?
    let url: String?
    let span: CalendarEventSpan
    let output: OutputOptions

    init(arguments: Payload) throws {
        if arguments.end != nil, arguments.duration != nil {
            throw CLIFailure.conflicting("--end and --duration")
        }
        self.reference = try arguments.event.reference()
        self.title = arguments.title
        self.start = try arguments.start.map(CLIDates.parse)
        self.end = try CLIDates.wire(arguments.end)
        self.duration = try arguments.duration.map(AppleDuration.parse)
        self.calendar = arguments.calendar
        self.location = arguments.location
        self.notes = arguments.notes
        self.url = arguments.url
        self.span = arguments.future ? .future_events : .this_event
        self.output = arguments.output
    }

    struct Payload: ArgumentGroup {
        @Group("event")
        var event: EventReferenceOptions

        @Opt("title", short: "t", help: "New title.")
        var title: String?

        @Opt("start", short: "s", help: "New start; the length stays unless --end or --duration is given.")
        var start: String?

        @Opt("end", short: "e", help: "New end.")
        var end: String?

        @Opt("duration", short: "d", help: "New length from the (new) start.")
        var duration: String?

        @Opt("calendar", short: "c", help: "Move to this calendar.")
        var calendar: String?

        @Opt("location", short: "l", help: "New location; empty clears it.")
        var location: String?

        @Opt("notes", short: "n", help: "New notes; empty clears them.")
        var notes: String?

        @Opt("url", help: "New link; empty clears it.")
        var url: String?

        @Flag("future", negation: .none, help: "Also change every later occurrence of a repeating event.")
        var future: Bool

        @Group("output")
        var output: OutputOptions

        init() {}
    }
}

struct EventRemoveOptions: Sendable, ArgumentGroup {
    @Group("event")
    var event: EventReferenceOptions

    @Flag("future", negation: .none, help: "Also remove every later occurrence of a repeating event.")
    var future: Bool

    @Flag("yes", short: "y", negation: .none, help: "Remove it; without this, show what would go.")
    var yes: Bool

    @Group("output")
    var output: OutputOptions

    init() {}
}

enum EventSpan {
    /// The end for a start and a length: an instant later, or the last day
    /// of an all-day span.
    static func end(start: AppleDateValue, duration: TimeInterval) -> String? {
        switch start {
        case .instant(let date):
            return AppleDateValue.string(date.addingTimeInterval(duration))
        case .day:
            let days = max(Int((duration / 86_400).rounded(.up)), 1)
            guard let first = start.date(),
                  let last = Calendar.autoupdatingCurrent.date(byAdding: .day, value: days - 1, to: first)
            else {
                return nil
            }
            return AppleDateValue.day(of: last).text
        }
    }
}
