# Limits Feature — Design Doc

## Overview

Add a "Limits" tab to ClaudeWidget showing 5-hour window and weekly usage limits with progress bars and countdown timers.

## Data Source

1. **OAuth token** from macOS Keychain (service: "Claude Code-credentials", account: "samfer")
2. **API request** to `https://api.anthropic.com/api/oauth/usage` — returns 5-hour window and weekly limit data
3. **Fallback**: show error state if API unavailable

## New Components

### UsageFetcher service
- Reads OAuth token from Keychain via Security framework
- GET request to usage API with Bearer token
- Parses response into UsageData model
- Rate-limited: max 1 request per 60 seconds
- ObservableObject with @Published properties

### LimitsView
- **5-Hour Window section:**
  - Progress bar (used / limit)
  - Countdown timer to window reset (updates every second)
  - Tokens used / remaining
- **Weekly Limit section:**
  - Progress bar (used / limit)
  - Reset date/time
  - Tokens used / remaining

### PopoverView changes
- Add `.limits` case to WidgetTab enum
- Add LimitsView tab

## Behavior

- Fetch usage data when popover opens (debounced to 60s)
- Countdown timer runs locally every second
- Show loading/error states gracefully
