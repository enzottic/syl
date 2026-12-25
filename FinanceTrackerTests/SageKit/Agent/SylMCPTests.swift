import Foundation
import SwiftData
import SwiftUI
import Testing
@testable import SageKit

@Suite("Syl MCP protocol & loopback server", .serialized)
struct SylMCPTests {
    private func jsonObject(from data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func rpcRequest(id: Any? = 1, method: String, params: [String: Any]? = nil) throws -> Data {
        var payload: [String: Any] = [
            "jsonrpc": "2.0",
            "method": method
        ]
        if let id { payload["id"] = id }
        if let params { payload["params"] = params }
        return try JSONSerialization.data(withJSONObject: payload)
    }

    @Test @MainActor
    func mcpHandlerFullLifecycleAndToolsWork() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let tag = ExpenseTag(name: "Dining", uiColor: .orange, emoji: "🍜")
        store.context.insert(tag)
        try store.save()

        var activities: [SylMCPActivityEvent] = []
        var mutationCount = 0
        var readOnly = false

        let handler = SylMCPHandler(
            expenseStore: store,
            configuration: SylMCPConfiguration(
                isReadOnly: { readOnly },
                currencyCodeProvider: { "USD" },
                smartTaggingModeProvider: { .none },
                onMutation: { mutationCount += 1 },
                onActivity: { activities.append($0) }
            )
        )

        // 1. initialize
        let initResponse = await handler.handle(requestData: try rpcRequest(
            id: 1,
            method: "initialize",
            params: ["protocolVersion": "2025-03-26"]
        ))
        guard case .json(let initData) = initResponse else {
            Issue.record("Expected JSON response for initialize")
            return
        }
        let initJSON = try jsonObject(from: initData)
        let initResult = try #require(initJSON["result"] as? [String: Any])
        #expect(initResult["protocolVersion"] as? String == "2025-03-26")

        // 2. notifications/initialized -> .accepted
        let notifResponse = await handler.handle(requestData: try rpcRequest(
            id: nil,
            method: "notifications/initialized"
        ))
        #expect(notifResponse == .accepted)

        // 3. tools/list
        let listResponse = await handler.handle(requestData: try rpcRequest(id: 2, method: "tools/list"))
        guard case .json(let listData) = listResponse else {
            Issue.record("Expected JSON response for tools/list")
            return
        }
        let tools = try #require(((try jsonObject(from: listData))["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        let toolNames = Set(tools.compactMap { $0["name"] as? String })
        #expect(toolNames == [
            "get_ledger_context",
            "add_expenses",
            "search_expenses",
            "get_budget_status",
            "get_upcoming_recurring",
            "update_expense",
            "delete_expense"
        ])

        // 4. add_expenses (batch with explicit UUID for idempotency)
        let ramenID = UUID()
        let coffeeID = UUID()
        let addResponse = await handler.handle(requestData: try rpcRequest(
            id: 3,
            method: "tools/call",
            params: [
                "name": "add_expenses",
                "arguments": [
                    "currency": "USD",
                    "expenses": [
                        [
                            "id": ramenID.uuidString,
                            "name": "Ippudo Ramen",
                            "amount": 22.5,
                            "category": "Wants",
                            "date": "2026-08-10",
                            "tags": ["Dining"]
                        ],
                        [
                            "id": coffeeID.uuidString,
                            "name": "Matcha",
                            "amount": 6.0,
                            "category": "Wants",
                            "date": "2026-08-11"
                        ]
                    ]
                ]
            ]
        ))
        guard case .json(let addData) = addResponse else {
            Issue.record("Expected JSON response for add_expenses")
            return
        }
        let addResult = try #require((try jsonObject(from: addData))["result"] as? [String: Any])
        #expect(addResult["isError"] as? Bool == false)
        #expect(mutationCount == 1)
        #expect(try store.fetchExpenses().count == 2)

        // 5. Idempotent retry skips both
        let retryResponse = await handler.handle(requestData: try rpcRequest(
            id: 4,
            method: "tools/call",
            params: [
                "name": "add_expenses",
                "arguments": [
                    "expenses": [
                        ["id": ramenID.uuidString, "name": "Ippudo Ramen", "amount": 22.5, "category": "Wants"]
                    ]
                ]
            ]
        ))
        guard case .json(let retryData) = retryResponse else { return }
        let retryStructured = try #require(((try jsonObject(from: retryData))["result"] as? [String: Any])?["structuredContent"] as? [String: Any])
        #expect((retryStructured["added"] as? [[String: Any]])?.isEmpty == true)
        #expect((retryStructured["skipped"] as? [[String: Any]])?.count == 1)

        // 6. update_expense
        let updateResponse = await handler.handle(requestData: try rpcRequest(
            id: 5,
            method: "tools/call",
            params: [
                "name": "update_expense",
                "arguments": [
                    "id": coffeeID.uuidString,
                    "amount": 6.75,
                    "note": "Oat milk"
                ]
            ]
        ))
        guard case .json(let updateData) = updateResponse else { return }
        let updateResult = try #require((try jsonObject(from: updateData))["result"] as? [String: Any])
        #expect(updateResult["isError"] as? Bool == false)
        let updated = try #require(try store.fetchExpenses(with: [coffeeID]).first)
        #expect(updated.amount == 6.75)
        #expect(updated.note == "Oat milk")

        // 7. delete_expense requires confirm: true
        let deletePreview = await handler.handle(requestData: try rpcRequest(
            id: 6,
            method: "tools/call",
            params: ["name": "delete_expense", "arguments": ["id": coffeeID.uuidString]]
        ))
        guard case .json(let previewData) = deletePreview else { return }
        let previewStructured = try #require(((try jsonObject(from: previewData))["result"] as? [String: Any])?["structuredContent"] as? [String: Any])
        #expect(previewStructured["requiresConfirmation"] as? Bool == true)
        #expect(try store.fetchExpenses().count == 2)

        let deleteConfirm = await handler.handle(requestData: try rpcRequest(
            id: 7,
            method: "tools/call",
            params: ["name": "delete_expense", "arguments": ["id": coffeeID.uuidString, "confirm": true]]
        ))
        guard case .json(let confirmData) = deleteConfirm else { return }
        let confirmStructured = try #require(((try jsonObject(from: confirmData))["result"] as? [String: Any])?["structuredContent"] as? [String: Any])
        #expect(confirmStructured["deleted"] as? Bool == true)
        #expect(try store.fetchExpenses().count == 1)

        // 8. Read-only mode blocks writes but allows dryRun and reads
        readOnly = true
        let blockedWrite = await handler.handle(requestData: try rpcRequest(
            id: 8,
            method: "tools/call",
            params: [
                "name": "add_expenses",
                "arguments": ["expenses": [["name": "Blocked", "amount": 10, "category": "Wants"]]]
            ]
        ))
        guard case .json(let blockedData) = blockedWrite else { return }
        let blockedResult = try #require((try jsonObject(from: blockedData))["result"] as? [String: Any])
        #expect(blockedResult["isError"] as? Bool == true)

        let allowedDryRun = await handler.handle(requestData: try rpcRequest(
            id: 9,
            method: "tools/call",
            params: [
                "name": "add_expenses",
                "arguments": [
                    "dryRun": true,
                    "expenses": [["name": "Preview Only", "amount": 10, "category": "Wants"]]
                ]
            ]
        ))
        guard case .json(let dryRunData) = allowedDryRun else { return }
        let dryRunResult = try #require((try jsonObject(from: dryRunData))["result"] as? [String: Any])
        #expect(dryRunResult["isError"] as? Bool == false)
        #expect(try store.fetchExpenses().count == 1)
        #expect(!activities.isEmpty)
    }

    @Test @MainActor
    func loopbackHTTPServerEnforcesAuthOriginHostPauseAndHandlesMCP() async throws {
        let container = try SageModelContainer.make(for: .test)
        let store = ExpenseStore(modelContainer: container)
        let handler = SylMCPHandler(
            expenseStore: store,
            configuration: SylMCPConfiguration(
                currencyCodeProvider: { "USD" },
                smartTaggingModeProvider: { .none }
            )
        )

        let token = SylMCPAuth.generateToken()
        #expect(token.count >= 40)

        let pausedState = LockedBox(false)
        let server = SylMCPHTTPServer(
            handler: handler,
            tokenProvider: { token },
            isPausedProvider: { pausedState.value },
            healthProvider: {
                SylMCPHealthSnapshot(
                    readOnly: false,
                    paused: pausedState.value,
                    cloudSyncStatus: "Local test",
                    currencyCode: "USD"
                )
            }
        )

        let port = try await server.start(port: 0)
        defer { server.stop() }
        #expect(port > 0)

        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }

        let baseURL = URL(string: "http://127.0.0.1:\(port)")!

        // Unauthenticated /health -> 401
        let (_, unauthResp) = try await session.data(from: baseURL.appending(path: "health"))
        #expect((unauthResp as? HTTPURLResponse)?.statusCode == 401)

        // Authenticated /health -> 200
        var healthReq = URLRequest(url: baseURL.appending(path: "health"))
        healthReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (healthData, healthResp) = try await session.data(for: healthReq)
        #expect((healthResp as? HTTPURLResponse)?.statusCode == 200)
        let health = try JSONDecoder().decode(SylMCPHealthSnapshot.self, from: healthData)
        #expect(health.status == "ok")
        #expect(health.currencyCode == "USD")

        // Browser Origin header -> 403
        var originReq = URLRequest(url: baseURL.appending(path: "mcp"))
        originReq.httpMethod = "POST"
        originReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        originReq.setValue("https://evil.example", forHTTPHeaderField: "Origin")
        originReq.httpBody = try rpcRequest(id: 1, method: "ping")
        let (_, originResp) = try await session.data(for: originReq)
        #expect((originResp as? HTTPURLResponse)?.statusCode == 403)

        // Spoofed Host header -> 403 (DNS rebinding guard)
        var hostReq = URLRequest(url: baseURL.appending(path: "mcp"))
        hostReq.httpMethod = "POST"
        hostReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        hostReq.setValue("attacker.evil:\(port)", forHTTPHeaderField: "Host")
        hostReq.httpBody = try rpcRequest(id: 1, method: "ping")
        let (_, hostResp) = try await session.data(for: hostReq)
        #expect((hostResp as? HTTPURLResponse)?.statusCode == 403)

        // Paused state -> 503 on /mcp
        pausedState.value = true
        var pausedReq = URLRequest(url: baseURL.appending(path: "mcp"))
        pausedReq.httpMethod = "POST"
        pausedReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        pausedReq.httpBody = try rpcRequest(id: 1, method: "ping")
        let (_, pausedResp) = try await session.data(for: pausedReq)
        #expect((pausedResp as? HTTPURLResponse)?.statusCode == 503)
        pausedState.value = false

        // Notification -> 202 Accepted
        var notifReq = URLRequest(url: baseURL.appending(path: "mcp"))
        notifReq.httpMethod = "POST"
        notifReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        notifReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        notifReq.httpBody = try rpcRequest(id: nil, method: "notifications/initialized")
        let (_, notifResp) = try await session.data(for: notifReq)
        #expect((notifResp as? HTTPURLResponse)?.statusCode == 202)

        // Live add_expenses over loopback HTTP persists to SwiftData
        var addReq = URLRequest(url: baseURL.appending(path: "mcp"))
        addReq.httpMethod = "POST"
        addReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        addReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        addReq.httpBody = try rpcRequest(
            id: 42,
            method: "tools/call",
            params: [
                "name": "add_expenses",
                "arguments": [
                    "expenses": [
                        ["name": "Live Espresso", "amount": 4.25, "category": "Wants", "date": "2026-08-12"]
                    ]
                ]
            ]
        )
        let (addData, addResp) = try await session.data(for: addReq)
        #expect((addResp as? HTTPURLResponse)?.statusCode == 200)
        let addJSON = try jsonObject(from: addData)
        #expect(addJSON["id"] as? Int == 42)
        let stored = try store.fetchExpenses()
        #expect(stored.count == 1)
        #expect(stored.first?.name == "Live Espresso")
        #expect(stored.first?.amount == 4.25)
    }

    // MARK: - Arguments and access

    @Test @MainActor
    func offersTheLatestVersionWhenTheRequestedOneIsUnknown() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let request = try rpcRequest(method: "initialize", params: ["protocolVersion": "2099-01-01"])
        guard case .json(let data) = await makeHandler(store).handle(requestData: request) else {
            Issue.record("Expected a JSON response")
            return
        }
        let result = try #require(try jsonObject(from: data)["result"] as? [String: Any])
        #expect(result["protocolVersion"] as? String == "2025-06-18")
    }

    @Test @MainActor
    func answersEachRequestInABatch() async throws {
        let handler = makeHandler(ExpenseStore(modelContainer: try SageModelContainer.make(for: .test)))
        let ping = #"{"jsonrpc":"2.0","id":1,"method":"ping"}"#
        let notification = #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#
        let mixed = await handler.handle(requestData: Data("[\(ping),\(notification),5]".utf8))
        guard case .json(let data) = mixed else {
            Issue.record("Expected a JSON response")
            return
        }
        let replies = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(replies.count == 2)
        #expect(replies.first?["id"] as? Int == 1)
        #expect((replies.last?["error"] as? [String: Any])?["code"] as? Int == -32600)
        #expect(await handler.handle(requestData: Data("[\(notification)]".utf8)) == .accepted)
    }

    @MainActor
    private func call(
        _ tool: String, _ arguments: [String: Any], on handler: SylMCPHandler
    ) async throws -> (isError: Bool, content: [String: Any]) {
        let request = try rpcRequest(method: "tools/call", params: ["name": tool, "arguments": arguments])
        guard case .json(let data) = await handler.handle(requestData: request) else { return (true, [:]) }
        let result = try #require(try jsonObject(from: data)["result"] as? [String: Any])
        return (try #require(result["isError"] as? Bool), result["structuredContent"] as? [String: Any] ?? [:])
    }

    @MainActor
    private func makeHandler(_ store: ExpenseStore) -> SylMCPHandler {
        SylMCPHandler(expenseStore: store, configuration: SylMCPConfiguration(
            currencyCodeProvider: { "USD" }, smartTaggingModeProvider: { .none }
        ))
    }

    @Test @MainActor
    func addExpensesIsNotIdempotentBecauseItemIDsAreOptional() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        guard case .json(let data) = await makeHandler(store).handle(requestData: try rpcRequest(method: "tools/list")) else {
            Issue.record("Expected a JSON response")
            return
        }
        let result = try #require(try jsonObject(from: data)["result"] as? [String: Any])
        let tools = try #require(result["tools"] as? [[String: Any]])
        let tool = try #require(tools.first { $0["name"] as? String == "add_expenses" })
        #expect((tool["annotations"] as? [String: Any])?["idempotentHint"] as? Bool == false)
    }

    @Test(arguments: [#""dryRun": "true""#, #""dryRun": 1"#, #""currency": 5"#, #""createMissingTags": "yes""#])
    @MainActor
    func mistypedAddArgumentsSaveNothing(argument: String) async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let json = "{\(argument), \"expenses\": [{\"name\": \"Coffee\", \"amount\": 4, \"category\": \"Wants\"}]}"
        #expect(try await call("add_expenses", jsonObject(from: Data(json.utf8)), on: makeHandler(store)).isError)
        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test @MainActor
    func mistypedItemAndSearchArgumentsAreRejected() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let handler = makeHandler(store)
        let item: [String: Any] = ["name": "Coffee", "amount": 4, "category": "Wants", "tags": "Dining"]
        #expect(try await call("add_expenses", ["expenses": [item]], on: handler).isError)
        #expect(try store.fetchExpenses().isEmpty)
        #expect(try await call("search_expenses", ["minimumAmount": "10"], on: handler).isError)
        #expect(try await call("search_expenses", ["tagNames": "Dining"], on: handler).isError)
        #expect(try await call("search_expenses", ["minimumAmount": NSNull(), "limit": 5], on: handler).isError == false)
    }

    @Test @MainActor
    func misspelledArgumentsAreRejectedInsteadOfIgnored() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let handler = makeHandler(store)
        let item: [String: Any] = ["name": "Coffee", "amount": 4, "category": "Wants"]
        #expect(try await call("add_expenses", ["dry_run": true, "expenses": [item]], on: handler).isError)
        let misspelledItem = item.merging(["notes": "Oat milk"]) { old, _ in old }
        #expect(try await call("add_expenses", ["expenses": [misspelledItem]], on: handler).isError)
        #expect(try store.fetchExpenses().isEmpty)
        #expect(try await call("search_expenses", ["query": "coffee"], on: handler).isError)
    }

    @Test @MainActor
    func nonObjectArgumentsAreAnInvalidParamsError() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let request = try rpcRequest(method: "tools/call", params: ["name": "search_expenses", "arguments": ["coffee"]])
        guard case .json(let data) = await makeHandler(store).handle(requestData: request) else {
            Issue.record("Expected a JSON response")
            return
        }
        #expect((try jsonObject(from: data)["error"] as? [String: Any])?["code"] as? Int == -32602)
    }

    @Test @MainActor
    func updateKeepsTagsUnlessGivenAList() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        let tag = ExpenseTag(name: "Dining", uiColor: .orange, emoji: "🍜")
        let expense = Expense(name: "Ramen", amount: 20, category: .wants, tag: tag)
        store.context.insert(expense)
        try store.save()
        let id = expense.id.uuidString
        let handler = makeHandler(store)

        let null = try await call("update_expense", ["id": id, "amount": 12, "tags": NSNull()], on: handler)
        #expect(!null.isError)
        #expect(null.content["amount"] as? Double == 12)
        #expect(null.content["tags"] as? [String] == ["Dining"])
        #expect(try await call("update_expense", ["id": id, "amount": 13, "tags": "Dining"], on: handler).isError)
        let cleared = try await call("update_expense", ["id": id, "tags": [String]()], on: handler)
        #expect(cleared.content["tags"] as? [String] == [])
    }

    @Test @MainActor
    func updateExpenseIsDestructiveBecauseItOverwritesFields() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        guard case .json(let data) = await makeHandler(store).handle(requestData: try rpcRequest(method: "tools/list")) else {
            Issue.record("Expected a JSON response")
            return
        }
        let result = try #require(try jsonObject(from: data)["result"] as? [String: Any])
        let tools = try #require(result["tools"] as? [[String: Any]])
        let tool = try #require(tools.first { $0["name"] as? String == "update_expense" })
        #expect((tool["annotations"] as? [String: Any])?["destructiveHint"] as? Bool == true)
    }

    @Test(arguments: ["access", "readOnly", "currency"])
    @MainActor
    func settingsChangedWhilePreparingABatchStopTheSave(setting: String) async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        var changed = false
        let handler = SylMCPHandler(expenseStore: store, configuration: SylMCPConfiguration(
            isAllowed: { !(changed && setting == "access") },
            isReadOnly: { changed && setting == "readOnly" },
            currencyCodeProvider: { changed && setting == "currency" ? "EUR" : "USD" },
            // Read after the first checks and before the batch is prepared.
            smartTaggingModeProvider: { changed = true; return .none }
        ))
        let item: [String: Any] = ["name": "Coffee", "amount": 4, "category": "Wants"]
        #expect(try await call("add_expenses", ["expenses": [item]], on: handler).isError)
        #expect(changed)
        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test @MainActor
    func cancellingACallBeforeItSavesKeepsTheLedgerUnchanged() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        var summaries: [String] = []
        let cancellation = try rpcRequest(id: nil, method: "notifications/cancelled", params: ["requestId": 7])
        var handler: SylMCPHandler?
        var cancelling: Task<Void, Never>?
        handler = SylMCPHandler(expenseStore: store, configuration: SylMCPConfiguration(
            currencyCodeProvider: { "USD" },
            smartTaggingModeProvider: {
                // Runs while the batch is being prepared, before anything is saved.
                cancelling = Task.immediate { _ = await handler?.handle(requestData: cancellation) }
                return .none
            },
            onActivity: { summaries.append($0.summary) }
        ))
        let item: [String: Any] = ["name": "Coffee", "amount": 4, "category": "Wants"]
        let request = try rpcRequest(id: 7, method: "tools/call", params: [
            "name": "add_expenses", "arguments": ["expenses": [item]]
        ])
        let response = await handler?.handle(requestData: request)
        await cancelling?.value
        #expect(response == .accepted)
        #expect(summaries == ["add_expenses was cancelled"])
        #expect(try store.fetchExpenses().isEmpty)
    }

    @Test @MainActor
    func upcomingCoversTheWholeWindow() async throws {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        store.context.insert(RecurringExpenseRule(
            name: "Coffee", amount: 5, note: "", category: .wants, frequency: .daily, startDate: .now
        ))
        try store.save()
        let content = try await call("get_upcoming_recurring", ["days": 365], on: makeHandler(store)).content
        let count = try #require(content["count"] as? Int)
        #expect((364...366).contains(count))
        #expect(content["total"] as? Double == Double(count) * 5)
    }

    @Test(arguments: [Calendar.Identifier.gregorian, .buddhist, .islamicUmmAlQura])
    @MainActor
    func budgetMonthsAreGregorianOnEveryDeviceCalendar(identifier: Calendar.Identifier) throws {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = .gmt
        let month = try #require(SylMCPHandler.parseYearMonth("2026-12", calendar: calendar))
        #expect(month == Date(timeIntervalSince1970: 1_797_292_800))
        #expect(SylMCPHandler.yearMonth(for: month, calendar: calendar) == "2026-12")
    }

    // MARK: - Listener lifecycle

    @MainActor
    private func makeServer(onHealth: @escaping @Sendable @MainActor () -> Void = {}) throws -> SylMCPHTTPServer {
        let store = ExpenseStore(modelContainer: try SageModelContainer.make(for: .test))
        return SylMCPHTTPServer(handler: makeHandler(store), tokenProvider: { "token" }, healthProvider: {
            onHealth()
            return SylMCPHealthSnapshot(readOnly: false, paused: false, cloudSyncStatus: "Local test", currencyCode: "USD")
        })
    }

    @Test @MainActor
    func fallsBackToAnotherPortWhenThePreferredOneIsTaken() async throws {
        let first = try makeServer()
        let taken = try await first.start(port: 0)
        defer { first.stop() }
        let second = try makeServer()
        defer { second.stop() }
        for _ in 0..<30 {
            await #expect(throws: (any Error).self) { try await second.start(port: taken) }
            let port = try await second.start(port: 0)
            try await Task.sleep(for: .milliseconds(5))
            #expect(second.boundPort == port)
        }
    }

    @Test @MainActor
    func releasingTheServerDuringARequestDoesNotCrash() async throws {
        for _ in 0..<20 {
            let box = LockedBox<SylMCPHTTPServer?>(nil)
            box.value = try makeServer { box.value = nil }
            let port = try #require(try await box.value?.start(port: 0))
            var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(port)/health")))
            request.setValue("Bearer token", forHTTPHeaderField: "Authorization")
            _ = try? await URLSession.shared.data(for: request)
            #expect(box.value == nil)
        }
    }
}

private final class LockedBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: Value

    init(_ value: Value) {
        self._value = value
    }

    var value: Value {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}
