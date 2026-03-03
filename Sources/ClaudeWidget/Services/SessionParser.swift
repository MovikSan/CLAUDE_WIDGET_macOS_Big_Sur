import Foundation

struct SessionTokenUsage {
    var inputTokens: Int = 0
    var outputTokens: Int = 0
    var cacheReadInputTokens: Int = 0
    var cacheCreationInputTokens: Int = 0
}

struct DailySessionStats {
    var sessionIds: Set<String> = []
    var messageCount: Int = 0
    var toolCallCount: Int = 0

    var sessionCount: Int { sessionIds.count }
}

class SessionParser: ObservableObject {
    @Published var modelUsageByDate: [String: [String: SessionTokenUsage]] = [:] // [date: [model: usage]]
    @Published var dailyStats: [String: DailySessionStats] = [:] // [date: stats]
    @Published var isLoading: Bool = false

    private let claudeDir: String

    init(claudeDir: String = NSString(string: "~/.claude").expandingTildeInPath) {
        self.claudeDir = claudeDir
    }

    func parseInBackground() {
        guard !isLoading else { return }
        isLoading = true

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let result = self.parseAllSessions()
            DispatchQueue.main.async {
                self.modelUsageByDate = result.tokens
                self.dailyStats = result.stats
                self.isLoading = false
            }
        }
    }

    private func parseAllSessions() -> (tokens: [String: [String: SessionTokenUsage]], stats: [String: DailySessionStats]) {
        var tokens: [String: [String: SessionTokenUsage]] = [:]
        var stats: [String: DailySessionStats] = [:]
        let projectsDir = (claudeDir as NSString).appendingPathComponent("projects")

        guard let projectDirs = try? FileManager.default.contentsOfDirectory(atPath: projectsDir) else {
            return (tokens, stats)
        }

        for projectDir in projectDirs {
            let projectPath = (projectsDir as NSString).appendingPathComponent(projectDir)
            guard let files = try? FileManager.default.contentsOfDirectory(atPath: projectPath) else { continue }

            for file in files where file.hasSuffix(".jsonl") {
                let filePath = (projectPath as NSString).appendingPathComponent(file)
                parseJSONLFile(filePath, tokens: &tokens, stats: &stats)
            }
        }

        return (tokens, stats)
    }

    private func parseJSONLFile(_ path: String, tokens: inout [String: [String: SessionTokenUsage]], stats: inout [String: DailySessionStats]) {
        guard let data = FileManager.default.contents(atPath: path),
              let content = String(data: data, encoding: .utf8) else { return }

        for line in content.components(separatedBy: "\n") {
            guard !line.isEmpty,
                  let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let type = json["type"] as? String,
                  let timestamp = json["timestamp"] as? String else { continue }

            let date = String(timestamp.prefix(10))

            if type == "user" {
                if stats[date] == nil { stats[date] = DailySessionStats() }
                stats[date]!.messageCount += 1
                if let sessionId = json["sessionId"] as? String {
                    stats[date]!.sessionIds.insert(sessionId)
                }
            } else if type == "assistant" {
                guard let message = json["message"] as? [String: Any],
                      let model = message["model"] as? String else { continue }

                // Token usage
                if let usage = message["usage"] as? [String: Any] {
                    let input = usage["input_tokens"] as? Int ?? 0
                    let output = usage["output_tokens"] as? Int ?? 0
                    let cacheRead = usage["cache_read_input_tokens"] as? Int ?? 0
                    let cacheCreate = usage["cache_creation_input_tokens"] as? Int ?? 0

                    if tokens[date] == nil { tokens[date] = [:] }
                    if tokens[date]![model] == nil { tokens[date]![model] = SessionTokenUsage() }

                    tokens[date]![model]!.inputTokens += input
                    tokens[date]![model]!.outputTokens += output
                    tokens[date]![model]!.cacheReadInputTokens += cacheRead
                    tokens[date]![model]!.cacheCreationInputTokens += cacheCreate
                }

                // Tool call count
                if let content = message["content"] as? [[String: Any]] {
                    let toolCalls = content.filter { ($0["type"] as? String) == "tool_use" }.count
                    if toolCalls > 0 {
                        if stats[date] == nil { stats[date] = DailySessionStats() }
                        stats[date]!.toolCallCount += toolCalls
                    }
                }

                // Track sessionId from assistant messages too
                if let sessionId = json["sessionId"] as? String {
                    if stats[date] == nil { stats[date] = DailySessionStats() }
                    stats[date]!.sessionIds.insert(sessionId)
                }
            }
        }
    }

    // Aggregate for a date range
    func aggregate(from startDate: String, to endDate: String) -> [String: SessionTokenUsage] {
        var result: [String: SessionTokenUsage] = [:]
        for (date, models) in modelUsageByDate {
            guard date >= startDate && date <= endDate else { continue }
            for (model, usage) in models {
                if result[model] == nil { result[model] = SessionTokenUsage() }
                result[model]!.inputTokens += usage.inputTokens
                result[model]!.outputTokens += usage.outputTokens
                result[model]!.cacheReadInputTokens += usage.cacheReadInputTokens
                result[model]!.cacheCreationInputTokens += usage.cacheCreationInputTokens
            }
        }
        return result
    }

    func aggregateAllTime() -> [String: SessionTokenUsage] {
        var result: [String: SessionTokenUsage] = [:]
        for (_, models) in modelUsageByDate {
            for (model, usage) in models {
                if result[model] == nil { result[model] = SessionTokenUsage() }
                result[model]!.inputTokens += usage.inputTokens
                result[model]!.outputTokens += usage.outputTokens
                result[model]!.cacheReadInputTokens += usage.cacheReadInputTokens
                result[model]!.cacheCreationInputTokens += usage.cacheCreationInputTokens
            }
        }
        return result
    }
}
