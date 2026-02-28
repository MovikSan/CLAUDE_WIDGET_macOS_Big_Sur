import SwiftUI

struct LimitsView: View {
    @ObservedObject var fetcher: UsageFetcher
    @State private var now = Date()

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Usage Limits")
                .font(Font.title2.bold())

            if fetcher.isLoading && fetcher.usage == nil {
                Spacer()
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                Spacer()
            } else if let usage = fetcher.usage {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let fiveHour = usage.fiveHour {
                            UsageSection(
                                title: "5-Hour Window",
                                iconName: "clock",
                                utilization: fiveHour.utilization,
                                resetsAt: fiveHour.resetsAt,
                                now: now
                            )
                        }

                        if let sevenDay = usage.sevenDay {
                            UsageSection(
                                title: "Weekly (All Models)",
                                iconName: "calendar",
                                utilization: sevenDay.utilization,
                                resetsAt: sevenDay.resetsAt,
                                now: now
                            )
                        }

                        if let opus = usage.sevenDayOpus {
                            UsageSection(
                                title: "Weekly (Opus)",
                                iconName: "star",
                                utilization: opus.utilization,
                                resetsAt: opus.resetsAt,
                                now: now
                            )
                        }

                        if let sonnet = usage.sevenDaySonnet {
                            UsageSection(
                                title: "Weekly (Sonnet)",
                                iconName: "music.note",
                                utilization: sonnet.utilization,
                                resetsAt: sonnet.resetsAt,
                                now: now
                            )
                        }

                        // Refresh button
                        HStack {
                            Spacer()
                            Button(action: { fetcher.fetch() }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.clockwise")
                                    Text("Refresh")
                                }
                                .font(.caption)
                                .foregroundColor(.secondary)
                            }
                            .buttonStyle(PlainButtonStyle())
                            .disabled(fetcher.isLoading)
                            Spacer()
                        }
                    }
                }
            } else if let error = fetcher.error {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundColor(.orange)
                    Text(error)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .font(.callout)
                    Button("Retry") { fetcher.fetch() }
                        .buttonStyle(PlainButtonStyle())
                        .foregroundColor(.orange)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding()
        .onReceive(timer) { _ in
            now = Date()
        }
        .onAppear {
            fetcher.fetchIfNeeded()
        }
    }
}

struct UsageSection: View {
    let title: String
    let iconName: String
    let utilization: Double
    let resetsAt: String?
    let now: Date

    private var progressColor: Color {
        if utilization >= 90 { return .red }
        if utilization >= 70 { return .orange }
        return .green
    }

    private var timeRemaining: String? {
        guard let resetsAt = resetsAt else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let resetDate = formatter.date(from: resetsAt) else {
            // Try without fractional seconds
            let f2 = ISO8601DateFormatter()
            f2.formatOptions = [.withInternetDateTime]
            guard let resetDate2 = f2.date(from: resetsAt) else { return nil }
            return formatTimeInterval(resetDate2.timeIntervalSince(now))
        }
        return formatTimeInterval(resetDate.timeIntervalSince(now))
    }

    private func formatTimeInterval(_ interval: TimeInterval) -> String {
        if interval <= 0 { return "Resetting..." }
        let hours = Int(interval) / 3600
        let minutes = (Int(interval) % 3600) / 60
        let seconds = Int(interval) % 60
        if hours > 0 {
            return String(format: "%dh %02dm %02ds", hours, minutes, seconds)
        }
        return String(format: "%dm %02ds", minutes, seconds)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: iconName)
                    .foregroundColor(progressColor)
                Text(title)
                    .font(Font.headline)
                Spacer()
                Text(String(format: "%.0f%%", utilization))
                    .font(Font.title3.bold())
                    .foregroundColor(progressColor)
            }

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.2))
                        .frame(height: 8)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(progressColor)
                        .frame(width: max(0, geo.size.width * CGFloat(min(utilization, 100)) / 100), height: 8)
                }
            }
            .frame(height: 8)

            if let remaining = timeRemaining {
                HStack {
                    Image(systemName: "timer")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("Resets in: \(remaining)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Divider()
        }
    }
}
