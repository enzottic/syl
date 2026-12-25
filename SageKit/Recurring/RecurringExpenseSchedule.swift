import Foundation

extension RecurrenceFrequency {
    /// Legacy stepping. Fixed schedules use `RecurringExpenseSchedule` instead.
    public nonisolated func nextOccurrence(after date: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .daily:    return calendar.date(byAdding: .day, value: 1, to: date)
        case .weekly:   return calendar.date(byAdding: .weekOfYear, value: 1, to: date)
        case .biweekly: return calendar.date(byAdding: .weekOfYear, value: 2, to: date)
        case .monthly:  return calendar.date(byAdding: .month, value: 1, to: date)
        }
    }
}

extension RecurringExpenseRule {
    /// Without a generation cursor, skip occurrences before `date`. Otherwise the next
    /// pending occurrence may be overdue. The end date is inclusive.
    public nonisolated func nextOccurrence(after date: Date = .now, calendar: Calendar = .current) -> Date? {
        let schedule = RecurringExpenseSchedule(rule: self, legacyCalendar: calendar)
        var next = schedule.firstPendingOccurrence()
        if lastGeneratedDate == nil {
            while let occurrence = next, occurrence < date {
                next = schedule.nextOccurrence(after: occurrence)
            }
        }
        return next
    }
}

/// Fixed rules use the Gregorian calendar and their saved time zone, not the display calendar.
public nonisolated struct RecurringExpenseSchedule {
    private let rule: RecurringExpenseRule
    private let calendar: Calendar
    private let isFixed: Bool

    public init(rule: RecurringExpenseRule, legacyCalendar: Calendar = .current) {
        self.rule = rule
        isFixed = rule.recurrenceTimeZoneIdentifier != nil
        if let identifier = rule.recurrenceTimeZoneIdentifier {
            var calendar = Calendar(identifier: .gregorian)
            // Invalid imported identifiers must not fall back to a device-dependent zone.
            calendar.timeZone = TimeZone(identifier: identifier) ?? TimeZone(secondsFromGMT: 0)!
            self.calendar = calendar
        } else {
            calendar = legacyCalendar
        }
    }

    public func firstPendingOccurrence() -> Date? {
        var cursor = rule.lastGeneratedDate
        if isFixed, let boundary = rule.recurrenceEffectiveDate,
           rule.frequency == .monthly, boundary >= rule.startDate {
            // Conversion never creates a second occurrence in the boundary's month.
            cursor = max(cursor ?? boundary, boundary)
        }
        var next: Date?
        if let cursor {
            next = nextOccurrence(after: cursor)
        } else {
            next = bounded(rule.startDate)
        }
        if isFixed, let boundary = rule.recurrenceEffectiveDate {
            while let occurrence = next, occurrence <= boundary {
                next = nextOccurrence(after: occurrence)
            }
        }
        return next
    }

    public func nextOccurrence(after date: Date) -> Date? {
        guard isFixed else {
            guard let next = rule.frequency.nextOccurrence(after: date, calendar: calendar), next > date else { return nil }
            return bounded(next)
        }

        let targetDay: Date?
        switch rule.frequency {
        case .monthly:
            guard let month = startOfMonth(containing: date),
                  let nextMonth = calendar.date(byAdding: .month, value: 1, to: month),
                  let days = calendar.range(of: .day, in: .month, for: nextMonth) else { return nil }
            let day = min(calendar.component(.day, from: rule.startDate), days.count)
            targetDay = calendar.date(byAdding: .day, value: day - 1, to: nextMonth)
        case .daily, .weekly, .biweekly:
            let days = rule.frequency == .daily ? 1 : (rule.frequency == .weekly ? 7 : 14)
            targetDay = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: date))
        }
        guard let targetDay else { return nil }
        let time = calendar.dateComponents([.hour, .minute, .second], from: rule.startDate)
        // Keep DST adjustments on the intended day (New York 02:30 -> 03:30).
        // Foundation can skip partial-hour gaps when minutes are specified, so
        // fall back to the first valid time in the hour (Lord Howe 02:15 -> 02:30).
        var resolvedTime: Date?
        for (components, policy) in [
            (time, Calendar.MatchingPolicy.nextTimePreservingSmallerComponents),
            (time, .nextTime),
            (DateComponents(hour: time.hour), .nextTime)
        ] {
            if let candidate = calendar.nextDate(
                after: calendar.startOfDay(for: targetDay).addingTimeInterval(-1),
                matching: components,
                matchingPolicy: policy,
                repeatedTimePolicy: .first
            ), calendar.isDate(candidate, inSameDayAs: targetDay) {
                resolvedTime = candidate
                break
            }
        }
        guard let wholeSecond = resolvedTime else { return nil }
        let timestamp = rule.startDate.timeIntervalSince1970
        let next = wholeSecond.addingTimeInterval(timestamp - floor(timestamp))
        guard next > date else { return nil }
        return bounded(next)
    }

    func startOfMonth(containing date: Date) -> Date? {
        calendar.dateInterval(of: .month, for: date)?.start
    }

    private func bounded(_ date: Date) -> Date? {
        guard rule.endDate.map({ date <= $0 }) ?? true else { return nil }
        return date
    }
}

