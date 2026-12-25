import Foundation

/// The Library's day headers ("Today", "Yesterday", a date) over its rows.
public enum LibraryDays {
    /// `items` under their days' labels, each day where its first item is. `label` writes a day: a calendar and a date
    /// formatter took most of the time Archived Tabs needed for each letter of a search, asked for every row. The rows
    /// come newest first, so it's asked again only when a row falls outside the day of the row before it.
    public static func grouped<T>(_ items: [T], date: KeyPath<T, Date>, calendar: Calendar = .current,
                                  label: (Date) -> String) -> [(String, [T])] {
        var groups: [(String, [T])] = []
        var places: [String: Int] = [:]
        var day: DateInterval?
        var place = 0
        for item in items {
            let at = item[keyPath: date]
            // DateInterval.contains takes its end too, which is the next day's midnight.
            if let day, at.isAtOrAfter(day.start), at < day.end {
                groups[place].1.append(item)
                continue
            }
            day = calendar.dateInterval(of: .day, for: at)
            let name = label(at)
            if let known = places[name] {
                place = known
                groups[place].1.append(item)
            } else {
                place = groups.count
                places[name] = place
                groups.append((name, [item]))
            }
        }
        return groups
    }
}
