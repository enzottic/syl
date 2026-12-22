import SageKit
import SwiftData
import SwiftUI

/// Shows a screen's month and opens the picker.
struct MonthPickerButton: View {
    @Binding var month: Date
    var allowsFutureMonths = true
    @State private var isPresented = false

    #if os(macOS)
    // By default, a Mac popover opens upward, past the top of the window.
    private let arrowEdge: Edge? = .bottom
    #else
    private let arrowEdge: Edge? = nil
    #endif

    var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: 8) {
                Text(month, format: .dateTime.month(.wide).year())
                Image(systemName: "chevron.down")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }
            .font(.headline)
            #if os(macOS)
            .padding(.horizontal, 10)
            #else
            .frame(minHeight: 44)
            #endif
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isPresented, arrowEdge: arrowEdge) {
            MonthPicker(month: month, allowsFutureMonths: allowsFutureMonths) { month = $0 }
        }
        .accessibilityHint("Choose month")
    }
}

/// A year of months, shaded by how much was spent in each.
struct MonthPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.relativeDateReference) private var referenceDate
    @State private var year: Date

    let selection: Date
    let allowsFutureMonths: Bool
    let onSelect: (Date) -> Void
    private let calendar = Calendar.current

    init(month: Date, allowsFutureMonths: Bool = true, onSelect: @escaping (Date) -> Void) {
        _year = State(initialValue: month)
        selection = month
        self.allowsFutureMonths = allowsFutureMonths
        self.onSelect = onSelect
    }

    var body: some View {
        VStack(spacing: DashboardCardStyle.spacing) {
            HStack {
                yearButton("Previous Year", systemImage: "chevron.backward", offset: -1)
                Text(year, format: .dateTime.year())
                    .font(DashboardCardStyle.title)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("month-picker-year")
                yearButton("Next Year", systemImage: "chevron.forward", offset: 1)
                    .disabled(!allowsFutureMonths && calendar.compare(year, to: referenceDate, toGranularity: .year) != .orderedAscending)
            }
            if let interval = calendar.dateInterval(of: .year, for: year) {
                MonthTiles(year: interval, selection: selection,
                           lastMonth: allowsFutureMonths ? .distantFuture : referenceDate, onSelect: select)
            }
            DashboardHeaderButton(title: "This Month") {
                select(calendar.dateInterval(of: .month, for: referenceDate)?.start ?? referenceDate)
            }
            .accessibilityIdentifier("month-picker-this-month")
        }
        .padding(DashboardCardStyle.inset)
        .frame(width: 340)
        .fontDesign(.rounded)
        .foregroundStyle(DashboardCardStyle.label)
        .presentationCompactAdaptation(.popover)
        // Dark cards behind the popover are the same color, which would hide its edges.
        .presentationBackground(Color.cardBackground.mix(with: .white, by: 0.07))
        .presentationCornerRadius(DashboardCardStyle.cornerRadius)
    }

    private func yearButton(_ title: LocalizedStringKey, systemImage: String, offset: Int) -> some View {
        Button {
            year = calendar.date(byAdding: .year, value: offset, to: year) ?? year
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(DashboardCardStyle.row)
                .foregroundStyle(DashboardCardStyle.secondary)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.vertical, -10)
    }

    private func select(_ month: Date) {
        onSelect(month)
        dismiss()
    }
}

private struct MonthTiles: View {
    @Environment(AppConfiguration.self) private var config
    @Environment(\.relativeDateReference) private var referenceDate
    @Query private var expenses: [Expense]

    let year: DateInterval
    let selection: Date
    let lastMonth: Date
    let onSelect: (Date) -> Void
    private let calendar = Calendar.current

    init(year: DateInterval, selection: Date, lastMonth: Date, onSelect: @escaping (Date) -> Void) {
        self.year = year
        self.selection = selection
        self.lastMonth = lastMonth
        self.onSelect = onSelect
        _expenses = Query(ExpenseFetchDescriptors.range(start: year.start, end: year.end))
    }

    private var months: [Date] {
        Array(sequence(first: year.start) { calendar.date(byAdding: .month, value: 1, to: $0) }
            .prefix { $0 < year.end })
    }

    var body: some View {
        let totals = Dictionary(grouping: expenses) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
            .mapValues { $0.reduce(0) { $0 + $1.amount } }
        let low = totals.values.min() ?? 0
        let range = (totals.values.max() ?? 0) - low
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 4), spacing: 6) {
            ForEach(months, id: \.self) { month in
                let total = totals[month]
                tile(month, total: total, shade: total.map { range > 0 ? ($0 - low) / range : 0.5 })
            }
        }
    }

    private func tile(_ month: Date, total: Double?, shade: Double?) -> some View {
        let isSelected = calendar.isDate(month, equalTo: selection, toGranularity: .month)
        let isCurrent = calendar.isDate(month, equalTo: referenceDate, toGranularity: .month)
        let shape = RoundedRectangle(cornerRadius: DashboardCardStyle.tileRadius)
        let code = config.ledgerCurrencyCode
        return Button { onSelect(month) } label: {
            VStack(spacing: 2) {
                Text(month, format: .dateTime.month(.abbreviated))
                    .font(DashboardCardStyle.row)
                Text(total?.tileAmount(code: code) ?? "–")
                    .font(DashboardCardStyle.axis)
            }
            .foregroundStyle(total == nil ? DashboardCardStyle.secondary : DashboardCardStyle.label)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(.sageTint.opacity(shade.map { 0.12 + 0.4 * $0 } ?? 0), in: shape)
            .overlay {
                if isSelected {
                    shape.strokeBorder(DashboardCardStyle.label, lineWidth: 2)
                } else if isCurrent {
                    shape.strokeBorder(.sageTint, lineWidth: 1.5)
                } else if total == nil {
                    shape.strokeBorder(.quaternary)
                }
            }
            .contentShape(shape)
            .opacity(month > lastMonth ? 0.4 : 1)
        }
        .buttonStyle(.plain)
        .disabled(month > lastMonth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(month.formatted(.dateTime.month(.wide).year()))
        .accessibilityValue(total.map { "\($0.currencyString(code: code)) spent" } ?? "No expenses")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("month-picker-month-\(calendar.component(.month, from: month))")
    }
}

#Preview {
    MonthPicker(month: .now) { _ in }
        .environmentInjection()
}
