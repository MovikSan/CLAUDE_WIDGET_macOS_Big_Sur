import SwiftUI

enum TokensPeriod: String, CaseIterable {
    case today = "Today"
    case week = "7 Days"
    case month = "30 Days"
    case allTime = "All Time"
}

struct TokensView: View {
    @ObservedObject var parser: SessionParser
    let modelUsageAllTime: [String: ModelUsage] // fallback from stats-cache
    @State private var period: TokensPeriod = .allTime

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var currentData: [(String, SessionTokenUsage)] {
        let today = Self.dateFormatter.string(from: Date())
        let calendar = Calendar.current

        let usage: [String: SessionTokenUsage]
        switch period {
        case .today:
            usage = parser.aggregate(from: today, to: today)
        case .week:
            let weekAgo = Self.dateFormatter.string(from: calendar.date(byAdding: .day, value: -7, to: Date())!)
            usage = parser.aggregate(from: weekAgo, to: today)
        case .month:
            let monthAgo = Self.dateFormatter.string(from: calendar.date(byAdding: .day, value: -30, to: Date())!)
            usage = parser.aggregate(from: monthAgo, to: today)
        case .allTime:
            usage = parser.aggregateAllTime()
        }
        return usage.sorted { $0.value.outputTokens > $1.value.outputTokens }
    }

    private func costForSession(_ model: String, _ usage: SessionTokenUsage) -> Double {
        let mu = ModelUsage(
            inputTokens: usage.inputTokens,
            outputTokens: usage.outputTokens,
            cacheReadInputTokens: usage.cacheReadInputTokens,
            cacheCreationInputTokens: usage.cacheCreationInputTokens,
            webSearchRequests: 0,
            costUSD: 0
        )
        return CostCalculator.cost(for: model, usage: mu)
    }

    private var totalCost: Double {
        currentData.reduce(0) { $0 + costForSession($1.0, $1.1) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Tokens by Model")
                    .font(Font.title2.bold())
                Spacer()
            }

            // Period picker
            HStack(spacing: 4) {
                ForEach(TokensPeriod.allCases, id: \.self) { p in
                    Button(action: { period = p }) {
                        Text(p.rawValue)
                            .font(.caption)
                            .foregroundColor(period == p ? .white : .secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(period == p ? Color.orange : Color.gray.opacity(0.2))
                            .cornerRadius(4)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
            }

            if parser.isLoading && parser.modelUsageByDate.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("Parsing sessions...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .padding(.top, 20)
            } else if currentData.isEmpty {
                Text("No data for this period")
                    .foregroundColor(.secondary)
                    .padding(.top, 20)
            } else {
                ForEach(currentData, id: \.0) { model, usage in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(CostCalculator.modelDisplayName(model))
                                .font(.headline)
                            Spacer()
                            Text(CostCalculator.formatCost(costForSession(model, usage)))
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
                    Text(CostCalculator.formatCost(totalCost))
                        .font(Font.title3.bold())
                        .foregroundColor(.orange)
                }
            }
        }
        .padding()
        .onAppear {
            if parser.modelUsageByDate.isEmpty {
                parser.parseInBackground()
            }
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
                .font(.system(.callout, design: .monospaced))
        }
        .padding(.leading, 8)
    }
}
