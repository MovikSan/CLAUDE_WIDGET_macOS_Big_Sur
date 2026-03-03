import SwiftUI

enum WidgetTab: String, CaseIterable {
    case today = "Today"
    case tokens = "Tokens"
    case chart = "Chart"
    case limits = "Limits"
}

struct PopoverView: View {
    @ObservedObject var reader: StatsReader
    @ObservedObject var fetcher: UsageFetcher
    @ObservedObject var parser: SessionParser
    @State private var selectedTab: WidgetTab = .today

    var body: some View {
        VStack(spacing: 0) {
            // Tab bar
            HStack(spacing: 0) {
                ForEach(WidgetTab.allCases, id: \.self) { tab in
                    Button(action: { selectedTab = tab }) {
                        Text(tab.rawValue)
                            .font(Font.subheadline.weight(selectedTab == tab ? .semibold : .regular))
                            .foregroundColor(selectedTab == tab ? .orange : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .background(selectedTab == tab ? Color.orange.opacity(0.1) : Color.clear)
                    .cornerRadius(6)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            Divider()
                .padding(.top, 4)

            // Content
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if selectedTab == .limits {
                        LimitsView(fetcher: fetcher)
                    } else if let stats = reader.stats {
                        switch selectedTab {
                        case .today:
                            TodayView(stats: stats, parser: parser)
                        case .tokens:
                            TokensView(parser: parser, modelUsageAllTime: stats.modelUsage)
                        case .chart:
                            ChartView(
                                dailyActivity: stats.dailyActivity,
                                dailyModelTokens: stats.dailyModelTokens,
                                totalSessions: stats.totalSessions,
                                totalMessages: stats.totalMessages,
                                firstSessionDate: stats.firstSessionDate
                            )
                        case .limits:
                            EmptyView()
                        }
                    } else if let error = reader.error {
                        VStack {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.largeTitle)
                                .foregroundColor(.orange)
                            Text(error)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            Divider()
            HStack {
                Spacer()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(PlainButtonStyle())
                .foregroundColor(.secondary)
                .font(.caption)
                .padding(.trailing, 12)
                .padding(.bottom, 6)
            }
        }
        .frame(width: 400, height: 500)
    }
}
