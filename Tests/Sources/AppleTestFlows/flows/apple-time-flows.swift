import AppleTime
import Foundation
import TestFlows

/// Monday 14 December 2026, 10:00 in Amsterdam (09:00 UTC).
private let amsterdam: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
    return calendar
}()

private let reference = Date(timeIntervalSince1970: 1_797_238_800)

private func parse(_ text: String) throws -> AppleDateValue {
    try AppleDateExpression.parse(text, now: reference, calendar: amsterdam)
}

private func utc(_ text: String) -> AppleDateValue {
    AppleDateValue(text)!
}

private func rejects(_ body: () throws -> Any) -> Bool {
    do {
        _ = try body()
        return false
    } catch {
        return true
    }
}

extension AppleFlowSuite {
    static var appleDateValueFlow: TestFlow {
        TestFlow(
            "apple-date-value",
            tags: ["time", "wire"]
        ) {
            Step("reference instant is Monday 09:00 UTC") {
                try Expect.equal(AppleDateValue.string(reference), "2026-12-14T09:00:00.000Z", "reference")
                try Expect.equal(amsterdam.component(.weekday, from: reference), 2, "reference.weekday")
            }

            Step("days and instants round-trip") {
                try Expect.equal(AppleDateValue("2026-12-15"), .day(year: 2026, month: 12, day: 15), "day")
                try Expect.equal(AppleDateValue("2026-12-15")?.text, "2026-12-15", "day.text")
                try Expect.equal(utc("2026-12-15T13:00:00Z").text, "2026-12-15T13:00:00.000Z", "instant.text")
                try Expect.equal(utc("2026-12-15T14:00:00+01:00"), utc("2026-12-15T13:00:00.000Z"), "instant.offset")
            }

            Step("invalid wire values are refused") {
                try Expect.true(AppleDateValue("2026-02-30") == nil, "day.invalid")
                try Expect.true(AppleDateValue("2026-13-01") == nil, "month.invalid")
                try Expect.true(AppleDateValue("15-12-2026") == nil, "order.invalid")
                try Expect.true(AppleDateValue("tomorrow") == nil, "words.invalid")
            }

            Step("components without an hour are a day") {
                try Expect.equal(
                    AppleDateValue(components: DateComponents(year: 2026, month: 12, day: 15), calendar: amsterdam),
                    .day(year: 2026, month: 12, day: 15),
                    "components.day"
                )
                try Expect.equal(
                    AppleDateValue(components: DateComponents(year: 2026, month: 12, day: 15, hour: 14), calendar: amsterdam),
                    utc("2026-12-15T13:00:00Z"),
                    "components.instant"
                )
            }
        }
    }

    static var appleDateExpressionFlow: TestFlow {
        TestFlow(
            "apple-date-expression",
            tags: ["time", "input"]
        ) {
            Step("named and relative days stay days") {
                try Expect.equal(try parse("today"), .day(year: 2026, month: 12, day: 14), "today")
                try Expect.equal(try parse("Tomorrow"), .day(year: 2026, month: 12, day: 15), "tomorrow")
                try Expect.equal(try parse("yesterday"), .day(year: 2026, month: 12, day: 13), "yesterday")
                try Expect.equal(try parse("fri"), .day(year: 2026, month: 12, day: 18), "fri")
                try Expect.equal(try parse("monday"), .day(year: 2026, month: 12, day: 21), "monday.next-week")
                try Expect.equal(try parse("+3d"), .day(year: 2026, month: 12, day: 17), "plus-days")
                try Expect.equal(try parse("-1w"), .day(year: 2026, month: 12, day: 7), "minus-week")
                try Expect.equal(try parse("2026-12-15"), .day(year: 2026, month: 12, day: 15), "iso-day")
            }

            Step("a time makes an instant in local time") {
                try Expect.equal(try parse("tomorrow 9:00"), utc("2026-12-15T08:00:00Z"), "tomorrow.time")
                try Expect.equal(try parse("9am tomorrow"), utc("2026-12-15T08:00:00Z"), "time.first")
                try Expect.equal(try parse("9 pm"), utc("2026-12-14T20:00:00Z"), "spaced.meridiem")
                try Expect.equal(try parse("12am"), utc("2026-12-13T23:00:00Z"), "midnight.meridiem")
                try Expect.equal(try parse("14:00"), utc("2026-12-14T13:00:00Z"), "time.alone")
                try Expect.equal(try parse("noon"), utc("2026-12-14T11:00:00Z"), "noon")
                try Expect.equal(try parse("2026-12-15 14:00"), utc("2026-12-15T13:00:00Z"), "iso-day.time")
                try Expect.equal(try parse("fri 18:30"), utc("2026-12-18T17:30:00Z"), "weekday.time")
            }

            Step("clock offsets move from now") {
                try Expect.equal(try parse("now"), .instant(reference), "now")
                try Expect.equal(try parse("+2h"), utc("2026-12-14T11:00:00Z"), "plus-hours")
                try Expect.equal(try parse("in 30m"), utc("2026-12-14T09:30:00Z"), "in-minutes")
            }

            Step("wire instants pass through") {
                try Expect.equal(try parse("2026-12-15T13:00:00Z"), utc("2026-12-15T13:00:00Z"), "iso-instant")
            }

            Step("unclear input is refused") {
                for text in ["", "9", "13pm", "25:00", "9:5", "blah", "tomorrow today", "in", "2026-02-30", "fri fri"] {
                    try Expect.true(rejects { try parse(text) }, "rejects '\(text)'")
                }
            }
        }
    }

    static var appleDurationFlow: TestFlow {
        TestFlow(
            "apple-duration",
            tags: ["time", "input"]
        ) {
            Step("units and clock form") {
                try Expect.equal(try AppleDuration.parse("90m"), 5_400, "minutes")
                try Expect.equal(try AppleDuration.parse("1h30m"), 5_400, "hours.minutes")
                try Expect.equal(try AppleDuration.parse("1:30"), 5_400, "clock")
                try Expect.equal(try AppleDuration.parse("2d"), 172_800, "days")
                try Expect.equal(try AppleDuration.parse("1W"), 604_800, "weeks")
            }

            Step("unclear durations are refused") {
                for text in ["", "30", "0m", "1x", "h", "1h30", "-1h", "0:00"] {
                    try Expect.true(rejects { try AppleDuration.parse(text) }, "rejects '\(text)'")
                }
            }
        }
    }
}
