# Claude Code Usage Widget — Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build a native macOS menu bar app that shows Claude Code usage stats from `~/.claude/stats-cache.json`.

**Architecture:** NSStatusItem + NSPopover with SwiftUI views hosted via NSHostingView. AppKit app delegate manages lifecycle. Data layer reads JSON and watches file via DispatchSource. Custom bar chart drawn with SwiftUI shapes (no Charts framework).

**Tech Stack:** Swift 5.5, SwiftUI (macOS 11+), AppKit (NSStatusItem, NSPopover), SPM

**Adaptation note:** macOS 11.7 / Swift 5.5 — no SwiftUI Charts, no SMAppService, no `onChange(of:initial:)`. Charts drawn manually via SwiftUI Path/Shape. App uses Xcode project (SPM `type: .executable` lacks proper Info.plist / LSUIElement support for menu bar apps).

---

### Task 1: Project Scaffold + Xcode Project

**Files:**
- Create: `ClaudeWidget.xcodeproj` (via Xcode CLI)
- Create: `Sources/ClaudeWidget/AppDelegate.swift`
- Create: `Sources/ClaudeWidget/main.swift`
- Create: `Info.plist`

**Step 1: Create Xcode project structure manually**

Create directory structure:

```
Sources/ClaudeWidget/
  main.swift
  AppDelegate.swift
Info.plist
```

`Info.plist` must include `LSUIElement = true` (hides Dock icon, menu bar only app).

`main.swift`:
```swift
import Cocoa

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
```

`AppDelegate.swift`:
```swift
import Cocoa
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: "Claude Usage")
            button.action = #selector(togglePopover)
        }

        popover = NSPopover()
        popover.contentSize = NSSize(width: 400, height: 500)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: Text("Hello"))
    }

    @objc func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
}
```

**Step 2: Create Info.plist**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>ClaudeWidget</string>
    <key>CFBundleIdentifier</key>
    <string>com.samfer.claudewidget</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>11.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>ClaudeWidget</string>
</dict>
</plist>
```

**Step 3: Build and verify menu bar icon appears**

```bash
swiftc -o ClaudeWidget \
  -framework Cocoa -framework SwiftUI \
  -target x86_64-apple-macosx11.0 \
  Sources/ClaudeWidget/main.swift \
  Sources/ClaudeWidget/AppDelegate.swift

# Create .app bundle
mkdir -p build/ClaudeWidget.app/Contents/MacOS
cp ClaudeWidget build/ClaudeWidget.app/Contents/MacOS/
cp Info.plist build/ClaudeWidget.app/Contents/

# Run to verify
open build/ClaudeWidget.app
```

Expected: Icon appears in menu bar. Click shows popover with "Hello".

**Step 4: Commit**

```bash
git add -A
git commit -m "feat: scaffold menu bar app with NSStatusItem and popover"
```

---

### Task 2: Codable Models for stats-cache.json

**Files:**
- Create: `Sources/ClaudeWidget/Models/StatsCache.swift`

**Step 1: Write the StatsCache models**

```swift
import Foundation

struct StatsCache: Codable {
    let version: Int
    let lastComputedDate: String
    let dailyActivity: [DailyActivity]
    let dailyModelTokens: [DailyModelTokens]
    let modelUsage: [String: ModelUsage]
    let totalSessions: Int
    let totalMessages: Int
    let longestSession: LongestSession?
    let firstSessionDate: String?
    let hourCounts: [String: Int]?
}

struct DailyActivity: Codable {
    let date: String
    let messageCount: Int
    let sessionCount: Int
    let toolCallCount: Int
}

struct DailyModelTokens: Codable {
    let date: String
    let tokensByModel: [String: Int]
}

struct ModelUsage: Codable {
    let inputTokens: Int
    let outputTokens: Int
    let cacheReadInputTokens: Int
    let cacheCreationInputTokens: Int
    let webSearchRequests: Int
    let costUSD: Double
}

struct LongestSession: Codable {
    let sessionId: String
    let duration: Int
    let messageCount: Int
    let timestamp: String
}
```

**Step 2: Verify it compiles**

```bash
swiftc -parse \
  -framework Foundation \
  -target x86_64-apple-macosx11.0 \
  Sources/ClaudeWidget/Models/StatsCache.swift
