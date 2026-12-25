import Foundation
import SageKit
import SwiftData
import SwiftUI

nonisolated struct ExpenseBackup: Codable, Equatable, Sendable {
    var format: String
    var version: Int
    var currency: String
    var tags: [Tag]
    var expenses: [Record]
    var recurringRules: [Rule]

    init(currency: String, tags: [Tag], expenses: [Record], recurringRules: [Rule] = [], format: String = "sage.expense-backup", version: Int = 2) {
        self.format = format
        self.version = version
        self.currency = currency
        self.tags = tags
        self.expenses = expenses
        self.recurringRules = recurringRules
    }

    private enum CodingKeys: String, CodingKey { case format, version, currency, tags, expenses, recurringRules }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        format = try values.decode(String.self, forKey: .format)
        version = try values.decode(Int.self, forKey: .version)
        currency = try values.decode(String.self, forKey: .currency)
        tags = try values.decode([Tag].self, forKey: .tags)
        expenses = try values.decode([Record].self, forKey: .expenses)
        recurringRules = version == 1 ? [] : try values.decode([Rule].self, forKey: .recurringRules)
    }

    struct Rule: Codable, Equatable, Sendable {
        var id: String
        var name: String
        var amount: String
        var category: String
        var note: String
        var tagIDs: [String]
        var frequency: String
        var startDateSecondsSince2001: Double
        var endDateSecondsSince2001: Double?
        var lastGeneratedDateSecondsSince2001: Double?
        var recurrenceTimeZoneIdentifier: String?
        var recurrenceEffectiveDateSecondsSince2001: Double?

        private enum CodingKeys: String, CodingKey {
            case id, name, amount, category, note, tagIDs, frequency, startDateSecondsSince2001,
                 endDateSecondsSince2001, lastGeneratedDateSecondsSince2001, recurrenceTimeZoneIdentifier,
                 recurrenceEffectiveDateSecondsSince2001
        }

        func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(id, forKey: .id)
            try values.encode(name, forKey: .name)
            try values.encode(amount, forKey: .amount)
            try values.encode(category, forKey: .category)
            try values.encode(note, forKey: .note)
            try values.encode(tagIDs, forKey: .tagIDs)
            try values.encode(frequency, forKey: .frequency)
            try values.encode(startDateSecondsSince2001, forKey: .startDateSecondsSince2001)
            try values.encode(endDateSecondsSince2001, forKey: .endDateSecondsSince2001)
            try values.encode(lastGeneratedDateSecondsSince2001, forKey: .lastGeneratedDateSecondsSince2001)
            try values.encode(recurrenceTimeZoneIdentifier, forKey: .recurrenceTimeZoneIdentifier)
            try values.encode(recurrenceEffectiveDateSecondsSince2001, forKey: .recurrenceEffectiveDateSecondsSince2001)
        }
    }

    struct Tag: Codable, Equatable, Sendable {
        var id: String
        var name: String
        var appearance: Appearance?
        // Missing from files made before backups included them.
        var budget: Double?
        var isHiddenFromExpenseEntry: Bool?

        struct Appearance: Codable, Equatable, Sendable {
            var emoji: String
            var symbolName: String?
            // Extended sRGB RGBA preserves wide-gamut colors without clipping to 0...1.
            var light: [Double]
            var dark: [Double]

            @MainActor init(color: UIColor, emoji: String, symbolName: String?) throws {
                self.emoji = emoji
                self.symbolName = symbolName
                func components(_ scheme: ColorScheme) throws -> [Double] {
                    guard let converted = color.resolved(for: scheme).cgColor
                        .converted(to: CGColorSpace(name: CGColorSpace.extendedSRGB)!, intent: .defaultIntent, options: nil),
                          let values = converted.components, values.count == 4 else {
                        throw ExpenseBackupError.invalid("tag color cannot be exported.")
                    }
                    return values.map(Double.init)
                }
                light = try components(.light)
                dark = try components(.dark)
            }

            @MainActor var uiColor: UIColor {
                func color(_ components: [Double]) -> UIColor {
                    let color = CGColor(colorSpace: CGColorSpace(name: CGColorSpace.extendedSRGB)!, components: components.map { CGFloat($0) })!
                    #if os(macOS)
                    return NSColor(cgColor: color) ?? .systemGray
                    #else
                    return UIColor(cgColor: color)
                    #endif
                }
                let lightColor = color(light)
                let darkColor = color(dark)
                if light == dark { return lightColor }
                return .adaptive(light: lightColor, dark: darkColor)
            }
        }
    }

    struct Record: Codable, Equatable, Sendable {
        var id: String
        var name: String
        var dateSecondsSince2001: Double
        var amount: String
        var category: String
        var note: String
        var tagIDs: [String]
        var recurringExpenseID: String?
        var recurringOccurrenceKey: String?
        var userEditedAtSecondsSince2001: Double?

        private enum CodingKeys: String, CodingKey {
            case id, name, dateSecondsSince2001, amount, category, note, tagIDs, recurringExpenseID, recurringOccurrenceKey
            case userEditedAtSecondsSince2001
        }

        func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(id, forKey: .id)
            try values.encode(name, forKey: .name)
            try values.encode(dateSecondsSince2001, forKey: .dateSecondsSince2001)
            try values.encode(amount, forKey: .amount)
            try values.encode(category, forKey: .category)
            try values.encode(note, forKey: .note)
            try values.encode(tagIDs, forKey: .tagIDs)
            try values.encode(recurringExpenseID, forKey: .recurringExpenseID)
            try values.encode(recurringOccurrenceKey, forKey: .recurringOccurrenceKey)
            try values.encodeIfPresent(userEditedAtSecondsSince2001, forKey: .userEditedAtSecondsSince2001)
        }

        var date: Date { Date(timeIntervalSinceReferenceDate: dateSecondsSince2001) }
        var userEditedAt: Date? { userEditedAtSecondsSince2001.map(Date.init(timeIntervalSinceReferenceDate:)) }

        var effectiveOccurrenceKey: String? {
            guard let rawRule = recurringExpenseID, let rule = UUID(uuidString: rawRule) else { return nil }
            return recurringOccurrenceKey ?? RecurringExpenseOccurrence.safeKey(ruleID: rule, scheduledDate: date)
        }
    }
}

