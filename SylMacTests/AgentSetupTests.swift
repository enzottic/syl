import Foundation
import Testing

struct AgentSetupTests {
    @Test func commandSurvivesSpacesAndQuotesInThePath() {
        let command = AgentSetup.claudeCode.snippet(helperPath: "/Users/sam/Sam's Apps/Syl.app/Contents/Helpers/syl-mcp")
        #expect(command.contains(#"-- '/Users/sam/Sam'\''s Apps/Syl.app/Contents/Helpers/syl-mcp'"#))
    }

    @Test func otherAgentsGetValidJSON() throws {
        let path = "/Applications/Syl.app/Contents/Helpers/syl-mcp"
        let object = try JSONSerialization.jsonObject(with: Data(AgentSetup.json.snippet(helperPath: path).utf8)) as? [String: Any]
        let servers = try #require(object?["mcpServers"] as? [String: [String: Any]])
        #expect(servers["syl"]?["command"] as? String == path)
    }
}
