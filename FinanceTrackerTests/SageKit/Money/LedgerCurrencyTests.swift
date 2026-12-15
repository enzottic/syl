import Foundation
import Testing
@testable import SageKit

@Suite("Persistent ledger currency")
struct LedgerCurrencyTests {
    @Test
    func editableCurrencyPersistsWithoutUsingLaterLocaleSuggestions() throws {
        let suite = "LedgerCurrencyTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(LedgerCurrency.persistedCode(defaults: defaults) == nil)
        try LedgerCurrency.setCode("EUR", defaults: defaults)
        #expect(LedgerCurrency.suggestedCode(locale: Locale(identifier: "en_US")) == "USD")
        #expect(LedgerCurrency.suggestedCode(locale: Locale(identifier: "ja_JP")) == "JPY")
        let reopenedDefaults = try #require(UserDefaults(suiteName: suite))
        #expect(LedgerCurrency.persistedCode(defaults: reopenedDefaults) == "EUR")
        reopenedDefaults.set(true, forKey: LedgerCurrency.storageKey + ".conflict")
        try LedgerCurrency.setCode("JPY", defaults: reopenedDefaults)
        #expect(LedgerCurrency.persistedCode(defaults: defaults) == "JPY")
    }

    @Test
    func resetRemovesSavedCurrencyAndLegacyConflictFlag() throws {
        let suite = "LedgerCurrencyTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try LedgerCurrency.setCode("USD", defaults: defaults)
        defaults.set(true, forKey: LedgerCurrency.storageKey + ".conflict")
        LedgerCurrency.reset(defaults: defaults)
        #expect(LedgerCurrency.persistedCode(defaults: defaults) == nil)
        #expect(defaults.object(forKey: LedgerCurrency.storageKey + ".conflict") == nil)
        try LedgerCurrency.setCode("EUR", defaults: defaults)
        #expect(LedgerCurrency.persistedCode(defaults: defaults) == "EUR")
    }

    @Test(arguments: ["", "usd", "ZZZ", " USD "])
    func invalidCurrencyIsNeitherReadNorSaved(code: String) throws {
        let suite = "LedgerCurrencyTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(code, forKey: LedgerCurrency.storageKey)
        #expect(LedgerCurrency.persistedCode(defaults: defaults) == nil)
        #expect(throws: LedgerCurrency.Error.invalidCode(code)) {
            try LedgerCurrency.setCode(code, defaults: defaults)
        }
        try LedgerCurrency.setCode("EUR", defaults: defaults)
        #expect(throws: LedgerCurrency.Error.invalidCode(code)) {
            try LedgerCurrency.setCode(code, defaults: defaults)
        }
        #expect(LedgerCurrency.persistedCode(defaults: defaults) == "EUR")
    }

    @Test
    func unavailableSharedStorageDoesNotFallBackToPrivateDefaults() {
        #expect(LedgerCurrency.persistedCode(defaults: nil) == nil)
        #expect(throws: LedgerCurrency.Error.storageUnavailable) {
            try LedgerCurrency.setCode("USD", defaults: nil)
        }
    }
}
