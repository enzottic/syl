import Foundation

extension Calendar {
    /// The day's last millisecond, the finest precision that sync and backups keep.
    public nonisolated func endOfDay(for date: Date) -> Date {
        let nextDay = dateInterval(of: .day, for: date)?.end ?? date
        return nextDay.addingTimeInterval(-0.001)
    }
}
