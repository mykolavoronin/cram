import Foundation

/// A calendar file (.ics, RFC 5545) a page hands over, read into the events Cra offers to add: Arc Search 1.23's
/// "Downloading .ics files creates calendar events". iOS has no public reader for the format, and EventKit takes events
/// one by one, so the file is read here. An event is offered only as the file means it: a file with anything that would
/// put an event at the wrong time (a time zone Cra doesn't know, a repeat rule it can't hand to the calendar, a single
/// changed or left-out date of a repeating event) gives nil and stays an ordinary download.
public enum MobileCalendarFile {
    /// Far bigger than an invitation or a season's fixtures; a file is read into memory to be offered.
    public static let largestFile: Int64 = 2_000_000
    /// A file with more events than this is a whole calendar, not something to add from a page.
    public static let mostEvents = 200

    public struct Event: Equatable {
        public var title: String
        public var start: Date
        /// When it ends; for an all-day event the start of its last day, as EventKit wants it (the file's own end is the
        /// day after).
        public var end: Date
        public var isAllDay: Bool
        /// The zone the file gives the start in; nil for a floating time, an all-day event, or one in UTC.
        public var timeZone: String?
        public var location: String?
        public var notes: String?
        public var url: String?
        public var recurrence: Recurrence?
        /// Seconds from the start (negative: before) at which it reminds.
        public var alarms: [TimeInterval]

        public init(title: String, start: Date, end: Date, isAllDay: Bool = false, timeZone: String? = nil, location: String? = nil,
                    notes: String? = nil, url: String? = nil, recurrence: Recurrence? = nil, alarms: [TimeInterval] = []) {
            self.title = title
            self.start = start
            self.end = end
            self.isAllDay = isAllDay
            self.timeZone = timeZone
            self.location = location
            self.notes = notes
            self.url = url
            self.recurrence = recurrence
            self.alarms = alarms
        }
    }

    public struct Recurrence: Equatable {
        public enum Frequency: String { case daily = "DAILY", weekly = "WEEKLY", monthly = "MONTHLY", yearly = "YEARLY" }
        public enum End: Equatable { case count(Int), until(Date) }
        /// A day of the week, 1 for Sunday as EventKit counts, and which one of the month or year (0: every one).
        public struct Day: Equatable {
            public var weekday: Int
            public var ordinal: Int

            public init(weekday: Int, ordinal: Int = 0) {
                self.weekday = weekday
                self.ordinal = ordinal
            }
        }

        public var frequency: Frequency
        public var interval = 1
        public var end: End?
        public var days: [Day] = []
        public var monthDays: [Int] = []
        public var months: [Int] = []
        public var positions: [Int] = []

        public init(frequency: Frequency) { self.frequency = frequency }
    }

    /// What a file's events are offered as: one in the calendar's own editor, several behind one question.
    public enum Offer: Equatable {
        case editor(Event)
        case addAll([Event])
    }

    /// nil when the file isn't a calendar, holds no event, or holds one Cra can't add as the file means it. `floating` is
    /// the phone's zone, which a time without one is in.
    public static func offer(for data: Data, floating: TimeZone) -> Offer? {
        guard let events = events(in: data, floating: floating), let first = events.first else { return nil }
        return events.count == 1 ? .editor(first) : .addAll(events)
    }

    /// "Add 3 events to your calendar?"
    public static func question(count: Int) -> String {
        L10n.plural("Add %lld events to your calendar?", one: "Add %lld event to your calendar?", count)
    }

    /// The question's second line: the first few events' names.
    public static func summary(of events: [Event], limit: Int = 3) -> String {
        let names = events.prefix(limit).map(\.title)
        return names.joined(separator: "\n") + (events.count > limit ? "\n…" : "")
    }

    public static func addedNote(count: Int) -> String {
        L10n.plural("Added %lld events", one: "Added %lld event", count)
    }

    // MARK: Reading