```

Expected: No errors.

**Step 3: Commit**

```bash
git add Sources/ClaudeWidget/Models/StatsCache.swift
git commit -m "feat: add Codable models for stats-cache.json"
```

---

### Task 3: StatsReader Service (JSON parsing + file watcher)

**Files:**
- Create: `Sources/ClaudeWidget/Services/StatsReader.swift`

**Step 1: Write StatsReader**

```swift
import Foundation
import Combine

class StatsReader: ObservableObject {
    @Published var stats: StatsCache?
    @Published var error: String?

    private var fileDescriptor: Int32 = -1
    private var dispatchSource: DispatchSourceFileSystemObject?

    private let filePath: String

    init(filePath: String = NSString(string: "~/.claude/stats-cache.json").expandingTildeInPath) {
        self.filePath = filePath
        loadStats()
        startWatching()
    }

    deinit {
        stopWatching()
    }

    func loadStats() {
        guard let data = FileManager.default.contents(atPath: filePath) else {
            error = "File not found: \(filePath)"
            return
        }
        do {
            stats = try JSONDecoder().decode(StatsCache.self, from: data)
            error = nil
        } catch {
            self.error = "Parse error: \(error.localizedDescription)"
        }
    }

    private func startWatching() {
        fileDescriptor = open(filePath, O_EVTONLY)
        guard fileDescriptor >= 0 else { return }

        dispatchSource = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .rename],
            queue: .main
        )
        dispatchSource?.setEventHandler { [weak self] in
            self?.loadStats()
        }
        dispatchSource?.setCancelHandler { [weak self] in
            if let fd = self?.fileDescriptor, fd >= 0 {
                close(fd)
            }
        }
        dispatchSource?.resume()
    }

    private func stopWatching() {
        dispatchSource?.cancel()
        dispatchSource = nil
    }
}
```

**Step 2: Verify it compiles**

```bash
swiftc -parse \
  -framework Foundation -framework Combine \
  -target x86_64-apple-macosx11.0 \
  Sources/ClaudeWidget/Models/StatsCache.swift \
  Sources/ClaudeWidget/Services/StatsReader.swift
```

Expected: No errors.

**Step 3: Commit**

```bash
git add Sources/ClaudeWidget/Services/StatsReader.swift
git commit -m "feat: add StatsReader with JSON parsing and file watcher"
```

---

### Task 4: CostCalculator Utility

**Files:**
- Create: `Sources/ClaudeWidget/Utilities/CostCalculator.swift`

**Step 1: Write CostCalculator**

```swift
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

    static func modelDisplayName(_ model: String) -> String {
        switch model {
        case "claude-opus-4-6": return "Opus 4.6"
        case "claude-opus-4-5-20251101": return "Opus 4.5"
        case "claude-sonnet-4-5-20250929": return "Sonnet 4.5"
        default: return model
        }
    }
}
```

**Step 2: Verify it compiles**

```bash
swiftc -parse \
  -framework Foundation \
  -target x86_64-apple-macosx11.0 \
  Sources/ClaudeWidget/Models/StatsCache.swift \
  Sources/ClaudeWidget/Utilities/CostCalculator.swift
```

Expected: No errors.

**Step 3: Commit**

```bash
git add Sources/ClaudeWidget/Utilities/CostCalculator.swift
git commit -m "feat: add CostCalculator with model pricing and formatters"
```

---

### Task 5: TodayView

**Files:**
- Create: `Sources/ClaudeWidget/Views/TodayView.swift`

**Step 1: Write TodayView**

```swift
import SwiftUI

struct TodayView: View {
    let stats: StatsCache

