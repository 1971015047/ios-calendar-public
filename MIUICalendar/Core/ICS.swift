import Foundation

enum ICS {
    static func export(events: [CalendarEvent], categories: [EventCategory]) -> String {
        var lines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//ColdCoffee//MIUICalendar//CN",
            "CALSCALE:GREGORIAN",
            "METHOD:PUBLISH",
            "X-WR-CALNAME:日历"
        ]

        let stamp = utcFormatter.string(from: Date())
        for event in events {
            lines.append("BEGIN:VEVENT")
            lines.append("UID:\(event.icsUID)")
            lines.append("DTSTAMP:\(stamp)")

            if event.isAllDay {
                let start = CalendarMath.startOfDay(event.start)
                var end = CalendarMath.startOfDay(event.end)
                if end <= start {
                    end = CalendarMath.add(.day, value: 1, to: start)
                }
                lines.append("DTSTART;VALUE=DATE:\(dateFormatter.string(from: start))")
                lines.append("DTEND;VALUE=DATE:\(dateFormatter.string(from: end))")
            } else {
                lines.append("DTSTART:\(utcFormatter.string(from: event.start))")
                lines.append("DTEND:\(utcFormatter.string(from: event.end))")
            }

            lines.append("SUMMARY:\(escape(event.trimmedTitle.isEmpty ? "未命名日程" : event.trimmedTitle))")
            if !event.location.isEmpty {
                lines.append("LOCATION:\(escape(event.location))")
            }
            if !event.notes.isEmpty {
                lines.append("DESCRIPTION:\(escape(event.notes))")
            }
            if let rrule = rrule(for: event.repeatRule) {
                lines.append("RRULE:\(rrule)")
            }

            if let reminder = event.reminderMinutes {
                lines.append("BEGIN:VALARM")
                lines.append("ACTION:DISPLAY")
                lines.append("DESCRIPTION:\(escape(event.trimmedTitle))")
                lines.append("TRIGGER:\(reminder == 0 ? "PT0S" : "-PT\(reminder)M")")
                lines.append("END:VALARM")
            }

            lines.append("END:VEVENT")
        }

