import SwiftUI

extension EnvironmentValues {
    @Entry var relativeDateReference = Date.now
}

extension Date {
    /// "Yesterday", "Today", "Tomorrow", or a short weekday and date.
    func dayLabel(relativeTo reference: Date, calendar: Calendar = .current) -> Text {
        let today = calendar.startOfDay(for: reference)
        switch calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: self)).day {
        case -1: return Text("Yesterday")
        case 0: return Text("Today")
        case 1: return Text("Tomorrow")
        default: return Text(self, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
    }
}