    private var todayDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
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
                .font(.title2.bold())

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
                StatRow(label: "Total Messages", value: CostCalculator.formatTokens(stats.totalMessages))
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
                .monospacedDigit()
        }
    }
}
```

**Step 2: Build with all files to verify**

Compile incrementally (add TodayView to the build).

Expected: No errors.

**Step 3: Commit**

```bash
git add Sources/ClaudeWidget/Views/TodayView.swift
git commit -m "feat: add TodayView with daily stats and all-time summary"
```

---

### Task 6: TokensView

**Files:**
- Create: `Sources/ClaudeWidget/Views/TokensView.swift`

**Step 1: Write TokensView**

```swift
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
                    .font(.title2.bold())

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
                        .font(.title3.bold())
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
```

**Step 2: Verify compilation**

Expected: No errors.

**Step 3: Commit**

```bash
git add Sources/ClaudeWidget/Views/TokensView.swift
git commit -m "feat: add TokensView with per-model token breakdown and costs"
```

---

### Task 7: ChartView (Custom Bar Chart via SwiftUI Shapes)

**Files:**
- Create: `Sources/ClaudeWidget/Views/ChartView.swift`

**Step 1: Write ChartView**

Since SwiftUI Charts requires macOS 13+, we draw bars manually.

```swift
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
                .font(.title2.bold())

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
                                    height: max(4, CGFloat(day.messageCount) / CGFloat(maxMessages) * 150)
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
                StatRow(label: "Total Messages", value: CostCalculator.formatTokens(totalMessages))
                if let first = firstSessionDate {
                    StatRow(label: "First Session", value: String(first.prefix(10)))
                }
            }
        }
        .padding()
    }

    private func shortDate(_ dateStr: String) -> String {
        // "2026-02-22" -> "22"
        String(dateStr.suffix(2))
    }
}
```

**Step 2: Verify compilation**

Expected: No errors.

**Step 3: Commit**

```bash
git add Sources/ClaudeWidget/Views/ChartView.swift
git commit -m "feat: add ChartView with custom bar chart for daily usage"
```

---

### Task 8: PopoverView (Tab Container)

**Files:**
- Create: `Sources/ClaudeWidget/Views/PopoverView.swift`

**Step 1: Write PopoverView**

```swift
import SwiftUI

enum WidgetTab: String, CaseIterable {
    case today = "Today"
    case tokens = "Tokens"
    case chart = "Chart"
}

struct PopoverView: View {
    @ObservedObject var reader: StatsReader
    @State private var selectedTab: WidgetTab = .today

