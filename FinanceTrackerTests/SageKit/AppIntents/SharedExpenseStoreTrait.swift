import Testing

/// Assigning an intent's `expenseStore` replaces the dependency for the whole process, so tests that do it take turns.
struct SharedExpenseStoreTrait: SuiteTrait, TestTrait, TestScoping {
    private static let turn = Turn()
    var isRecursive: Bool { true }

    func provideScope(
        for test: Test, testCase: Test.Case?, performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
        await Self.turn.take()
        do {
            try await function()
            await Self.turn.pass()
        } catch {
            await Self.turn.pass()
            throw error
        }
    }

    private actor Turn {
        private var isTaken = false
        private var waiting: [CheckedContinuation<Void, Never>] = []

        func take() async {
            guard isTaken else {
                isTaken = true
                return
            }
            await withCheckedContinuation { waiting.append($0) }
        }

        func pass() {
            if waiting.isEmpty { isTaken = false } else { waiting.removeFirst().resume() }
        }
    }
}

extension Trait where Self == SharedExpenseStoreTrait {
    static var sharedExpenseStore: Self { Self() }
}
