import AppleCalendar
import AppleTime

enum CalendarRunner {
    static func events(_ options: EventsOptions) async throws {
        let events = try await CLIAccess.calendar().events(options.query)

        try options.output.emit(events) {
            guard !events.isEmpty else {
                print("No events.")
                return
            }

            var lastDay = ""
            printTable(
                ["REF", "DAY", "WHEN", "CALENDAR", "TITLE", "LOCATION"],
                events.map { event in
                    let day = CLIDates.day(event.startDate)
                    defer { lastDay = day }
                    return [
                        shortIdentifier(event.itemIdentifier),
                        day == lastDay ? "" : day,
                        when(event),
                        event.calendarTitle,
                        title(event),
                        oneLine(event.location),
                    ]
                }
            )
        }
    }

    static func calendars(_ output: OutputOptions) async throws {
        let calendars = try await CLIAccess.calendar().calendars()

        try output.emit(calendars) {
            printTable(
                ["ACCOUNT", "CALENDAR", "WRITABLE", "DEFAULT", "IDENTIFIER"],
                calendars.map {
                    [$0.source, $0.title, $0.allowsModifications ? "yes" : "no", $0.isDefault ? "yes" : "", $0.identifier]
                }
            )
        }
    }

    static func show(_ options: EventShowOptions) async throws {
        let event = try await CLIAccess.calendar().event(options.event.reference())
        try options.output.emit(event) { printEvent(event) }
    }

    static func add(_ options: EventAddOptions) async throws {
        let event = try await CLIAccess.calendar().createEvent(options.creation)
        try options.output.emit(event) { print(summary("Added", event)) }
    }

    static func edit(_ options: EventEditOptions) async throws {
        let provider = try await CLIAccess.calendar()
        var end = options.end

        if let duration = options.duration {
            var start = options.start
            if start == nil {
                start = AppleDateValue(try await provider.event(options.reference).startDate)
            }
            guard let start else {
                throw CLIFailure.missing("the event's start")
            }
            end = EventSpan.end(start: start, duration: duration)
        }

        let event = try await provider.updateEvent(
            CalendarEventUpdate(
                event: options.reference,
                title: options.title,
                startDate: options.start?.text,
                endDate: end,
                calendar: options.calendar,
                location: options.location,
                notes: options.notes,
                url: options.url,
                span: options.span
            )
        )
        try options.output.emit(event) { print(summary("Updated", event)) }
    }

    static func remove(_ options: EventRemoveOptions) async throws {
        let provider = try await CLIAccess.calendar()
        let reference = try options.event.reference()

        guard options.yes else {
            let event = try await provider.event(reference)
            print("Would remove\(options.future ? " this and every later occurrence of" : ""):")
            printEvent(event)
            print("Pass --yes to remove it.")
            return
        }

        let event = try await provider.removeEvent(
            reference,
            span: options.future ? .future_events : .this_event
        )
        try options.output.emit(event) { print(summary("Removed", event)) }
    }
}

private extension CalendarRunner {
    /// `14:00–15:00`, `all day`, or with the end's day when it ends on another day.
    static func when(_ event: CalendarEvent) -> String {
        if event.isAllDay {
            return event.startDate == event.endDate
                ? "all day"
                : "all day → \(CLIDates.day(event.endDate))"
        }
        return CLIDates.day(event.startDate) == CLIDates.day(event.endDate)
            ? "\(CLIDates.time(event.startDate))–\(CLIDates.time(event.endDate))"
            : "\(CLIDates.time(event.startDate)) → \(CLIDates.display(event.endDate))"
    }

    static func title(_ event: CalendarEvent) -> String {
        event.isRecurring ? "\(event.title) ↻" : event.title
    }

    static func summary(_ verb: String, _ event: CalendarEvent) -> String {
        "\(verb) \(shortIdentifier(event.itemIdentifier))  \(CLIDates.day(event.startDate)) \(when(event))  \(event.title)  [\(event.calendarTitle)]"
    }

    static func printEvent(_ event: CalendarEvent) {
        printFields([
            ("ref", shortIdentifier(event.itemIdentifier)),
            ("title", title(event)),
            ("day", CLIDates.day(event.startDate)),
            ("when", when(event)),
            ("calendar", event.calendarTitle),
            ("location", event.location),
            ("url", event.url),
            ("notes", event.notes),
            ("id", event.itemIdentifier),
        ])
    }
}