nonisolated extension ExpenseBackup.Rule {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        amount = try values.decode(String.self, forKey: .amount)
        category = try values.decode(String.self, forKey: .category)
        note = try values.decode(String.self, forKey: .note)
        tagIDs = try values.decode([String].self, forKey: .tagIDs)
        frequency = try values.decode(String.self, forKey: .frequency)
        startDateSecondsSince2001 = try values.decode(Double.self, forKey: .startDateSecondsSince2001)
        // A missing cursor or boundary must not silently restart an imported schedule.
        endDateSecondsSince2001 = try values.decode(Double?.self, forKey: .endDateSecondsSince2001)
        lastGeneratedDateSecondsSince2001 = try values.decode(Double?.self, forKey: .lastGeneratedDateSecondsSince2001)
        recurrenceTimeZoneIdentifier = try values.decode(String?.self, forKey: .recurrenceTimeZoneIdentifier)
        recurrenceEffectiveDateSecondsSince2001 = try values.decode(Double?.self, forKey: .recurrenceEffectiveDateSecondsSince2001)
    }
}

extension ExpenseBackup.Tag {
    @MainActor init(tag: ExpenseTag) throws {
        id = tag.id.uuidString.lowercased()
        name = tag.name
        appearance = try Appearance(color: tag.uiColor, emoji: tag.emoji, symbolName: tag.symbolName)
        budget = tag.budget
        isHiddenFromExpenseEntry = tag.isHiddenFromExpenseEntry
    }
}

nonisolated extension ExpenseBackup.Record {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        dateSecondsSince2001 = try values.decode(Double.self, forKey: .dateSecondsSince2001)
        amount = try values.decode(String.self, forKey: .amount)
        category = try values.decode(String.self, forKey: .category)
        note = try values.decode(String.self, forKey: .note)
        tagIDs = try values.decode([String].self, forKey: .tagIDs)
        // decode(Optional.self), rather than decodeIfPresent, requires the nullable keys.
        recurringExpenseID = try values.decode(String?.self, forKey: .recurringExpenseID)
        recurringOccurrenceKey = try values.decode(String?.self, forKey: .recurringOccurrenceKey)
        userEditedAtSecondsSince2001 = try values.decodeIfPresent(Double.self, forKey: .userEditedAtSecondsSince2001)
    }
}

