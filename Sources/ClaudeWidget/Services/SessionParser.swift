import Foundation

struct SessionTokenUsage {
    var inputTokens: Int = 0
    var outputTokens: Int = 0
    var cacheReadInputTokens: Int = 0
    var cacheCreationInputTokens: Int = 0
}

class SessionParser: ObservableObject {
    @Published var modelUsageByDate: [String: [String: SessionTokenUsage]] = [:] // [date: [model: usage]]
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
                self.modelUsageByDate = result
                self.isLoading = false
            }
        }
    }

    private func parseAllSessions() -> [String: [String: SessionTokenUsage]] {
        var result: [String: [String: SessionTokenUsage]] = [:]
        let projectsDir = (claudeDir as NSString).appendingPathComponent("projects")

        guard let projectDirs = try? FileManager.default.contentsOfDirectory(atPath: projectsDir) else {
            return result
        }

        for projectDir in projectDirs {
            let projectPath = (projectsDir as NSString).appendingPathComponent(projectDir)
            guard let files = try? FileManager.default.contentsOfDirectory(atPath: projectPath) else { continue }

            for file in files where file.hasSuffix(".jsonl") {
                let filePath = (projectPath as NSString).appendingPathComponent(file)
                parseJSONLFile(filePath, into: &result)
            }
        }

        return result
    }

    private func parseJSONLFile(_ path: String, into result: inout [String: [String: SessionTokenUsage]]) {
        guard let data = FileManager.default.contents(atPath: path),
              let content = String(data: data, encoding: .utf8) else { return }

        for line in content.components(separatedBy: "\n") {
            guard !line.isEmpty,
                  let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let type = json["type"] as? String, type == "assistant",
                  let timestamp = json["timestamp"] as? String,
                  let message = json["message"] as? [String: Any],
                  let model = message["model"] as? String,
                  let usage = message["usage"] as? [String: Any] else { continue }

            let date = String(timestamp.prefix(10)) // "2026-02-28"

            let input = usage["input_tokens"] as? Int ?? 0
            let output = usage["output_tokens"] as? Int ?? 0
            let cacheRead = usage["cache_read_input_tokens"] as? Int ?? 0
            let cacheCreate = usage["cache_creation_input_tokens"] as? Int ?? 0

            if result[date] == nil { result[date] = [:] }
            if result[date]![model] == nil { result[date]![model] = SessionTokenUsage() }

            result[date]![model]!.inputTokens += input
            result[date]![model]!.outputTokens += output
            result[date]![model]!.cacheReadInputTokens += cacheRead
            result[date]![model]!.cacheCreationInputTokens += cacheCreate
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
