import Foundation
import WidgetKit

struct SpendingTimeline<Entry: TimelineEntry>: TimelineProvider {
    let preview: Entry
    let load: @MainActor (Date) -> Entry

    func placeholder(in context: Context) -> Entry { preview }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        Task { @MainActor in
            completion(context.isPreview ? preview : load(.now))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        getSnapshot(in: context) { entry in
            completion(Timeline(entries: [entry], policy: WidgetRefreshPolicy.standard(after: entry.date)))
        }
    }
}

/// Hourly refreshes catch iCloud changes while Syl is closed. Midnight takes priority at day rollover.
enum WidgetRefreshPolicy {
    static func standard(after date: Date, calendar: Calendar = .current) -> TimelineReloadPolicy {
        let nextHour = date.addingTimeInterval(3_600)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) else {
            return .after(nextHour)
        }
        return .after(min(nextHour, tomorrow))
    }
}
