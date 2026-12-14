import AppleCalendar
import AppleTime
import Arguments
import Foundation

/// `apple calendar …`; bare `apple calendar` lists the coming week.
enum CalendarCommand: ArgumentCommand {
    static let name = "calendar"
    static let aliases = ["cal"]
    static var defaultChild: CalendarEventsCommand.Type { CalendarEventsCommand.self }

    static var children: [ArgumentCommandType] {
        [
            CalendarEventsCommand.self,
            CalendarCalendarsCommand.self,
            CalendarShowCommand.self,
            CalendarAddCommand.self,
            CalendarEditCommand.self,
            CalendarRemoveCommand.self,
        ]
    }

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Calendar events. Events are named by the REF column (a prefix of their identifier); a repeating event also needs --on with the occurrence's day or start."),
        ]
    }

    static func occurrenceOption() -> CommandComponentLowerable {
        opt("on", as: String.self, help: "The occurrence of a repeating event: its day, or its start.")
    }

    static func reference(_ invocation: ParsedInvocation) throws -> CalendarEventReference {
        CalendarEventReference(
            identifier: try invocation.require("ref", as: String.self),
            occurrence: try CLIDates.wire(invocation.value("on", as: String.self))
        )
    }

    /// `14:00–15:00`, `all day`, or with the end's day when it ends on another day.
    static func when(_ event: CalendarEvent) -> String {
        if event.isAllDay {
            return event.startDate == event.endDate
                ? "all day"
                : "all day → \(CLIDates.day(event.endDate))"
        }
        let sameDay = CLIDates.day(event.startDate) == CLIDates.day(event.endDate)
        return sameDay
            ? "\(CLIDates.time(event.startDate))–\(CLIDates.time(event.endDate))"
            : "\(CLIDates.time(event.startDate)) → \(CLIDates.display(event.endDate))"
    }

    static func title(_ event: CalendarEvent) -> String {
        event.isRecurring ? "\(event.title) ↻" : event.title
    }

    static func printEvent(_ event: CalendarEvent, _ invocation: ParsedInvocation) throws {
        if try CLIOutput.json(invocation) {
            try CLIOutput.print(event)
            return
        }
        let rows: [(String, String?)] = [
            ("ref", shortIdentifier(event.itemIdentifier)),
            ("title", title(event)),
            ("day", CLIDates.day(event.startDate)),
            ("when", when(event)),
            ("calendar", event.calendarTitle),
            ("location", event.location),
            ("url", event.url),
            ("notes", event.notes),
            ("id", event.itemIdentifier),
        ]
        for (key, value) in rows {
            guard let value, !value.isEmpty else { continue }
            print("\(key.padding(toLength: 9, withPad: " ", startingAt: 0))\(value)")
        }
    }

    /// The end for a start and a duration: an instant later, or the last
    /// day of an all-day span.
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

enum CalendarEventsCommand: RunnableArgumentCommand {
    static let name = "events"
    static let aliases = ["ls"]

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("List events: the coming week by default, or one day when it is given."),
            arg("day", as: String.self, arity: .optional, help: "One day to list, e.g. today, tomorrow, fri, 2026-12-15."),
            opt("from", as: String.self, help: "Start (default: today)."),
            opt("to", as: String.self, help: "End; a day includes that whole day."),
            opt("days", as: Int.self, help: "Days from the start when --to is absent (default 7, or 1 with a day)."),
            opt("calendar", short: "c", as: String.self, take: .repeating, help: "Only this calendar (title or identifier); repeatable."),
            opt("match", short: "m", as: String.self, help: "Only events whose title, location or notes contain this text."),
            opt("limit", as: Int.self, default: 200, help: "At most this many events (max 200)."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let calendar = Calendar.autoupdatingCurrent
        let day = try invocation.value("day", as: String.self).map(CLIDates.parse)
        let from = try invocation.value("from", as: String.self).map(CLIDates.parse)
            ?? day.flatMap { $0.date() }.map { AppleDateValue.day(of: $0) }
            ?? AppleDateValue.day(of: Date())

        guard let start = from.date() else {
            throw CLIFailure.missing("a start date")
        }

        let end: Date
        if let to = try invocation.value("to", as: String.self).map(CLIDates.parse) {
            guard let date = to.date() else { throw CLIFailure.missing("an end date") }
            end = to.isDay ? calendar.date(byAdding: .day, value: 1, to: date) ?? date : date
        } else {
            let days = try invocation.value("days", as: Int.self) ?? (day == nil ? 7 : 1)
            let base = from.isDay ? start : calendar.startOfDay(for: start)
            end = calendar.date(byAdding: .day, value: max(days, 1), to: base) ?? start
        }

        let calendars = try invocation.values("calendar", as: String.self)
        let provider = try await CLIAccess.calendar()
        let events = try await provider.events(
            CalendarEventQuery(
                startDate: from.text,
                endDate: AppleDateValue.string(end),
                limit: try invocation.value("limit", as: Int.self) ?? 200,
                calendars: calendars.isEmpty ? nil : calendars,
                match: try invocation.value("match", as: String.self)
            )
        )

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(events)
            return
        }

