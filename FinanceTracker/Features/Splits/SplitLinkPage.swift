import SageKit
import SwiftUI

struct SplitLinkPage: View {
    let split: ExpenseSplit

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(.onSage)
                    .frame(width: 52, height: 52)
                    .background(.sage, in: .circle)
                    .accessibilityHidden(true)
                Text("Your share is saved")
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("split-saved-title")
                Text("Now send everyone the link so they can add theirs.")
                    .font(.subheadline)
                    .foregroundStyle(DashboardCardStyle.secondary)
            }

            summary

            Text("Anyone with the link can see these details. Syl doesn’t keep a copy of it, so share it before you close this.")
                .font(.footnote)
                .foregroundStyle(DashboardCardStyle.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var summary: some View {
        VStack(spacing: 12) {
            DashboardPair(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(split.name).font(.body.bold())
                    Text("\(split.day.date().formatted(.dateTime.month(.abbreviated).day())) · Split \(split.shares.count + 1) ways")
                        .font(.footnote)
                        .foregroundStyle(DashboardCardStyle.secondary)
                }
            } trailing: {
                Text(split.currencyString(split.total)).font(.body.bold().monospacedDigit())
            }
            .accessibilityElement(children: .combine)
            shareRow("You", split.payerShare)
            ForEach(split.shares) { shareRow($0.name, $0.amount) }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(.cardBackground, in: .rect(cornerRadius: DashboardCardStyle.cornerRadius))
    }

    @ViewBuilder private func shareRow(_ name: String, _ amount: Decimal) -> some View {
        Divider()
        DashboardPair {
            Text(name).font(.subheadline)
        } trailing: {
            Text(split.currencyString(amount)).font(DashboardCardStyle.amount)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The system share sheet doesn't report whether the link was sent, so nothing should claim it was.
struct SplitShareLink<Label: View>: View {
    let shared: SharedSplit
    @ViewBuilder var label: Label

    var body: some View {
        ShareLink(item: shared.link, preview: SharePreview(shared.split.name)) { label }
            .accessibilityIdentifier("share-split-link-button")
    }
}
