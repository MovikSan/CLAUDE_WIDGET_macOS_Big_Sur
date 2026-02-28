#!/bin/bash
set -e

APP_NAME="ClaudeWidget"
BUILD_DIR="build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"

echo "Building $APP_NAME..."

swiftc -O -o "$APP_NAME" \
  -framework Cocoa -framework SwiftUI -framework Combine -framework Security \
  -target x86_64-apple-macosx11.0 \
  Sources/ClaudeWidget/main.swift \
  Sources/ClaudeWidget/AppDelegate.swift \
  Sources/ClaudeWidget/Models/StatsCache.swift \
  Sources/ClaudeWidget/Models/UsageData.swift \
  Sources/ClaudeWidget/Services/StatsReader.swift \
  Sources/ClaudeWidget/Services/UsageFetcher.swift \
  Sources/ClaudeWidget/Services/SessionParser.swift \
  Sources/ClaudeWidget/Utilities/CostCalculator.swift \
  Sources/ClaudeWidget/Views/TodayView.swift \
  Sources/ClaudeWidget/Views/TokensView.swift \
  Sources/ClaudeWidget/Views/ChartView.swift \
  Sources/ClaudeWidget/Views/LimitsView.swift \
  Sources/ClaudeWidget/Views/PopoverView.swift

mkdir -p "$APP_BUNDLE/Contents/MacOS"
cp "$APP_NAME" "$APP_BUNDLE/Contents/MacOS/"
cp Info.plist "$APP_BUNDLE/Contents/"
rm "$APP_NAME"

echo "Built: $APP_BUNDLE"
echo "Run:   open $APP_BUNDLE"