        lines.append("END:VCALENDAR")
        return lines.flatMap { fold($0) }.joined(separator: "\r\n") + "\r\n"
    }

    static func parse(_ text: String) -> [CalendarEvent] {
        let unfolded = unfold(text)
        let lines = unfolded
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var result: [CalendarEvent] = []
        var index = 0

        while index < lines.count {
            guard lines[index].uppercased() == "BEGIN:VEVENT" else {
                index += 1
                continue
            }
            index += 1

            var properties: [String: String] = [:]
            var trigger: String?

            while index < lines.count, lines[index].uppercased() != "END:VEVENT" {
                let line = lines[index]
                if line.uppercased().hasPrefix("TRIGGER:") {
                    trigger = String(line.dropFirst("TRIGGER:".count))
                } else if let separator = line.firstIndex(of: ":") {
                    let left = String(line[line.startIndex..<separator])
                    let value = String(line[line.index(after: separator)...])
                    let name = left.split(separator: ";").first.map(String.init)?.uppercased() ?? left.uppercased()
                    if properties[name] == nil {
                        properties[name] = value
                    }
                }
                index += 1
            }

            if index < lines.count { index += 1 }
            if let event = makeEvent(properties: properties, trigger: trigger) {
                result.append(event)
            }
        }
        return result
    }

    private static func makeEvent(properties: [String: String], trigger: String?) -> CalendarEvent? {
        guard let startRaw = properties["DTSTART"],
              let start = parseDate(startRaw, isDateOnly: isDateOnly(startRaw)) else {
            return nil
        }

        let isAllDay = isDateOnly(startRaw)
        let endRaw = properties["DTEND"]
        var end: Date
        if let endRaw, let parsed = parseDate(endRaw, isDateOnly: isDateOnly(endRaw)) {
            end = parsed
        } else {
            end = isAllDay
                ? CalendarMath.add(.day, value: 1, to: CalendarMath.startOfDay(start))
                : start.addingTimeInterval(3_600)
        }

        if isAllDay {
            let dayStart = CalendarMath.startOfDay(start)
            var dayEnd = CalendarMath.startOfDay(end)
            if dayEnd <= dayStart {
                dayEnd = CalendarMath.add(.day, value: 1, to: dayStart)
            }
            end = dayEnd
        } else if end <= start {
            end = start.addingTimeInterval(3_600)
        }

        let title = unescape(properties["SUMMARY"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let repeatRule = parseRepeatRule(properties["RRULE"])
        let reminder = parseTrigger(trigger)

        return CalendarEvent(
            title: title.isEmpty ? "未命名日程" : title,
            notes: unescape(properties["DESCRIPTION"] ?? ""),
            location: unescape(properties["LOCATION"] ?? ""),
            isAllDay: isAllDay,
            start: start,
            end: end,
            categoryID: EventCategory.lifeID,
            reminderMinutes: reminder,
            repeatRule: repeatRule,
            externalUID: properties["UID"]
        )
    }

    private static func isDateOnly(_ raw: String) -> Bool {
        raw.uppercased().contains("VALUE=DATE") || raw.count == 8
    }

    private static func parseDate(_ raw: String, isDateOnly: Bool) -> Date? {
        let value = raw.components(separatedBy: ":").last ?? raw
        if isDateOnly {
            return dateFormatter.date(from: String(value.prefix(8)))
        }
        if value.hasSuffix("Z") {
            return utcFormatter.date(from: value)
        }
        return localFormatter.date(from: value)
    }

    private static func parseRepeatRule(_ raw: String?) -> RepeatRule {
        guard let raw else { return .none }
        let upper = raw.uppercased()
        if upper.contains("FREQ=DAILY") { return .daily }
        if upper.contains("FREQ=WEEKLY") { return .weekly }
        if upper.contains("FREQ=MONTHLY") { return .monthly }
        if upper.contains("FREQ=YEARLY") { return .yearly }
        return .none
    }

    private static func parseTrigger(_ raw: String?) -> Int? {
        guard let raw else { return nil }
        if raw.uppercased() == "PT0S" { return 0 }
        let upper = raw.uppercased()
        if upper.hasPrefix("-PT") {
            let value = upper.dropFirst(3)
            if value.hasSuffix("M"), let minutes = Int(value.dropLast()) {
                return minutes
            }
            if value.hasSuffix("H"), let hours = Int(value.dropLast()) {
                return hours * 60
            }
        }
        if upper.hasPrefix("-P"), upper.hasSuffix("D"), let days = Int(upper.dropFirst(2).dropLast()) {
            return days * 1_440
        }
        return nil
    }

    private static func rrule(for rule: RepeatRule) -> String? {
        switch rule {
        case .none: return nil
        case .daily: return "FREQ=DAILY"
        case .weekly: return "FREQ=WEEKLY"
        case .monthly: return "FREQ=MONTHLY"
        case .yearly: return "FREQ=YEARLY"
        }
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    private static func unescape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\N", with: "\n")
            .replacingOccurrences(of: "\\,", with: ",")
            .replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    private static func unfold(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n ", with: "")
            .replacingOccurrences(of: "\r\n\t", with: "")
            .replacingOccurrences(of: "\n ", with: "")
            .replacingOccurrences(of: "\n\t", with: "")
    }

    private static func fold(_ line: String) -> [String] {
        guard line.utf8.count > 75 else { return [line] }
        var result: [String] = []
        var current = ""
        var count = 0
        for character in line {
            let increment = String(character).utf8.count
            if count + increment > 73, !current.isEmpty {
                result.append(current)
                current = " " + String(character)
                count = 1 + increment
            } else {
                current.append(character)
                count += increment
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    private static let utcFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter
    }()

    private static let localFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd"
        return formatter
    }()
}
