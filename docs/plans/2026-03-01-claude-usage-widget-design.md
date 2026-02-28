# Claude Code Usage — macOS Menu Bar Widget

## Overview

Native macOS menu bar app (Swift + SwiftUI) that displays Claude Code usage statistics by reading `~/.claude/stats-cache.json`.

Target: Claude Max/Pro subscribers who want to monitor token consumption at a glance.

## Architecture

```
ClaudeWidget/
├── ClaudeWidgetApp.swift          # Entry point, NSStatusItem setup
├── Models/
│   └── StatsCache.swift           # Codable models for stats-cache.json
├── Services/
│   └── StatsReader.swift          # JSON parsing + FSEvents file watcher
├── Views/
│   ├── PopoverView.swift          # Main popover with tabs
│   ├── TodayView.swift            # Today's statistics
│   ├── TokensView.swift           # Tokens breakdown by model
│   └── ChartView.swift            # Usage chart by days
└── Utilities/
    └── CostCalculator.swift       # Cost estimation by model pricing
```

### How it works

- `NSStatusItem` in menu bar with SF Symbol icon + optional token count badge
- Click opens SwiftUI `NSPopover` (~400x500 px)
- `StatsReader` reads `~/.claude/stats-cache.json` on launch
- `DispatchSource.makeFileSystemObjectSource` watches for file changes (event-driven, no polling)
- Data refreshes automatically when Claude Code updates the file

### Minimum macOS version: 13.0 (Ventura)

Required for SwiftUI Charts.

## Data Source

Single file: `~/.claude/stats-cache.json` (v2 format)

Key fields:
- `dailyActivity[]` — date, messageCount, sessionCount, toolCallCount
- `dailyModelTokens[]` — date, tokensByModel (output tokens per model)
- `modelUsage{}` — per-model aggregate: inputTokens, outputTokens, cacheReadInputTokens, cacheCreationInputTokens
- `totalSessions`, `totalMessages`, `firstSessionDate`

## UI Design

### Menu Bar Icon

- SF Symbol `chart.bar.fill` (or custom Claude-style icon)
- Optional: short token count next to icon (e.g. "72K")

### Popover — 3 Tabs

#### Tab "Today"
- Sessions count
- Messages count
- Tool calls count
- Output tokens (sum across all models)
- Estimated cost (USD)

#### Tab "Tokens"
- Table by model: Opus 4.6, Sonnet 4.5, Opus 4.5
- Per model: input, output, cache read, cache creation tokens
- Estimated cost per model
- Period: all time (from `modelUsage`)

#### Tab "Chart"
- SwiftUI Charts `BarMark` — messages by day (last 14 or 30 days)
- Color-coded by model (from `dailyModelTokens`)
- Summary: total sessions, messages, first session date

### Cost Estimation (reference for Max subscribers)

| Model | Input | Output | Cache Read | Cache Creation |
|-------|-------|--------|------------|----------------|
| Opus 4.6 | $15/1M | $75/1M | $1.50/1M | $3.75/1M |
| Sonnet 4.5 | $3/1M | $15/1M | $0.30/1M | $0.75/1M |
| Opus 4.5 | $15/1M | $75/1M | $1.50/1M | $3.75/1M |

### Theming

- Auto light/dark following system appearance
- Accent color: orange (Claude branding)

## Behavior

- **Auto-launch**: Optional via `SMAppService.register()` (macOS 13+)
- **Data refresh**: Event-driven via FSEvents (no polling/timers)
- **Popover**: Opens on click, closes on click outside
- **Build**: Swift Package Manager, `swift build`, no Xcode project needed
- **Dependencies**: None external — Foundation, SwiftUI, Charts only

## Out of Scope (YAGNI)

- No preferences/settings window
- No notifications
- No session drill-down
- No data export
- No menubar-only mode without popover
