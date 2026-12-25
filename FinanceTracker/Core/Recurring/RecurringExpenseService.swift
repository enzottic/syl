import Foundation
import SageKit
import SwiftData

nonisolated struct RecurringExpenseMaintenanceResult: Equatable, Sendable {
    let generatedCount: Int
    let skippedCount: Int
    let repair: RecurringExpenseRepairResult

    init(
        generatedCount: Int = 0,
        skippedCount: Int = 0,
        repair: RecurringExpenseRepairResult = RecurringExpenseRepairResult()
    ) {
        self.generatedCount = generatedCount
        self.skippedCount = skippedCount
        self.repair = repair
    }
}

@MainActor
final class RecurringExpenseService {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func rule(for expense: Expense) throws -> RecurringExpenseRule? {
        guard let id = expense.recurringExpenseId else { return nil }
        var descriptor = FetchDescriptor<RecurringExpenseRule>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    /// Repair and generation share a transaction. Occurrence keys make retries safe even with a stale cursor.
    @discardableResult
    func generateAllExpenses(through date: Date, calendar: Calendar = .current) throws -> RecurringExpenseMaintenanceResult {
        do {
            let expenses = try modelContext.fetch(RecurringExpenseRepairService.recurringIdentityExpensesDescriptor())
            let repair = RecurringExpenseRepairService(modelContext: modelContext).repair(expenses: expenses)
            let rules = try modelContext.fetch(FetchDescriptor<RecurringExpenseRule>())
            var existingKeys = Set(expenses.compactMap(\.recurringOccurrenceKey))
            var generatedCount = 0
            var skippedCount = 0

            for rule in rules {
                let result = generateExpenses(
                    for: rule,
                    through: date,
                    calendar: calendar,
                    existingKeys: &existingKeys
                )
                generatedCount += result.generatedCount
                skippedCount += result.skippedCount
            }

            if modelContext.hasChanges {
                try modelContext.save()
            }
            return RecurringExpenseMaintenanceResult(
                generatedCount: generatedCount,
                skippedCount: skippedCount,
                repair: repair
            )
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    /// Records what a rule already owes before it changes or is deleted. The caller saves.
    func recordDueExpenses(for rule: RecurringExpenseRule, through date: Date = .now, calendar: Calendar = .current) throws {
        let ruleID = rule.id
        let expenses = try modelContext.fetch(FetchDescriptor<Expense>(predicate: #Predicate { $0.recurringExpenseId == ruleID }))
        var existingKeys = Set(expenses.compactMap {
            $0.recurringOccurrenceKey
                ?? RecurringExpenseOccurrence.safeKey(ruleID: ruleID, scheduledDate: $0.recurringScheduledDate ?? $0.date)
        })
        _ = generateExpenses(for: rule, through: date, calendar: calendar, existingKeys: &existingKeys)
    }

    private func generateExpenses(
        for rule: RecurringExpenseRule,
        through date: Date,
        calendar: Calendar,
        existingKeys: inout Set<String>
    ) -> (generatedCount: Int, skippedCount: Int) {
        let schedule = RecurringExpenseSchedule(rule: rule, legacyCalendar: calendar)
        let effectiveEnd = rule.endDate.map { min($0, date) } ?? date
        var nextDate = schedule.firstPendingOccurrence()
        var generatedCount = 0
        var skippedCount = 0

        while let generationDate = nextDate, generationDate <= effectiveEnd {
            let occurrenceKey = RecurringExpenseOccurrence.key(
                ruleID: rule.id,
                scheduledDate: generationDate
            )

            if existingKeys.insert(occurrenceKey).inserted {
                modelContext.insert(rule.expense(on: generationDate))
                generatedCount += 1
            } else {
                skippedCount += 1
            }

            rule.lastGeneratedDate = generationDate
            nextDate = schedule.nextOccurrence(after: generationDate)
        }

        return (generatedCount, skippedCount)
    }
}
