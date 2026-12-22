import AppKit
import SageKit
import SwiftUI

struct AgentAccessView: View {
    @Environment(AgentServer.self) private var server
    @Environment(AppRouter.self) private var router

    @State private var setup: AgentSetup = .claudeCode
    @State private var showReplaceTokenConfirmation = false

    var body: some View {
        @Bindable var server = server
        SageList {
            Section {
                Toggle(isOn: $server.isAllowed) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Allow Agents to Connect")
                        Label { Text(status.text) } icon: {
                            Image(systemName: "circle.fill")
                                .imageScale(.small)
                                .foregroundStyle(status.color)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                Toggle("Read Only", isOn: $server.isReadOnly)
                    .disabled(!server.isAllowed)
            } footer: {
                Text("Agents on this Mac can look up expenses and add, change or delete them while Syl is open. Read Only blocks changes but still allows previews.")
            }

            Section {
                if AgentSetup.isHelperPathTemporary {
                    Label("Move Syl to your Applications folder and reopen it before connecting an agent.", systemImage: "exclamationmark.triangle")
                }
                Picker("Agent", selection: $setup) {
                    ForEach(AgentSetup.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(setup.snippet())
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                HStack {
                    Button("Copy", systemImage: "doc.on.doc", action: copySnippet)
                        .disabled(AgentSetup.isHelperPathTemporary)
                    Spacer()
                    Button("Replace Access Token…") { showReplaceTokenConfirmation = true }
                }
                .buttonStyle(.bordered)
            } header: {
                Text("Connect an Agent")
            } footer: {
                Text("Everything agents need is included in Syl. If you move the app, connect your agents again.")
            }

            Section {
                if server.activity.isEmpty {
                    Text("Requests from agents will appear here.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(server.activity) { AgentActivityRow(event: $0) }
                    Button("Clear Activity", action: server.clearActivity)
                        .foregroundStyle(.sageTint)
                }
            } header: {
                Text("Recent Activity")
            }
        }
        .gradientBackground()
        .navigationTitle("Agents")
        .confirmationDialog("Replace the access token?", isPresented: $showReplaceTokenConfirmation) {
            Button("Replace Token", action: server.replaceToken)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Agents using syl-mcp pick up the new token automatically. Anything else using the current token loses access.")
        }
    }

    private var status: (text: String, color: Color) {
        switch server.state {
        case .stopped, .starting: ("Starting…", .yellow)
        case .failed(let message): (message, .red)
        case .running(let port):
            server.isAllowed ? ("Listening on this Mac only, port \(String(port))", .green) : ("Agents are blocked", .orange)
        }
    }

    private func copySnippet() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(setup.snippet(), forType: .string)
        router.showToast(SageToast(message: "Copied", kind: .success))
    }
}

private struct AgentActivityRow: View {
    let event: SylMCPActivityEvent

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: event.succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(event.succeeded ? .green : .red)
                .accessibilityLabel(event.succeeded ? "Succeeded" : "Failed")
            VStack(alignment: .leading, spacing: 2) {
                Text(event.toolName ?? event.method)
                    .font(.callout.weight(.semibold).monospaced())
                Text(event.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(event.timestamp, format: .dateTime.hour().minute().second())
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview {
    NavigationStack { AgentAccessView() }
        .environment(AgentServer())
        .environmentInjection()
}
