import Darwin
import Foundation
import SylMCPProxyCore

@main
struct SylMCPCLI {
    static func main() async {
        let rawArgs = Array(CommandLine.arguments.dropFirst())
        let options: BridgeDiscoveryOptions
        do {
            options = try BridgeDiscoveryOptions.parse(arguments: rawArgs)
        } catch DiscoveryError.helpRequested {
            FileHandle.standardOutput.write(Data((DiscoveryError.helpRequested.localizedDescription + "\n").utf8))
            exit(0)
        } catch {
            writeStderr("syl-mcp: \(error.localizedDescription)\n")
            exit(2)
        }

        let discovery = BridgeDiscovery()
        let client = BridgeHTTPClient()
        let proxy = SylStdioProxy(discovery: discovery, options: options, client: client)

        if options.checkOnly {
            do {
                let config = try await proxy.ensureConnected()
                let healthData = try await client.checkHealth(config: config)
                FileHandle.standardOutput.write(healthData)
                FileHandle.standardOutput.write(Data("\n".utf8))
                exit(0)
            } catch {
                writeStderr("syl-mcp check failed: \(error.localizedDescription)\n")
                exit(1)
            }
        }

        // Warm up connection on startup (non-fatal if bridge isn't up yet; requests will report a clear JSON-RPC error).
        if (try? await proxy.ensureConnected()) == nil {
            writeStderr("syl-mcp: waiting for Syl (open it on this Mac).\n")
        }

        while let line = readLine(strippingNewline: true) {
            if let responseData = await proxy.handleLine(line) {
                FileHandle.standardOutput.write(responseData)
                FileHandle.standardOutput.write(Data("\n".utf8))
                fflush(stdout)
            }
        }
    }

    private static func writeStderr(_ text: String) {
        FileHandle.standardError.write(Data(text.utf8))
    }
}