        guard !events.isEmpty else {
            print("No events.")
            return
        }

        var lastDay = ""
        printTable(
            ["REF", "DAY", "WHEN", "CALENDAR", "TITLE", "LOCATION"],
            events.map { event in
                let eventDay = CLIDates.day(event.startDate)
                defer { lastDay = eventDay }
                return [
                    shortIdentifier(event.itemIdentifier),
                    eventDay == lastDay ? "" : eventDay,
                    CalendarCommand.when(event),
                    event.calendarTitle,
                    CalendarCommand.title(event),
                    oneLine(event.location),
                ]
            }
        )
    }
}

enum CalendarCalendarsCommand: RunnableArgumentCommand {
    static let name = "calendars"

    static func components() throws -> [CommandComponentLowerable] {
        [about("List event calendars by account."), CLIOutput.jsonFlag()]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let calendars = try await CLIAccess.calendar().calendars()

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(calendars)
            return
        }

        printTable(
            ["ACCOUNT", "CALENDAR", "WRITABLE", "DEFAULT", "IDENTIFIER"],
            calendars.map {
                [$0.source, $0.title, $0.allowsModifications ? "yes" : "no", $0.isDefault ? "yes" : "", $0.identifier]
            }
        )
    }
}

enum CalendarShowCommand: RunnableArgumentCommand {
    static let name = "show"

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Show one event."),
            arg("ref", as: String.self, help: "The event's REF or identifier."),
            CalendarCommand.occurrenceOption(),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let event = try await CLIAccess.calendar().event(CalendarCommand.reference(invocation))
        try CalendarCommand.printEvent(event, invocation)
    }
}

enum CalendarAddCommand: RunnableArgumentCommand {
    static let name = "add"

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Add an event. A start without a time makes an all-day event."),
            arg("title", as: String.self, arity: .variadic, help: "Title; quoting is optional."),
            opt("start", short: "s", as: String.self, help: "Start, e.g. 'tomorrow 14:00' or fri (all-day)."),
            opt("end", short: "e", as: String.self, help: "End; for an all-day event its last day."),
            opt("duration", short: "d", as: String.self, help: "Length instead of --end, e.g. 45m, 1h30m, 2d (default 1h)."),
            opt("calendar", short: "c", as: String.self, help: "Calendar title or identifier (default: the default calendar)."),
            opt("location", short: "l", as: String.self, help: "Location."),
            opt("notes", short: "n", as: String.self, help: "Notes."),
            opt("url", as: String.self, help: "Link."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        guard let title = try joinedTitle(invocation, "title") else {
            throw CLIFailure.missing("a title")
        }
        guard let startText = try invocation.value("start", as: String.self) else {
            throw CLIFailure.missing("--start")
        }
        let start = try CLIDates.parse(startText)
        let endText = try invocation.value("end", as: String.self)
        let durationText = try invocation.value("duration", as: String.self)

        if endText != nil, durationText != nil {
            throw CLIFailure.conflicting("--end and --duration")
        }

        var end = try CLIDates.wire(endText)
        if let durationText {
            end = CalendarCommand.end(start: start, duration: try AppleDuration.parse(durationText))
        }

        let event = try await CLIAccess.calendar().createEvent(
            CalendarEventCreation(
                title: title,
                startDate: start.text,
                endDate: end,
                calendar: try invocation.value("calendar", as: String.self),
                location: try invocation.value("location", as: String.self),
                notes: try invocation.value("notes", as: String.self),
                url: try invocation.value("url", as: String.self)
            )
        )

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(event)
            return
        }
        print("Added \(shortIdentifier(event.itemIdentifier))  \(CLIDates.day(event.startDate)) \(CalendarCommand.when(event))  \(event.title)  [\(event.calendarTitle)]")
    }
}

