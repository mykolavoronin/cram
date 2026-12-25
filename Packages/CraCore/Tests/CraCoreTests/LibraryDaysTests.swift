import CraCore
import Foundation
import Testing

/// The day headers of Library ▸ Archived Tabs and Downloads.
struct LibraryDaysTests {
    private struct Row { let at: Date }

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
        return c
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func label(_ date: Date) -> String {
        let c = calendar.dateComponents([.month, .day], from: date)
        return "\(c.month!)/\(c.day!)"
    }

    private func days(_ dates: [Date]) -> [String] {
        LibraryDays.grouped(dates.map(Row.init), date: \.at, calendar: calendar, label: label).map { "\($0.0): \($0.1.count)" }
    }

    @Test func rowsGoUnderTheirDayInOrder() {
        #expect(days([at(25, 9), at(25, 0), at(24, 23, 59), at(24, 8), at(20, 12)]) == ["12/25: 2", "12/24: 2", "12/20: 1"])
        #expect(days([]).isEmpty)
    }

    /// Midnight belongs to the day it starts, also right after a row of the day before it.
    @Test func midnightStartsItsDay() {
        #expect(days([at(24, 12), at(25, 0)]) == ["12/24: 1", "12/25: 1"])
    }

    /// Rows out of order (an entry another Mac's clock dated) still share one header.
    @Test func aDayMetAgainKeepsItsOneHeader() {
        let rows = [at(25, 9), at(24, 9), at(25, 8), at(24, 7)].map(Row.init)
        let groups = LibraryDays.grouped(rows, date: \.at, calendar: calendar, label: label)
        #expect(groups.map(\.0) == ["12/25", "12/24"])
        #expect(groups.map { $0.1.map(\.at) } == [[at(25, 9), at(25, 8)], [at(24, 9), at(24, 7)]])
    }

    /// The day the clock goes back has 25 hours.
    @Test func aLongDayIsOneDay() {
        #expect(days([at(25, 23, 30, month: 10), at(25, 0, 30, month: 10)]) == ["10/25: 2"])
    }

    /// Writing a day's label for each of thousands of rows took most of each search's time.
    @Test func aDayIsWrittenOnce() {
        var asked = 0
        let rows = (0..<1000).map { Row(at: at(25, 23).addingTimeInterval(-Double($0) * 60)) }
        _ = LibraryDays.grouped(rows, date: \.at, calendar: calendar) { d in
            asked += 1
            return label(d)
        }
        #expect(asked == 1)
    }
}