nonisolated enum ExpenseBackupError: LocalizedError, Equatable {
    case invalid(String)
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .invalid(let detail): "Invalid expense backup: \(detail)"
        case .unsupportedVersion(let version): "Expense backup version \(version) is not supported. Update Syl before importing this file."
        }
    }
}

nonisolated enum ExpenseBackupCodec {
    static func decode(_ data: Data) throws -> ExpenseBackup {
        struct Header: Decodable { let format: String; let version: Int }
        let header = try JSONDecoder().decode(Header.self, from: data)
        guard header.format == "sage.expense-backup" else { throw ExpenseBackupError.invalid("unrecognized format.") }
        guard [1, 2].contains(header.version) else { throw ExpenseBackupError.unsupportedVersion(header.version) }
        let backup = try JSONDecoder().decode(ExpenseBackup.self, from: data)
        try validate(backup)
        try rejectRunawayRules(in: backup)
        return backup
    }

    static func encode(_ backup: ExpenseBackup) throws -> Data {
        try validate(backup)
        var canonical = backup
        canonical.tags = backup.tags.map { tag in
            var tag = tag
            tag.id = tag.id.lowercased()
            return tag
        }.sorted { $0.id < $1.id }
        canonical.expenses = backup.expenses.map { record in
            var record = record
            record.id = record.id.lowercased()
            record.tagIDs = record.tagIDs.map { $0.lowercased() }.sorted()
            record.recurringExpenseID = record.recurringExpenseID?.lowercased()
            record.amount = String(Double(record.amount)!)
            return record
        }.sorted { $0.id < $1.id }
        canonical.recurringRules = backup.recurringRules.map { rule in
            var rule = rule
            rule.id = rule.id.lowercased()
            rule.tagIDs = rule.tagIDs.map { $0.lowercased() }.sorted()
            rule.amount = String(Double(rule.amount)!)
            return rule
        }.sorted { $0.id < $1.id }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(canonical)
    }

    /// Recording overdue bills blocks the app, so a damaged start date could freeze it at every launch.
    private static func rejectRunawayRules(in backup: ExpenseBackup, now: Date = .now) throws {
        let maximumOverdueOccurrences = 10_000.0
        for rule in backup.recurringRules {
            let start = [rule.startDateSecondsSince2001, rule.lastGeneratedDateSecondsSince2001,
                         rule.recurrenceEffectiveDateSecondsSince2001].compactMap(\.self).max()!
            let end = min(rule.endDateSecondsSince2001 ?? .infinity, now.timeIntervalSinceReferenceDate)
            let days: Double = switch RecurrenceFrequency(rawValue: rule.frequency) {
            case .weekly: 7
            case .biweekly: 14
            case .monthly: 28
            default: 1
            }
            guard (end - start) / 86_400 / days <= maximumOverdueOccurrences else {
                throw ExpenseBackupError.invalid("recurring rule '\(rule.name)' (ID: \(rule.id)) starts too far in the past.")
            }
        }
    }

    static func validate(_ backup: ExpenseBackup) throws {
        guard backup.format == "sage.expense-backup" else { throw ExpenseBackupError.invalid("unrecognized format.") }
        guard [1, 2].contains(backup.version) else { throw ExpenseBackupError.unsupportedVersion(backup.version) }
        guard backup.version >= 2 || backup.recurringRules.isEmpty else {
            throw ExpenseBackupError.invalid("version 1 cannot contain recurring rules.")
        }
        guard LedgerCurrency.validatedCode(backup.currency) != nil else { throw ExpenseBackupError.invalid("unsupported currency.") }
        func uuid(_ value: String) throws -> UUID {
            guard let id = UUID(uuidString: value), id.uuidString.lowercased() == value.lowercased() else {
                throw ExpenseBackupError.invalid("invalid UUID '\(value)'.")
            }
            return id
        }
        var tags = Set<UUID>()
        for tag in backup.tags {
            guard try tags.insert(uuid(tag.id)).inserted else { throw ExpenseBackupError.invalid("duplicate tag ID.") }
            if let budget = tag.budget, !budget.isFinite || budget < 0 {
                throw ExpenseBackupError.invalid("tag '\(tag.name)' has an invalid budget.")
            }
            if let appearance = tag.appearance {
                for components in [appearance.light, appearance.dark] {
                    guard components.count == 4,
                          components.allSatisfy({ $0.isFinite && abs($0) <= Double(Float.greatestFiniteMagnitude) }),
                          (0...1).contains(components[3]) else {
                        throw ExpenseBackupError.invalid("invalid tag color components.")
                    }
                }
            }
        }
        var expenses = Set<UUID>()
        var occurrences = Set<String>()
        var referencedTags = Set<UUID>()
        for record in backup.expenses {
            guard try expenses.insert(uuid(record.id)).inserted else { throw ExpenseBackupError.invalid("duplicate expense ID.") }
            guard record.dateSecondsSince2001.isFinite, RecurringExpenseOccurrence.safeMilliseconds(record.date) != nil else {
                throw ExpenseBackupError.invalid("unsafe expense date.")
            }
            // Backups preserve saved zero-value records even though new entry rejects zero.
            guard let amount = Double(record.amount), amount.isFinite, abs(amount) <= MonetaryAmount.maximumMagnitude else {
                throw ExpenseBackupError.invalid("expense '\(record.name)' (ID: \(record.id)) has amount '\(record.amount)'. Amounts must be finite and no more than 1 billion in magnitude. No records were omitted or changed.")
            }
            guard ExpenseCategory(rawValue: record.category) != nil else { throw ExpenseBackupError.invalid("unknown category.") }
            var recordTags = Set<UUID>()
            for value in record.tagIDs {
                let id = try uuid(value)
                guard tags.contains(id), recordTags.insert(id).inserted else { throw ExpenseBackupError.invalid("missing or repeated tag reference.") }
            }
            referencedTags.formUnion(recordTags)
            if let rawRule = record.recurringExpenseID {
                let rule = try uuid(rawRule)
                if let key = record.recurringOccurrenceKey, !RecurringExpenseOccurrence.isValidKey(key, ruleID: rule) {
                    throw ExpenseBackupError.invalid("invalid recurrence identity.")
                }
                guard let key = record.effectiveOccurrenceKey, occurrences.insert(key).inserted else {
                    throw ExpenseBackupError.invalid("duplicate or unsafe occurrence identity.")
                }
            } else if record.recurringOccurrenceKey != nil {
                throw ExpenseBackupError.invalid("occurrence key requires a rule ID.")
            }
        }
        var rules = Set<UUID>()
        for rule in backup.recurringRules {
            guard try rules.insert(uuid(rule.id)).inserted else { throw ExpenseBackupError.invalid("duplicate recurring rule ID.") }
            guard let amount = Double(rule.amount), amount.isFinite, abs(amount) <= MonetaryAmount.maximumMagnitude else {
                throw ExpenseBackupError.invalid("recurring rule '\(rule.name)' (ID: \(rule.id)) has amount '\(rule.amount)'. Amounts must be finite and no more than 1 billion in magnitude. No records were omitted or changed.")
            }
            guard ExpenseCategory(rawValue: rule.category) != nil, RecurrenceFrequency(rawValue: rule.frequency) != nil else {
                throw ExpenseBackupError.invalid("unknown recurring category or frequency.")
            }
            for seconds in [rule.startDateSecondsSince2001, rule.endDateSecondsSince2001,
                            rule.lastGeneratedDateSecondsSince2001, rule.recurrenceEffectiveDateSecondsSince2001].compactMap({ $0 }) {
                guard seconds.isFinite, seconds >= Date.distantPast.timeIntervalSinceReferenceDate,
                      seconds <= Date.distantFuture.timeIntervalSinceReferenceDate else {
                    throw ExpenseBackupError.invalid("unsafe recurring rule date.")
                }
            }
            if let zone = rule.recurrenceTimeZoneIdentifier, TimeZone(identifier: zone) == nil {
                throw ExpenseBackupError.invalid("unknown recurring time zone.")
            }
            var ruleTags = Set<UUID>()
            for value in rule.tagIDs {
                let id = try uuid(value)
                guard tags.contains(id), ruleTags.insert(id).inserted else { throw ExpenseBackupError.invalid("missing or repeated recurring tag reference.") }
            }
            referencedTags.formUnion(ruleTags)
        }
        guard tags == referencedTags else { throw ExpenseBackupError.invalid("unused tag definitions.") }
    }

    /// Reads only saved data. Never saves, repairs, or examines the UI context.
    @MainActor static func snapshot(modelContainer: ModelContainer, currency: String) throws -> ExpenseBackup {
        let context = ModelContext(modelContainer)
        context.autosaveEnabled = false
        // Two devices can restore the same UUID before they sync. Export it only once.
        var expenseIDs = Set<UUID>()
        let expenses = latestCopies(of: try context.fetch(FetchDescriptor<Expense>()).filter { expenseIDs.insert($0.id).inserted })
        var tags: [UUID: ExpenseBackup.Tag] = [:]
        let records = try expenses.map { expense in
            let selected = uniqueByID((expense.tags?.isEmpty == false ? expense.tags : expense.tag.map { [$0] }) ?? [])
            for tag in selected where tags[tag.id] == nil {
                tags[tag.id] = try .init(tag: tag)
            }
            // Preserve moved, keyless legacy occurrences using the existing backup format.
            var occurrenceKey = expense.recurringOccurrenceKey
            if occurrenceKey == nil, let ruleID = expense.recurringExpenseId,
               let scheduledDate = expense.recurringScheduledDate, scheduledDate != expense.date {
                occurrenceKey = RecurringExpenseOccurrence.safeKey(ruleID: ruleID, scheduledDate: scheduledDate)
            }
            return ExpenseBackup.Record(
                id: expense.id.uuidString.lowercased(), name: expense.name,
                dateSecondsSince2001: expense.date.timeIntervalSinceReferenceDate, amount: String(expense.amount),
                category: expense.category.rawValue, note: expense.note, tagIDs: selected.map { $0.id.uuidString.lowercased() },
                recurringExpenseID: expense.recurringExpenseId?.uuidString.lowercased(), recurringOccurrenceKey: occurrenceKey,
                userEditedAtSecondsSince2001: expense.userEditedAt?.timeIntervalSinceReferenceDate
            )
        }
        var ruleIDs = Set<UUID>()
        let rules = try context.fetch(FetchDescriptor<RecurringExpenseRule>()).filter { ruleIDs.insert($0.id).inserted }.map { rule in
            let selected = uniqueByID((rule.tags?.isEmpty == false ? rule.tags : rule.tag.map { [$0] }) ?? [])
            for tag in selected where tags[tag.id] == nil {
                tags[tag.id] = try .init(tag: tag)
            }
            return ExpenseBackup.Rule(
                id: rule.id.uuidString.lowercased(), name: rule.name, amount: String(rule.amount),
                category: rule.category.rawValue, note: rule.note, tagIDs: selected.map { $0.id.uuidString.lowercased() },
                frequency: rule.frequency.rawValue, startDateSecondsSince2001: rule.startDate.timeIntervalSinceReferenceDate,
                endDateSecondsSince2001: rule.endDate?.timeIntervalSinceReferenceDate,
                lastGeneratedDateSecondsSince2001: rule.lastGeneratedDate?.timeIntervalSinceReferenceDate,
                recurrenceTimeZoneIdentifier: rule.recurrenceTimeZoneIdentifier,
                recurrenceEffectiveDateSecondsSince2001: rule.recurrenceEffectiveDate?.timeIntervalSinceReferenceDate
            )
        }
        let backup = ExpenseBackup(currency: currency, tags: Array(tags.values), expenses: records, recurringRules: rules)
        try validate(backup)
        return backup
    }

    /// Two devices can also record the same bill. Until repair merges the copies, export the one it would keep.
    private static func latestCopies(of expenses: [Expense]) -> [Expense] {
        var latest: [String: Expense] = [:]
        func key(_ expense: Expense) -> String? {
            guard let ruleID = expense.recurringExpenseId else { return nil }
            return expense.recurringOccurrenceKey
                ?? RecurringExpenseOccurrence.safeKey(ruleID: ruleID, scheduledDate: expense.recurringScheduledDate ?? expense.date)
        }
        for expense in expenses {
            guard let key = key(expense) else { continue }
            guard let other = latest[key] else {
                latest[key] = expense
                continue
            }
            let edited = expense.userEditedAt ?? .distantPast
            let otherEdited = other.userEditedAt ?? .distantPast
            if edited > otherEdited || (edited == otherEdited && expense.id.uuidString < other.id.uuidString) {
                latest[key] = expense
            }
        }
        return expenses.filter { expense in key(expense).map { latest[$0] === expense } ?? true }
    }

    private static func uniqueByID(_ tags: [ExpenseTag]) -> [ExpenseTag] {
        var seen = Set<UUID>()
        return tags.filter { seen.insert($0.id).inserted }
    }
}