enum CalendarEditCommand: RunnableArgumentCommand {
    static let name = "edit"

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Change an event. Moving the start keeps its length unless --end or --duration is given; an empty value clears location, notes or url."),
            arg("ref", as: String.self, help: "The event's REF or identifier."),
            CalendarCommand.occurrenceOption(),
            opt("title", short: "t", as: String.self, help: "New title."),
            opt("start", short: "s", as: String.self, help: "New start."),
            opt("end", short: "e", as: String.self, help: "New end."),
            opt("duration", short: "d", as: String.self, help: "New length from the (new) start."),
            opt("calendar", short: "c", as: String.self, help: "Move to this calendar."),
            opt("location", short: "l", as: String.self, help: "New location."),
            opt("notes", short: "n", as: String.self, help: "New notes."),
            opt("url", as: String.self, help: "New link."),
            flag("future", negation: .none, help: "Also change every later occurrence of a repeating event."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let provider = try await CLIAccess.calendar()
        let reference = try CalendarCommand.reference(invocation)
        let start = try invocation.value("start", as: String.self).map(CLIDates.parse)
        let endText = try invocation.value("end", as: String.self)
        let durationText = try invocation.value("duration", as: String.self)

        if endText != nil, durationText != nil {
            throw CLIFailure.conflicting("--end and --duration")
        }

        var end = try CLIDates.wire(endText)
        if let durationText {
            let duration = try AppleDuration.parse(durationText)
            let base: AppleDateValue
            if let start {
                base = start
            } else {
                let current = try await provider.event(reference)
                guard let value = AppleDateValue(current.startDate) else {
                    throw CLIFailure.missing("the event's start")
                }
                base = value
            }
            end = CalendarCommand.end(start: base, duration: duration)
        }

        let event = try await provider.updateEvent(
            CalendarEventUpdate(
                event: reference,
                title: try invocation.value("title", as: String.self),
                startDate: start?.text,
                endDate: end,
                calendar: try invocation.value("calendar", as: String.self),
                location: try invocation.value("location", as: String.self),
                notes: try invocation.value("notes", as: String.self),
                url: try invocation.value("url", as: String.self),
                span: try invocation.flag("future") ? .future_events : .this_event
            )
        )

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(event)
            return
        }
        print("Updated \(shortIdentifier(event.itemIdentifier))  \(CLIDates.day(event.startDate)) \(CalendarCommand.when(event))  \(event.title)  [\(event.calendarTitle)]")
    }
}

enum CalendarRemoveCommand: RunnableArgumentCommand {
    static let name = "remove"
    static let aliases = ["rm"]

    static func components() throws -> [CommandComponentLowerable] {
        [
            about("Remove an event. Shows what it would remove unless --yes is given."),
            arg("ref", as: String.self, help: "The event's REF or identifier."),
            CalendarCommand.occurrenceOption(),
            flag("future", negation: .none, help: "Also remove every later occurrence of a repeating event."),
            flag("yes", short: "y", negation: .none, help: "Remove it."),
            CLIOutput.jsonFlag(),
        ]
    }

    static func run(_ invocation: ParsedInvocation) async throws {
        let provider = try await CLIAccess.calendar()
        let reference = try CalendarCommand.reference(invocation)
        let future = try invocation.flag("future")

        guard try invocation.flag("yes") else {
            let event = try await provider.event(reference)
            print("Would remove\(future ? " this and later occurrences of" : ""):")
            try CalendarCommand.printEvent(event, invocation)
            print("Pass --yes to remove it.")
            return
        }

        let event = try await provider.removeEvent(reference, span: future ? .future_events : .this_event)

        if try CLIOutput.json(invocation) {
            try CLIOutput.print(event)
            return
        }
        print("Removed \(shortIdentifier(event.itemIdentifier))  \(CLIDates.day(event.startDate)) \(CalendarCommand.when(event))  \(event.title)")
    }
}
