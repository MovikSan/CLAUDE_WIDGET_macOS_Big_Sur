import SwiftUI

struct TodayView: View {
    let stats: StatsCache

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private var todayDate: String {
        Self.dateFormatter.string(from: Date())
    }

    private var todayActivity: DailyActivity? {
        stats.dailyActivity.first { $0.date == todayDate }
    }

    private var todayTokens: Int {
        stats.dailyModelTokens
            .first { $0.date == todayDate }?
            .tokensByModel.values.reduce(0, +) ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Today")
                .font(Font.title2.bold())

            if let activity = todayActivity {
                StatRow(label: "Sessions", value: "\(activity.sessionCount)")
                StatRow(label: "Messages", value: "\(activity.messageCount)")
                StatRow(label: "Tool Calls", value: "\(activity.toolCallCount)")
                StatRow(label: "Output Tokens", value: CostCalculator.formatTokens(todayTokens))
            } else {
                Text("No activity today")
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text("All Time")
                    .font(.headline)
                StatRow(label: "Total Sessions", value: "\(stats.totalSessions)")
                StatRow(label: "Total Messages", value: CostCalculator.formatCount(stats.totalMessages))
                StatRow(label: "Est. Cost", value: CostCalculator.formatCost(
                    CostCalculator.totalCost(modelUsage: stats.modelUsage)
                ))
            }
        }
        .padding()
    }
}

struct StatRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
                .font(.system(.body, design: .monospaced))
        }
    }
}
