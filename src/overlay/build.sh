#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
if [[ "$(swiftc -version)" == *"Swift version 6.1."* && -d /Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk ]]; then
    sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk
fi
compiler=(swiftc -sdk "$sdk" -module-cache-path "$PWD/cache" -target arm64-apple-macosx13.0 -swift-version 5)
src=(Schedule.swift Board.swift Drawing.swift TaskStore.swift ClaudeStore.swift SessionWindows.swift DesktopStatus.swift ChatAccess.swift AccessGuide.swift Launcher.swift ReleaseCheck.swift Settings.swift SettingsView.swift FlowerCalendar.swift FlowerCalendarView.swift LiveSchedule.swift)
wechat=(WeixinAPI.swift WeixinPanel.swift WeixinAssistant.swift WeixinBot.swift)
case "$1" in
    test)
        "${compiler[@]}" TaskStore.swift ClaudeStore.swift SessionWindows.swift StoreTests/main.swift -o teststore
        ./teststore
        "${compiler[@]}" "${src[@]}" Tests/main.swift -o visualcheck
        ./visualcheck
        "${compiler[@]}" -parse-as-library Schedule.swift Drawing.swift "${wechat[@]}" WeixinTests/main.swift -o weixintest
        ./weixintest
        "${compiler[@]}" -parse-as-library -whole-module-optimization TaskStore.swift Schedule.swift ReleaseCheck.swift Settings.swift SettingsView.swift FlowerCalendar.swift FlowerCalendarView.swift LiveSchedule.swift SettingsTests/main.swift -o settingstest
        ./settingstest
        ;;
    icon)
        "${compiler[@]}" Drawing.swift Icon/main.swift -o icon-render
        ./icon-render
        iconutil -c icns Badge.iconset
        ;;
    app)
        app="build/花店弹幕机.app"
        mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
        [[ -e Badge.icns ]] || bash build.sh icon
        plutil -lint Info.plist
        cp Info.plist "$app/Contents/"
        cp Badge.icns Portrait.png "$app/Contents/Resources/"
        "${compiler[@]}" -O -whole-module-optimization -framework AppKit -lsqlite3 App.swift main.swift "${src[@]}" "${wechat[@]}" -o "$app/Contents/MacOS/NailvTasks"
        codesign --force --sign - --timestamp=none "$app"
        codesign --verify --deep --strict --verbose "$app"
        ;;
    *) echo 'bash build.sh [test|icon|app]'; exit 1 ;;
esac
