import CraCore
import EventKit
import EventKitUI
import UIKit

/// A calendar file's events, offered to the iPhone's calendar (Arc Search 1.23, `MobileCalendarFile`): one event opens the
/// calendar's own editor, which asks for no permission and saves nothing until Add; several are added behind one question,
/// with leave only to add. Cra never reads the calendar.
extension DownloadManager: EKEventEditViewDelegate {
    private static let events = EKEventStore()

    /// nil when the file holds nothing Cra can add as it means it: it is previewed or announced as any download.
    func calendarSheet(for item: MobileDownloads.Item) -> UIViewController? {
        let url = file(for: item)
        guard MobileDownloads.opening(forName: item.name) == .calendar,
              let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, Int64(size) <= MobileCalendarFile.largestFile,
              let data = try? Data(contentsOf: url) else { return nil }
        switch MobileCalendarFile.offer(for: data, floating: .current) {
        case .editor(let event):
            let editor = EKEventEditViewController()
            editor.eventStore = Self.events
            editor.event = Self.event(event)
            editor.editViewDelegate = self
            return editor
        case .addAll(let events):
            let alert = UIAlertController(title: MobileCalendarFile.question(count: events.count),
                                          message: MobileCalendarFile.summary(of: events), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: L10n.tr("Cancel"), style: .cancel))
            let add = UIAlertAction(title: L10n.tr("Add All"), style: .default) { [weak self] _ in self?.addAll(events) }
            alert.addAction(add)
            alert.preferredAction = add
            return alert
        case nil:
            return nil
        }
    }

    func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
        controller.dismiss(animated: true) { [weak self] in
            if action == .saved { self?.onCalendar?(MobileCalendarFile.addedNote(count: 1), true) }
        }
    }

    private func addAll(_ events: [MobileCalendarFile.Event]) {
        Task { @MainActor in
            guard (try? await Self.events.requestWriteOnlyAccessToEvents()) == true else {
                onCalendar?(L10n.tr("Allow Calendars for Cra in iPhone Settings"), false)
                return
            }
            guard let calendar = Self.events.defaultCalendarForNewEvents else {
                onCalendar?(L10n.tr("Couldn't add the events"), false)
                return
            }
            do {
                for event in events {
                    let made = Self.event(event)
                    made.calendar = calendar
                    try Self.events.save(made, span: .futureEvents, commit: false)
                }
                // All of them or none.
                try Self.events.commit()
                onCalendar?(MobileCalendarFile.addedNote(count: events.count), true)
            } catch {
                Self.events.reset()
                onCalendar?(L10n.tr("Couldn't add the events"), false)
            }
        }
    }

    private static func event(_ from: MobileCalendarFile.Event) -> EKEvent {
        let event = EKEvent(eventStore: events)
        event.title = from.title
        event.isAllDay = from.isAllDay
        event.startDate = from.start
        event.endDate = from.end
        if let zone = from.timeZone.flatMap(TimeZone.init(identifier:)) { event.timeZone = zone }
        event.location = from.location
        event.notes = from.notes
        event.url = from.url.flatMap(URL.init(string:))
        for offset in from.alarms { event.addAlarm(EKAlarm(relativeOffset: offset)) }
        if let rule = from.recurrence { event.addRecurrenceRule(self.rule(rule)) }
        return event
    }

    private static func rule(_ from: MobileCalendarFile.Recurrence) -> EKRecurrenceRule {
        let frequency: EKRecurrenceFrequency = switch from.frequency {
        case .daily: .daily
        case .weekly: .weekly
        case .monthly: .monthly
        case .yearly: .yearly
        }
        let end: EKRecurrenceEnd? = switch from.end {
        case .count(let count): EKRecurrenceEnd(occurrenceCount: count)
        case .until(let date): EKRecurrenceEnd(end: date)
        case nil: nil
        }
        func numbers(_ list: [Int]) -> [NSNumber]? { list.isEmpty ? nil : list.map { NSNumber(value: $0) } }
        let days = from.days.compactMap { day in EKWeekday(rawValue: day.weekday).map { EKRecurrenceDayOfWeek($0, weekNumber: day.ordinal) } }
        return EKRecurrenceRule(recurrenceWith: frequency, interval: from.interval, daysOfTheWeek: days.isEmpty ? nil : days,
                                daysOfTheMonth: numbers(from.monthDays), monthsOfTheYear: numbers(from.months), weeksOfTheYear: nil,
                                daysOfTheYear: nil, setPositions: numbers(from.positions), end: end)
    }
}
