import SwiftUI

struct TokensView: View {
    let modelUsage: [String: ModelUsage]

    private var sortedModels: [(String, ModelUsage)] {
        modelUsage.sorted { $0.value.outputTokens > $1.value.outputTokens }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Tokens by Model")
                    .font(Font.title2.bold())

                ForEach(sortedModels, id: \.0) { model, usage in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(CostCalculator.modelDisplayName(model))
                                .font(.headline)
                            Spacer()
                            Text(CostCalculator.formatCost(CostCalculator.cost(for: model, usage: usage)))
                                .foregroundColor(.orange)
                                .fontWeight(.semibold)
                        }

                        TokenRow(label: "Input", value: usage.inputTokens)
                        TokenRow(label: "Output", value: usage.outputTokens)
                        TokenRow(label: "Cache Read", value: usage.cacheReadInputTokens)
                        TokenRow(label: "Cache Create", value: usage.cacheCreationInputTokens)

                        Divider()
                    }
                }

                HStack {
                    Text("Total Estimated Cost")
                        .font(.headline)
                    Spacer()
                    Text(CostCalculator.formatCost(CostCalculator.totalCost(modelUsage: modelUsage)))
                        .font(Font.title3.bold())
                        .foregroundColor(.orange)
                }
            }
            .padding()
        }
    }
}

struct TokenRow: View {
    let label: String
    let value: Int

    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
                .font(.callout)
            Spacer()
            Text(CostCalculator.formatTokens(value))
                .monospacedDigit()
                .font(.callout)
        }
        .padding(.leading, 8)
    }
}
