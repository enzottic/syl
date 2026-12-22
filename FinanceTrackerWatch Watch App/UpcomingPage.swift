import SwiftUI

struct UpcomingPage: View {
    let snapshot: WatchSnapshot
    let now: Date

    var body: some View {
        let expenses = snapshot.upcoming(at: now)
        ScrollView {
            VStack(spacing: 6) {
                ForEach(expenses) { expense in
                    WatchExpenseRow(expense: expense, amount: snapshot.currency(expense.amount),
                                    detail: snapshot.dayLabel(expense.date, now: now))
                }
                if expenses.isEmpty {
                    Text(snapshot.upcoming == nil ? "Open Syl on iPhone to update upcoming expenses." : "No upcoming expenses")
                        .font(WatchStyle.detail)
                        .foregroundStyle(WatchStyle.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 80)
                }
            }
            .padding(.horizontal, WatchStyle.pageInset)
        }
        .watchPageTitle("Upcoming")
        .containerBackground(WatchStyle.background, for: .tabView)
    }
}
