import Foundation

extension ExpenseSplit {
    /// A Gregorian date without a time or zone, so it's the same day for everyone who opens the link.
    public struct Day: Equatable, Sendable {
        /// `YYYY-MM-DD`
        public let text: String
        private let components: DateComponents
        private let noonGMT: Date

        public init?(_ text: String) {
            guard let match = text.wholeMatch(of: /([0-9]{4})-([0-9]{2})-([0-9]{2})/),
                  let year = Int(match.1), let month = Int(match.2), let day = Int(match.3) else { return nil }
            let components = DateComponents(year: year, month: month, day: day, hour: 12)
            // Checked in GMT because some zones have skipped a whole day.
            let gregorian = Self.gregorian(in: .gmt)
            guard components.isValidDate(in: gregorian), let noonGMT = gregorian.date(from: components) else { return nil }
            self.text = text
            self.components = components
            self.noonGMT = noonGMT
        }

        /// The day `date` falls on in the calendar's time zone.
        public init?(containing date: Date, calendar: Calendar = .current) {
            self.init(date.formatted(Date.ISO8601FormatStyle(timeZone: calendar.timeZone).year().month().day()))
        }

        /// Noon on this day in the calendar's time zone, clear of clock changes around midnight.
        public func date(in calendar: Calendar = .current) -> Date {
            Self.gregorian(in: calendar.timeZone).date(from: components) ?? noonGMT
        }

        private static func gregorian(in timeZone: TimeZone) -> Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            return calendar
        }
    }
}
