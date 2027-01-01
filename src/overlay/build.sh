#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
if [[ "$(swiftc -version)" == *"Swift version 6.1."* && -d /Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk ]]; then
    sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX15.5.sdk
fi
compiler=(swiftc -sdk "$sdk" -module-cache-path "$PWD/cache" -target arm64-apple-macosx13.0 -swift-version 5)
dialogue=(ButlerLanguage.swift ButlerLife.swift WeatherQuestion.swift WeatherLocation.swift FlowerWeather.swift ButlerTime.swift ButlerFollowUp.swift NailvButler.swift FlowerAI.swift FlowerMemory.swift FlowerPersona.swift FlowerRecall.swift FlowerPlanner.swift)
butler=(ButlerVoice.swift ButlerShortcut.swift "${dialogue[@]}" ButlerView.swift FlowerWeatherView.swift FlowerAIView.swift FlowerPlanningView.swift FlowerMemoryView.swift)
src=(Schedule.swift Board.swift Drawing.swift TaskStore.swift ClaudeStore.swift SessionWindows.swift DesktopStatus.swift ChatAccess.swift AccessGuide.swift Launcher.swift ReleaseCheck.swift Settings.swift SettingsView.swift GardenSettingsView.swift WelcomeTour.swift GardenBriefView.swift FlowerEditing.swift FlowerCalendar.swift FlowerRepeat.swift GardenTodos.swift GardenDesk.swift GardenArchive.swift FlowerCalendarView.swift LiveSchedule.swift)
wechat=(WeixinAPI.swift WeixinPanel.swift WeixinAssistant.swift WeixinButler.swift WeixinBot.swift)
case "$1" in
    test)
        "${compiler[@]}" -parse-as-library Schedule.swift FlowerCalendar.swift FlowerRepeat.swift GardenTodos.swift GardenDesk.swift GardenArchive.swift LiveSchedule.swift "${dialogue[@]}" ButlerTests/*.swift -o butlertest
        ./butlertest
        "${compiler[@]}" TaskStore.swift ClaudeStore.swift SessionWindows.swift StoreTests/main.swift -o teststore
        ./teststore
        "${compiler[@]}" "${src[@]}" Tests/main.swift -o visualcheck
        ./visualcheck
        "${compiler[@]}" -parse-as-library Schedule.swift Drawing.swift FlowerCalendar.swift FlowerRepeat.swift GardenTodos.swift GardenDesk.swift GardenArchive.swift LiveSchedule.swift "${dialogue[@]}" "${wechat[@]}" ButlerTests/WeatherFixture.swift WeixinTests/*.swift -o weixintest
        ./weixintest
        "${compiler[@]}" -parse-as-library -whole-module-optimization TaskStore.swift Schedule.swift ReleaseCheck.swift Settings.swift SettingsView.swift GardenSettingsView.swift WelcomeTour.swift GardenBriefView.swift FlowerEditing.swift FlowerCalendar.swift FlowerRepeat.swift GardenTodos.swift GardenDesk.swift GardenArchive.swift FlowerCalendarView.swift LiveSchedule.swift "${butler[@]}" SettingsTests/*.swift -o settingstest
        ./settingstest
        ;;
    preview)
        app="build/奶绿小管家.app"
        mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
        plutil -lint ButlerPreview/Info.plist
        cp ButlerPreview/Info.plist "$app/Contents/"
        cp Badge.icns Portrait.png Welcome.mov "$app/Contents/Resources/"
        "${compiler[@]}" -O -whole-module-optimization -framework AppKit -lsqlite3 \
            "${butler[@]}" Schedule.swift TaskStore.swift Board.swift Drawing.swift \
            ReleaseCheck.swift Settings.swift SettingsView.swift GardenSettingsView.swift WelcomeTour.swift GardenBriefView.swift FlowerEditing.swift FlowerCalendar.swift FlowerRepeat.swift GardenTodos.swift GardenDesk.swift GardenArchive.swift \
            FlowerCalendarView.swift LiveSchedule.swift ButlerPreview/main.swift \
            -o "$app/Contents/MacOS/NailvButlerPreview"
        codesign --force --sign - --timestamp=none "$app"
        codesign --verify --deep --strict --verbose "$app"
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
        cp Badge.icns Portrait.png Welcome.mov "$app/Contents/Resources/"
        if [[ -f ../pet/Characters/characters.json ]]; then
            cp ../pet/Characters/characters.json "$app/Contents/Resources/"
        fi
        "${compiler[@]}" -O -whole-module-optimization -framework AppKit -lsqlite3 App.swift main.swift "${butler[@]}" "${src[@]}" "${wechat[@]}" -o "$app/Contents/MacOS/NailvTasks"
        codesign --force --sign - --timestamp=none "$app"
        codesign --verify --deep --strict --verbose "$app"
        ;;
    *) echo 'bash build.sh [test|icon|app|preview]'; exit 1 ;;
esac
