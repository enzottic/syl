import Foundation

extension Calendar {
    /// The day's last millisecond, the finest precision that sync and backups keep.
    public nonisolated func endOfDay(for date: Date) -> Date {
        let nextDay = self.date(byAdding: .day, value: 1, to: startOfDay(for: date)) ?? date
        return nextDay.addingTimeInterval(-0.001)
    }
}