    var body: some View {
        VStack(spacing: 0) {
            // Tab bar
            HStack(spacing: 0) {
                ForEach(WidgetTab.allCases, id: \.self) { tab in
                    Button(action: { selectedTab = tab }) {
                        Text(tab.rawValue)
                            .font(.subheadline.weight(selectedTab == tab ? .semibold : .regular))
                            .foregroundColor(selectedTab == tab ? .orange : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .background(selectedTab == tab ? Color.orange.opacity(0.1) : Color.clear)
                    .cornerRadius(6)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            Divider()
                .padding(.top, 4)

            // Content
            if let stats = reader.stats {
                Group {
                    switch selectedTab {
                    case .today:
                        TodayView(stats: stats)
                    case .tokens:
                        TokensView(modelUsage: stats.modelUsage)
                    case .chart:
                        ChartView(
                            dailyActivity: stats.dailyActivity,
                            dailyModelTokens: stats.dailyModelTokens,
                            totalSessions: stats.totalSessions,
                            totalMessages: stats.totalMessages,
                            firstSessionDate: stats.firstSessionDate
                        )
                    }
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
        .frame(width: 400, height: 500)
    }
}
```

**Step 2: Verify compilation**

Expected: No errors.

**Step 3: Commit**

```bash
git add Sources/ClaudeWidget/Views/PopoverView.swift
git commit -m "feat: add PopoverView with tab navigation"
```

---

### Task 9: Wire Everything Together in AppDelegate

**Files:**
- Modify: `Sources/ClaudeWidget/AppDelegate.swift`

**Step 1: Update AppDelegate to use PopoverView and StatsReader**

Replace the placeholder `Text("Hello")` with real views:

```swift
import Cocoa
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private let statsReader = StatsReader()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: "Claude Usage")
            button.action = #selector(togglePopover)
        }

        let popoverView = PopoverView(reader: statsReader)
        popover = NSPopover()
        popover.contentSize = NSSize(width: 400, height: 500)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: popoverView)
    }

    @objc func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
```

**Step 2: Full build and test**

```bash
swiftc -o ClaudeWidget \
  -framework Cocoa -framework SwiftUI -framework Combine \
  -target x86_64-apple-macosx11.0 \
  Sources/ClaudeWidget/main.swift \
  Sources/ClaudeWidget/AppDelegate.swift \
  Sources/ClaudeWidget/Models/StatsCache.swift \
  Sources/ClaudeWidget/Services/StatsReader.swift \
  Sources/ClaudeWidget/Utilities/CostCalculator.swift \
  Sources/ClaudeWidget/Views/TodayView.swift \
  Sources/ClaudeWidget/Views/TokensView.swift \
  Sources/ClaudeWidget/Views/ChartView.swift \
  Sources/ClaudeWidget/Views/PopoverView.swift

mkdir -p build/ClaudeWidget.app/Contents/MacOS
cp ClaudeWidget build/ClaudeWidget.app/Contents/MacOS/
cp Info.plist build/ClaudeWidget.app/Contents/

open build/ClaudeWidget.app
```

Expected: App launches, icon in menu bar, click shows popover with real data from stats-cache.json, three tabs work.

**Step 3: Commit**

```bash
git add Sources/ClaudeWidget/AppDelegate.swift
git commit -m "feat: wire AppDelegate to PopoverView with live stats data"
```

---

### Task 10: Build Script + Final Polish

**Files:**
- Create: `build.sh`

**Step 1: Create build script**

```bash
#!/bin/bash
set -e

APP_NAME="ClaudeWidget"
BUILD_DIR="build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"

echo "Building $APP_NAME..."

swiftc -O -o "$APP_NAME" \
  -framework Cocoa -framework SwiftUI -framework Combine \
  -target x86_64-apple-macosx11.0 \
  Sources/ClaudeWidget/main.swift \
  Sources/ClaudeWidget/AppDelegate.swift \
  Sources/ClaudeWidget/Models/StatsCache.swift \
  Sources/ClaudeWidget/Services/StatsReader.swift \
  Sources/ClaudeWidget/Utilities/CostCalculator.swift \
  Sources/ClaudeWidget/Views/TodayView.swift \
  Sources/ClaudeWidget/Views/TokensView.swift \
  Sources/ClaudeWidget/Views/ChartView.swift \
  Sources/ClaudeWidget/Views/PopoverView.swift

mkdir -p "$APP_BUNDLE/Contents/MacOS"
cp "$APP_NAME" "$APP_BUNDLE/Contents/MacOS/"
cp Info.plist "$APP_BUNDLE/Contents/"
rm "$APP_NAME"

echo "Built: $APP_BUNDLE"
echo "Run:   open $APP_BUNDLE"
```

**Step 2: Make executable and test**

```bash
chmod +x build.sh
./build.sh
open build/ClaudeWidget.app
```

Expected: Clean build, app launches.

**Step 3: Commit**

```bash
git add build.sh
git commit -m "feat: add build script for .app bundle"
```

---

### Task 11: Add .gitignore and Final Cleanup

**Files:**
- Create: `.gitignore`

**Step 1: Create .gitignore**

```
build/
ClaudeWidget
.DS_Store
*.swp
```

**Step 2: Commit**

```bash
git add .gitignore
git commit -m "chore: add .gitignore"
```

---

## Task Summary

| Task | Description | Files |
|------|-------------|-------|
| 1 | Project scaffold + AppDelegate | main.swift, AppDelegate.swift, Info.plist |
| 2 | Codable models | StatsCache.swift |
| 3 | StatsReader (JSON + file watcher) | StatsReader.swift |
| 4 | CostCalculator | CostCalculator.swift |
| 5 | TodayView | TodayView.swift |
| 6 | TokensView | TokensView.swift |
| 7 | ChartView (custom bars) | ChartView.swift |
| 8 | PopoverView (tabs) | PopoverView.swift |
| 9 | Wire everything in AppDelegate | AppDelegate.swift (modify) |
| 10 | Build script | build.sh |
| 11 | .gitignore + cleanup | .gitignore |