public nonisolated enum RecurringScheduleEditError: LocalizedError {
    case endBeforeStart

    public var errorDescription: String? {
        "End date must be on or after the start date."
    }
}

extension RecurringExpenseRule {
    /// Apply only after confirmation; the caller owns the transaction. Editing fixes
    /// the time zone and starts a new cadence without rewriting or backfilling expenses.
    public nonisolated func editSchedule(startDate: Date, frequency: RecurrenceFrequency, endDate: Date?,
                      in timeZone: TimeZone, after date: Date, existingExpenses: [Expense]) throws {
        guard endDate.map({ $0 >= startDate }) ?? true else {
            throw RecurringScheduleEditError.endBeforeStart
        }
        let lastRecorded = latestRecordedOccurrence(in: existingExpenses)
        enableFixedSchedule(in: timeZone, after: date, existingExpenses: existingExpenses)
        self.startDate = startDate
        self.frequency = frequency
        self.endDate = endDate
        keepUpcomingOccurrenceInBoundaryMonth(lastRecorded: lastRecorded)
        // The old cursor contributes to the boundary, not the new cadence.
        lastGeneratedDate = nil
    }

    /// Requires confirmation. The boundary can't move behind the old cursor, a previous
    /// conversion, or any recorded occurrence, even if the expense was moved.
    public nonisolated func enableFixedSchedule(in timeZone: TimeZone, after date: Date, existingExpenses: [Expense]) {
        recurrenceEffectiveDate = [date, recurrenceEffectiveDate, latestRecordedOccurrence(in: existingExpenses)]
            .compactMap(\.self).max()
        recurrenceTimeZoneIdentifier = timeZone.identifier
    }

    /// A monthly boundary rules out the rest of its month. When nothing was recorded that month
    /// and the new day is still ahead, end the boundary with the previous month instead.
    private nonisolated func keepUpcomingOccurrenceInBoundaryMonth(lastRecorded: Date?) {
        guard frequency == .monthly, let boundary = recurrenceEffectiveDate, startDate <= boundary else { return }
        let schedule = RecurringExpenseSchedule(rule: self)
        guard let month = schedule.startOfMonth(containing: boundary),
              lastRecorded.map({ $0 < month }) ?? true else { return }
        let previousMonthEnd = month.addingTimeInterval(-1)
        guard let upcoming = schedule.nextOccurrence(after: previousMonthEnd), upcoming > boundary else { return }
        recurrenceEffectiveDate = previousMonthEnd
    }

    private nonisolated func latestRecordedOccurrence(in existingExpenses: [Expense]) -> Date? {
        var latest = lastGeneratedDate
        let prefix = "v1:\(id.uuidString.lowercased()):"
        for expense in existingExpenses where expense.recurringExpenseId == id {
            let scheduledDate: Date
            if let key = expense.recurringOccurrenceKey {
                guard key.hasPrefix(prefix), let milliseconds = Int64(key.dropFirst(prefix.count)) else { continue }
                scheduledDate = Date(timeIntervalSince1970: Double(milliseconds) / 1_000)
            } else {
                scheduledDate = expense.recurringScheduledDate ?? expense.date
            }
            latest = max(latest ?? scheduledDate, scheduledDate)
        }
        return latest
    }
}
