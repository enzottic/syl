import Foundation

public extension Date {
    func relative(to now: Date = .now, calendar: Calendar = .current, locale: Locale = .current) -> String {
        if calendar.isDate(self, inSameDayAs: now) {
            return "Today"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(self, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let daysDifference = calendar.dateComponents([.day], from: calendar.startOfDay(for: self), to: calendar.startOfDay(for: now)).day ?? 0
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        // Weekday name within the past week, otherwise a numeric date.
        formatter.setLocalizedDateFormatFromTemplate((2..<7).contains(daysDifference) ? "EEEE" : "yMd")
        return formatter.string(from: self)
    }
}