    /// The file's events in its own order, cancelled ones left out.
    static func events(in data: Data, floating: TimeZone) -> [Event]? {
        guard Int64(data.count) <= largestFile else { return nil }
        let lines = unfolded(data)
        guard lines.first(where: { !$0.isEmpty })?.uppercased() == "BEGIN:VCALENDAR" else { return nil }
        var events: [Event] = []
        var stack: [String] = []
        var fields: [Property] = []
        var alarms: [[Property]] = []
        for line in lines where !line.isEmpty {
            guard let property = Property(line: line) else { continue }
            switch property.name {
            case "BEGIN":
                stack.append(property.value.uppercased())
                if stack.last == "VEVENT" { fields = []; alarms = [] }
                if stack.last == "VALARM" { alarms.append([]) }
            case "END":
                guard stack.popLast() == property.value.uppercased() else { return nil }
                if property.value.uppercased() == "VEVENT" {
                    if fields.contains(where: { $0.name == "STATUS" && $0.value.uppercased() == "CANCELLED" }) { continue }
                    guard events.count < mostEvents, let event = event(from: fields, alarms: alarms, floating: floating) else { return nil }
                    events.append(event)
                }
            default:
                if stack.last == "VEVENT" { fields.append(property) }
                if stack.last == "VALARM", !alarms.isEmpty { alarms[alarms.count - 1].append(property) }
            }
        }
        // Cut short, a file may be missing the line that changes what an event means.
        return stack.isEmpty ? events : nil
    }

    /// One `NAME;PARAM=value:value` line.
    struct Property: Equatable {
        var name: String
        var parameters: [String: String] = [:]
        var value: String

        init?(line: String) {
            // The first colon outside quotes ends the name and its parameters.
            var quoted = false
            var pieces: [String] = [""]
            var rest: Substring?
            for index in line.indices {
                let character = line[index]
                if character == "\"" { quoted.toggle(); continue }
                if !quoted, character == ":" { rest = line[line.index(after: index)...]; break }
                if !quoted, character == ";" { pieces.append(""); continue }
                pieces[pieces.count - 1].append(character)
            }
            guard let rest, !pieces[0].isEmpty else { return nil }
            name = pieces[0].uppercased()
            value = String(rest)
            for piece in pieces.dropFirst() {
                guard let equals = piece.firstIndex(of: "=") else { continue }
                parameters[piece[..<equals].uppercased()] = String(piece[piece.index(after: equals)...])
            }
        }
    }

