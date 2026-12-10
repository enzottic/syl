import Foundation

public extension Date {
    func relative(to now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(self, inSameDayAs: now) {
            return "Today"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(self, inSameDayAs: yesterday) {
            return "Yesterday"
        }
        let daysDifference = calendar.dateComponents([.day], from: calendar.startOfDay(for: self), to: calendar.startOfDay(for: now)).day ?? 0
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        // Weekday name within the past week, otherwise a numeric date.
        formatter.dateFormat = (2..<7).contains(daysDifference) ? "EEEE" : "M/d/yyyy"
        return formatter.string(from: self)
    }
}
