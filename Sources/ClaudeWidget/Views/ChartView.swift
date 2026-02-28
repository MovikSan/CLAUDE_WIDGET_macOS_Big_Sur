import SwiftUI

struct ChartView: View {
    let dailyActivity: [DailyActivity]
    let dailyModelTokens: [DailyModelTokens]
    let totalSessions: Int
    let totalMessages: Int
    let firstSessionDate: String?

    private var last14Days: [DailyActivity] {
        Array(dailyActivity.suffix(14))
    }

    private var maxMessages: Int {
        last14Days.map(\.messageCount).max() ?? 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Usage (Last 14 Days)")
                .font(Font.title2.bold())

            if last14Days.isEmpty {
                Text("No data available")
                    .foregroundColor(.secondary)
            } else {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(last14Days, id: \.date) { day in
                        VStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Color.orange)
                                .frame(
                                    width: 18,
                                    height: day.messageCount > 0 ? max(4, CGFloat(day.messageCount) / CGFloat(maxMessages) * 150) : 0
                                )
                            Text(shortDate(day.date))
                                .font(.system(size: 7))
                                .foregroundColor(.secondary)
                                .rotationEffect(.degrees(-45))
                                .frame(width: 18, height: 20)
                        }
                    }
                }
                .frame(height: 190)
                .padding(.vertical, 4)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text("Summary")
                    .font(.headline)
                StatRow(label: "Total Sessions", value: "\(totalSessions)")
                StatRow(label: "Total Messages", value: CostCalculator.formatCount(totalMessages))
                if let first = firstSessionDate {
                    StatRow(label: "First Session", value: String(first.prefix(10)))
                }
            }
        }
        .padding()
    }

    private func shortDate(_ dateStr: String) -> String {
        String(dateStr.suffix(2))
    }
}
