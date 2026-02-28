import Foundation

struct ModelPricing {
    let inputPerMillion: Double
    let outputPerMillion: Double
    let cacheReadPerMillion: Double
    let cacheCreationPerMillion: Double
}

enum CostCalculator {
    static let pricing: [String: ModelPricing] = [
        "claude-opus-4-6": ModelPricing(
            inputPerMillion: 15.0, outputPerMillion: 75.0,
            cacheReadPerMillion: 1.5, cacheCreationPerMillion: 3.75
        ),
        "claude-opus-4-5-20251101": ModelPricing(
            inputPerMillion: 15.0, outputPerMillion: 75.0,
            cacheReadPerMillion: 1.5, cacheCreationPerMillion: 3.75
        ),
        "claude-sonnet-4-5-20250929": ModelPricing(
            inputPerMillion: 3.0, outputPerMillion: 15.0,
            cacheReadPerMillion: 0.3, cacheCreationPerMillion: 0.75
        ),
    ]

    static func cost(for model: String, usage: ModelUsage) -> Double {
        guard let p = pricing[model] else { return 0 }
        return (Double(usage.inputTokens) * p.inputPerMillion
              + Double(usage.outputTokens) * p.outputPerMillion
              + Double(usage.cacheReadInputTokens) * p.cacheReadPerMillion
              + Double(usage.cacheCreationInputTokens) * p.cacheCreationPerMillion) / 1_000_000.0
    }

    static func totalCost(modelUsage: [String: ModelUsage]) -> Double {
        modelUsage.reduce(0) { $0 + cost(for: $1.key, usage: $1.value) }
    }

    static func formatCost(_ cost: Double) -> String {
        String(format: "$%.2f", cost)
    }

    static func formatTokens(_ count: Int) -> String {
        if count >= 1_000_000_000 {
            return String(format: "%.1fB", Double(count) / 1_000_000_000)
        } else if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000)
        } else if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000)
        }
        return "\(count)"
    }

    static func formatCount(_ count: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: count)) ?? "\(count)"
    }

    static func modelDisplayName(_ model: String) -> String {
        switch model {
        case "claude-opus-4-6": return "Opus 4.6"
        case "claude-opus-4-5-20251101": return "Opus 4.5"
        case "claude-sonnet-4-5-20250929": return "Sonnet 4.5"
        default: return model
        }
    }
}