    /// The file's lines with the folded ones joined. Joined as bytes: a fold may fall inside a letter's UTF-8.
    static func unfolded(_ data: Data) -> [String] {
        var bytes = [UInt8](data)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes.removeFirst(3) }
        var lines: [[UInt8]] = []
        for var line in bytes.split(separator: 0x0A, omittingEmptySubsequences: false).map(Array.init) {
            if line.last == 0x0D { line.removeLast() }
            if let first = line.first, first == 0x20 || first == 0x09, !lines.isEmpty {
                lines[lines.count - 1] += line.dropFirst()
            } else {
                lines.append(line)
            }
        }
        return lines.map { String(decoding: $0, as: UTF8.self) }
    }

    /// A text value: `\n`, `\,`, `\;` and `\\` undone.
    static func text(_ value: String) -> String {
        var out = ""
        var escaped = false
        for character in value {
            if escaped {
                out.append(character == "n" || character == "N" ? "\n" : character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else {
                out.append(character)
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func event(from fields: [Property], alarms: [[Property]], floating: TimeZone) -> Event? {
        func first(_ name: String) -> Property? { fields.first { $0.name == name } }
        func words(_ name: String) -> String? { first(name).map { text($0.value) }.flatMap { $0.isEmpty ? nil : $0 } }
        // One date of a repeating event moved, left out or added: the calendar can't be told that here.
        guard !fields.contains(where: { ["RECURRENCE-ID", "EXDATE", "RDATE", "EXRULE"].contains($0.name) }),
              fields.filter({ $0.name == "RRULE" }).count <= 1,
              let startField = first("DTSTART"), let start = moment(startField, floating: floating) else { return nil }
        var end = start.date
        if let endField = first("DTEND") {
            guard let given = moment(endField, floating: floating), given.isAllDay == start.isAllDay else { return nil }
            end = given.date
        } else if let length = first("DURATION") {
            guard let duration = Duration(length.value) else { return nil }
            end = duration.added(to: start.date, in: start.zone)
        } else if start.isAllDay {
            end = day(after: start.date, by: 1, in: start.zone)
        }
        guard end.isAtOrAfter(start.date) else { return nil }
        // The file's all-day end is the day after the last.
        if start.isAllDay { end = max(start.date, day(after: end, by: -1, in: start.zone)) }
        var recurrence: Recurrence?
        if let rule = first("RRULE") {
            guard let read = self.recurrence(rule.value, start: start) else { return nil }
            recurrence = read
        }
        let address = words("URL").flatMap { value -> String? in
            guard let scheme = URL(string: value)?.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
            return value
        }
        return Event(title: words("SUMMARY") ?? L10n.tr("New Event"), start: start.date, end: end, isAllDay: start.isAllDay,
                     timeZone: start.named, location: words("LOCATION"), notes: words("DESCRIPTION"), url: address, recurrence: recurrence,
                     alarms: alarms.compactMap(alarm))
    }

    /// An alarm before or after the start; one at a moment of its own, or counted from the end, is left out.
    private static func alarm(_ fields: [Property]) -> TimeInterval? {
        guard let trigger = fields.first(where: { $0.name == "TRIGGER" }), trigger.parameters["VALUE"]?.uppercased() != "DATE-TIME",
              trigger.parameters["RELATED"]?.uppercased() != "END", let duration = Duration(trigger.value) else { return nil }
        return duration.seconds
    }

    struct Moment: Equatable {
        var date: Date
        var isAllDay: Bool
        var zone: TimeZone
        /// The zone's name where the file gave one.
        var named: String?
    }

    /// `20261225`, `20261225T183000`, `20261225T173000Z`, with the zone in TZID. nil for a date that doesn't exist or a zone
    /// Cra doesn't know.
    static func moment(_ property: Property, floating: TimeZone) -> Moment? {
        let value = property.value.trimmingCharacters(in: .whitespaces).uppercased()
        let utc = value.hasSuffix("Z")
        let parts = (utc ? String(value.dropLast()) : value).split(separator: "T", omittingEmptySubsequences: false).map(String.init)
        guard let dayPart = parts.first, dayPart.count == 8, let day = Int(dayPart), dayPart.allSatisfy(\.isASCII) else { return nil }
        var zone = floating
        var named: String?
        var components = DateComponents()
        (components.year, components.month, components.day) = (day / 10_000, day / 100 % 100, day % 100)
        let isAllDay = parts.count == 1
        if !isAllDay {
            guard parts.count == 2, parts[1].count == 6 || parts[1].count == 4, let time = Int(parts[1]) else { return nil }
            let clock = parts[1].count == 6 ? time : time * 100
            // A leap second is the minute's last.
            (components.hour, components.minute, components.second) = (clock / 10_000, clock / 100 % 100, min(clock % 100, 59))
            if utc {
                zone = TimeZone(identifier: "UTC") ?? floating
            } else if let id = property.parameters["TZID"] {
                guard let known = timeZone(id) else { return nil }
                zone = known
                named = known.identifier
            }
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        guard components.year! > 0, (1...12).contains(components.month!), (1...31).contains(components.day!),
              (0...23).contains(components.hour ?? 0), (0...59).contains(components.minute ?? 0),
              let date = calendar.date(from: components),
              calendar.dateComponents([.month, .day], from: date) == DateComponents(month: components.month, day: components.day) else { return nil }
        return Moment(date: date, isAllDay: isAllDay, zone: zone, named: named)
    }

    private static func day(after date: Date, by days: Int, in zone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    /// `P1D`, `PT1H30M`, `-PT15M`, `P2W`.
    struct Duration: Equatable {
        var days = 0
        var time = 0
        var negative = false

        init?(_ value: String) {
            var rest = Substring(value.trimmingCharacters(in: .whitespaces).uppercased())
            if rest.first == "-" || rest.first == "+" { negative = rest.removeFirst() == "-" }
            guard rest.first == "P" else { return nil }
            rest.removeFirst()
            var inTime = false, any = false
            while !rest.isEmpty {
                if rest.first == "T", !inTime { inTime = true; rest.removeFirst(); continue }
                let digits = rest.prefix { $0.isASCII && $0.isNumber }
                guard !digits.isEmpty, digits.count <= 6, let number = Int(digits) else { return nil }
                rest = rest.dropFirst(digits.count)
                switch (rest.popFirst(), inTime) {
                case ("W", false): days += number * 7
                case ("D", false): days += number
                case ("H", true): time += number * 3600
                case ("M", true): time += number * 60
                case ("S", true): time += number
                default: return nil
                }
                any = true
            }
            guard any else { return nil }
        }

        var seconds: TimeInterval { TimeInterval((days * 86_400 + time) * (negative ? -1 : 1)) }

        /// A day is a calendar day, so an event over a clock change ends at the hour it says.
        func added(to date: Date, in zone: TimeZone) -> Date {
            MobileCalendarFile.day(after: date, by: negative ? -days : days, in: zone).addingTimeInterval(TimeInterval(negative ? -time : time))
        }
    }

    /// The parts of an RRULE that EventKit takes; nil for any other.
    private static func recurrence(_ value: String, start: Moment) -> Recurrence? {
        var parts: [String: String] = [:]
        for piece in value.uppercased().split(separator: ";") {
            guard let equals = piece.firstIndex(of: "=") else { return nil }
            parts[String(piece[..<equals])] = String(piece[piece.index(after: equals)...]).trimmingCharacters(in: .whitespaces)
        }
        guard let frequency = parts.removeValue(forKey: "FREQ").flatMap(Recurrence.Frequency.init(rawValue:)) else { return nil }
        var rule = Recurrence(frequency: frequency)
        // Numbers in `range`, never 0.
        func numbers(_ text: String, _ range: ClosedRange<Int>) -> [Int]? {
            let read = text.split(separator: ",", omittingEmptySubsequences: false).map { Int($0) }
            guard !read.isEmpty, read.allSatisfy({ $0.map { $0 != 0 && range.contains($0) } ?? false }) else { return nil }
            return read.compactMap { $0 }
        }
        for (name, text) in parts {
            switch name {
            case "INTERVAL":
                guard let interval = Int(text), (1...1000).contains(interval) else { return nil }
                rule.interval = interval
            case "COUNT":
                guard parts["UNTIL"] == nil, let count = Int(text), count > 0 else { return nil }
                rule.end = .count(count)
            case "UNTIL":
                guard var property = Property(line: "UNTIL:" + text) else { return nil }
                property.parameters["TZID"] = start.named
                guard let until = moment(property, floating: start.zone) else { return nil }
                // A last day counts whole.
                rule.end = .until(until.isAllDay && !start.isAllDay ? day(after: until.date, by: 1, in: start.zone).addingTimeInterval(-1) : until.date)
            case "BYDAY":
                let names = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
                for item in text.split(separator: ",", omittingEmptySubsequences: false) {
                    guard let weekday = names.firstIndex(of: String(item.suffix(2))) else { return nil }
                    let ordinal = item.dropLast(2)
                    // "The second Tuesday" means something only in a month or a year.
                    guard ordinal.isEmpty || frequency == .monthly || frequency == .yearly,
                          let number = ordinal.isEmpty ? 0 : Int(ordinal), ordinal.isEmpty || (number != 0 && abs(number) <= 53) else { return nil }
                    rule.days.append(.init(weekday: weekday + 1, ordinal: number))
                }
            case "BYMONTHDAY":
                guard let days = numbers(text, -31...31) else { return nil }
                if frequency == .monthly {
                    rule.monthDays = days
                } else {
                    // "Every year on 25 December", said in full: the start's own day, which a yearly rule keeps anyway.
                    var calendar = Calendar(identifier: .gregorian)
                    calendar.timeZone = start.zone
                    guard frequency == .yearly, parts["BYDAY"] == nil, days == [calendar.component(.day, from: start.date)] else { return nil }
                }
            case "BYMONTH":
                guard frequency == .yearly, let months = numbers(text, 1...12) else { return nil }
                rule.months = months
            case "BYSETPOS":
                guard parts["BYDAY"] != nil || parts["BYMONTHDAY"] != nil, let positions = numbers(text, -366...366) else { return nil }
                rule.positions = positions
            case "WKST":
                break
            default:
                return nil
            }
        }
        // Which day a week starts on, which EventKit can't be told, matters only to a rule that skips weeks and has several
        // days in each.
        if let weekStart = parts["WKST"], weekStart != "MO", frequency == .weekly, rule.interval > 1, rule.days.count > 1 { return nil }
        // A daily rule has no days for EventKit to take; every day named is the same rule by the week.
        if frequency == .daily, !rule.days.isEmpty {
            guard rule.interval == 1, rule.positions.isEmpty else { return nil }
            rule.frequency = .weekly
        }
        return rule
    }

    // MARK: Time zones

    /// The zone a TZID names: an IANA name, one behind a maker's prefix (`/citadel.org/…/Europe/Berlin`), or one of
    /// Windows' names, which Outlook and Exchange write.
    static func timeZone(_ id: String) -> TimeZone? {
        let name = id.trimmingCharacters(in: .whitespaces)
        if let windows = WindowsTimeZones.identifiers[name] { return TimeZone(identifier: windows) }
        let path = name.split(separator: "/").map(String.init)
        // Abbreviations such as "EST" are read by Foundation too, but say different things in different places.
        guard path.count > 1 else { return name == "UTC" || name == "GMT" ? TimeZone(identifier: "UTC") : nil }
        for count in [3, 2] where path.count >= count {
            let candidate = path.suffix(count).joined(separator: "/")
            if TimeZone.knownTimeZoneIdentifiers.contains(candidate) { return TimeZone(identifier: candidate) }
        }
        // Names since merged into another ("Asia/Calcutta") aren't among the known ones, but still open.
        return path.count <= 3 && !name.hasPrefix("/") ? TimeZone(identifier: name) : nil
    }
}
