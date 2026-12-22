import SwiftUI

struct BudgetDialPage: View {
    let snapshot: WatchSnapshot
    let now: Date
    @Binding var focusedCategory: String?
    @AppStorage("dialShowsRemaining") private var showsRemaining = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var focused: WatchCategorySnapshot? {
        snapshot.categories.first { $0.id == focusedCategory }
    }

    private var spent: Double { focused?.totalSpent ?? snapshot.totalSpent }
    private var budget: Double { focused?.monthlyBudget ?? snapshot.monthlyBudget }
    private var status: BudgetStatus {
        focused?.status ?? BudgetStatus(spent: snapshot.totalSpent, budget: snapshot.monthlyBudget)
    }

    var body: some View {
        VStack(spacing: WatchStyle.isCompact ? 3 : 6) {
            Button { showsRemaining.toggle() } label: { reading }
                .buttonStyle(.plain)
                .disabled(!status.hasBudget)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(focused?.categoryName ?? "Monthly budget")
                .accessibilityValue(accessibilityValue)
                .accessibilityHint("Switch between spent and remaining", isEnabled: status.hasBudget)
            HStack(spacing: 5) {
                ForEach(snapshot.categories) { category in
                    categoryButton(category)
                }
            }
        }
        .padding(.bottom, WatchStyle.isCompact ? 5 : 10)
        .ignoresSafeArea(edges: .bottom)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: focusedCategory)
        .sensoryFeedback(.selection, trigger: focusedCategory)
        .sensoryFeedback(.selection, trigger: showsRemaining)
        .watchPageTitle(title)
        .containerBackground(for: .tabView) { WatchSky(tint: focused?.color.color ?? .accentColor) }
    }

    private var title: String {
        focused?.categoryName ?? snapshot.monthStart.formatted(snapshot.dateStyle().month(.wide))
    }

    private var reading: some View {
        let (label, amount) = displayedAmount
        return VStack(spacing: 0) {
            BudgetDial(categories: snapshot.categories, focused: focusedCategory, pace: snapshot.monthProgress(at: now))
                .overlay(alignment: .bottom) {
                    Text(label)
                        .font(WatchStyle.isCompact ? WatchStyle.axis : WatchStyle.detail)
                        .foregroundStyle(WatchStyle.secondary)
                        .padding(.bottom, WatchStyle.isCompact ? 0 : 4)
                }
            Text(snapshot.currency(amount, rounded: true))
                .font(.system(WatchStyle.isCompact ? .title3 : .title, design: .rounded, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(status.isOverBudget ? WatchStyle.warning : WatchStyle.label)
                .contentTransition(.numericText(value: amount))
            Text(status.hasBudget ? "of \(snapshot.currency(budget, rounded: true))" : status.compactSummary(currencyCode: snapshot.currencyCode))
                .font(WatchStyle.isCompact ? WatchStyle.axis : WatchStyle.detail)
                .foregroundStyle(WatchStyle.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .privacySensitive()
        .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: showsRemaining)
    }

    private var displayedAmount: (label: String, amount: Double) {
        let isSavings = focused?.isSavings == true
        if showsRemaining {
            switch status {
            case .underBudget(let remaining): return ("Left", remaining)
            case .overBudget(let amount): return ("Over", amount)
            case .belowTarget(let remaining): return ("To go", remaining)
            case .targetReached, .noBudget, .noTarget: break
            }
        }
        return (isSavings ? "Saved" : "Spent", spent)
    }

    private var accessibilityValue: String {
        var parts = ["\(snapshot.currency(spent, rounded: true)) \(focused?.isSavings == true ? "saved" : "spent")"]
        if status.hasBudget {
            parts.append("of \(snapshot.currency(budget, rounded: true))")
            if let pace = snapshot.monthProgress(at: now), focused?.isSavings != true,
               !status.isOverBudget, spent / budget > pace + 0.02 {
                parts.append("ahead of pace")
            }
        }
        parts.append(status.compactSummary(currencyCode: snapshot.currencyCode))
        return parts.joined(separator: ", ")
    }

    private func categoryButton(_ category: WatchCategorySnapshot) -> some View {
        let isFocused = focusedCategory == category.id
        let tint = category.tint
        let share = category.status.hasBudget
            ? (category.totalSpent / category.monthlyBudget).formatted(.percent.precision(.fractionLength(0)))
            : "–"
        return Button {
            focusedCategory = isFocused ? nil : category.id
        } label: {
            VStack(spacing: 0) {
                Image(systemName: category.symbolName)
                    .font(.system(size: 15, weight: .semibold))
                    .frame(height: 18)
                Text(share)
                    .font(WatchStyle.axis)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(isFocused ? .black : tint.mix(with: .white, by: 0.35))
            .padding(.horizontal, 4)
            .frame(maxWidth: WatchStyle.isCompact ? 46 : 56, minHeight: WatchStyle.isCompact ? 38 : 44)
            .background(isFocused ? tint : tint.opacity(0.18), in: .rect(cornerRadius: 15))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(category.categoryName)
        .accessibilityValue(category.status.hasBudget ? "\(share) used" : category.status.compactSummary(currencyCode: snapshot.currencyCode))
        .accessibilityAddTraits(isFocused ? .isSelected : [])
    }
}

private struct BudgetDial: View {
    let categories: [WatchCategorySnapshot]
    let focused: String?
    let pace: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let radius = min(proxy.size.width / 2, proxy.size.height) - 6
            let width = radius * 0.12
            let step = width * 1.6
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height - width / 2)
            ZStack {
                ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                    let progress = category.monthlyBudget > 0 ? category.totalSpent / category.monthlyBudget : 0
                    DialArc(progress: min(max(progress, 0), 1), center: center, radius: radius - CGFloat(index) * step,
                            width: width, tint: category.tint, showsKnob: focused == category.id)
                        .opacity(focused == nil || focused == category.id ? 1 : 0.28)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: progress)
                }
                if let pace {
                    paceMark(pace, center: center, radius: radius, step: step, width: width)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// Marks even-pace spending across the limits; a savings target has no pace.
    private func paceMark(_ pace: Double, center: CGPoint, radius: CGFloat, step: CGFloat, width: CGFloat) -> some View {
        let marked = categories.enumerated().filter {
            !$0.element.isSavings && $0.element.monthlyBudget > 0 && (focused == nil || focused == $0.element.id)
        }.map(\.offset)
        let angle = Angle.degrees(180 + 180 * pace).radians
        return Path { path in
            guard let outer = marked.first, let inner = marked.last else { return }
            for (index, distance) in [radius - CGFloat(outer) * step + width * 0.7,
                                      radius - CGFloat(inner) * step - width * 0.7].enumerated() {
                let point = CGPoint(x: center.x + distance * cos(angle), y: center.y + distance * sin(angle))
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
        .stroke(WatchStyle.label, style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }
}

@Animatable
private struct DialArc: View {
    var progress: Double
    @AnimatableIgnored var center: CGPoint
    @AnimatableIgnored var radius: CGFloat
    @AnimatableIgnored var width: CGFloat
    @AnimatableIgnored var tint: Color
    @AnimatableIgnored var showsKnob: Bool

    var body: some View {
        let stroke = StrokeStyle(lineWidth: width, lineCap: .round)
        let arc = Path { path in
            path.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        }
        let angle = Angle.degrees(180 + 180 * progress).radians
        ZStack {
            arc.stroke(tint.opacity(0.2), style: stroke)
            arc.trimmedPath(from: 0, to: progress).stroke(tint, style: stroke)
            if showsKnob {
                Circle()
                    .fill(tint)
                    .overlay { Circle().strokeBorder(.white.opacity(0.9), lineWidth: 2.5) }
                    .frame(width: width * 1.9, height: width * 1.9)
                    .padding(width * 0.5)
                    .background(tint.opacity(0.25), in: .circle)
                    .position(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            }
        }
    }
}
