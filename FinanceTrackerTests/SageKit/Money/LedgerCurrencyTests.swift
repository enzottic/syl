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
        defaults.set("EUR", forKey: LedgerCurrency.storageKey)
        #expect(LedgerCurrency.suggestedCode(locale: Locale(identifier: "en_US")) == "USD")
        #expect(LedgerCurrency.suggestedCode(locale: Locale(identifier: "ja_JP")) == "JPY")
        let reopenedDefaults = try #require(UserDefaults(suiteName: suite))
        #expect(LedgerCurrency.persistedCode(defaults: reopenedDefaults) == "EUR")
        reopenedDefaults.set(true, forKey: LedgerCurrency.storageKey + ".conflict")
        reopenedDefaults.set("JPY", forKey: LedgerCurrency.storageKey)
        #expect(LedgerCurrency.persistedCode(defaults: defaults) == "JPY")
    }

    @Test
    func resetRemovesSavedCurrencyAndLegacyConflictFlag() throws {
        let suite = "LedgerCurrencyTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("USD", forKey: LedgerCurrency.storageKey)
        defaults.set(true, forKey: LedgerCurrency.storageKey + ".conflict")
        LedgerCurrency.reset(defaults: defaults)
        #expect(LedgerCurrency.persistedCode(defaults: defaults) == nil)
        #expect(defaults.object(forKey: LedgerCurrency.storageKey + ".conflict") == nil)
        defaults.set("EUR", forKey: LedgerCurrency.storageKey)
        #expect(LedgerCurrency.persistedCode(defaults: defaults) == "EUR")
    }

    @Test(arguments: ["", "usd", "ZZZ", " USD "])
    func invalidSavedCurrencyIsIgnored(code: String) throws {
        let suite = "LedgerCurrencyTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(code, forKey: LedgerCurrency.storageKey)
        #expect(LedgerCurrency.persistedCode(defaults: defaults) == nil)
    }

    @Test
    func unavailableSharedStorageDoesNotFallBackToPrivateDefaults() {
        #expect(LedgerCurrency.persistedCode(defaults: nil) == nil)
    }
}
