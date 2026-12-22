# StandReminder

A stand/sit reminder for macOS (menu bar), Android (app + home screen widget) and iOS.
It reminds you to stand up at minute :05 and sit down at minute :15, 09:05–17:15 in your local time zone, Monday–Friday, outside leave.

The macOS menu bar title shows a countdown, for example "🧍 sit 7m". There is no Dock icon.

## macOS

Needs the Xcode Command Line Tools: `xcode-select --install`

```
swiftc -O StandReminder.swift -o StandReminder
mkdir -p StandReminder.app/Contents/MacOS
cp StandReminder StandReminder.app/Contents/MacOS/
cp Info.plist StandReminder.app/Contents/
open StandReminder.app
```

Move `StandReminder.app` to `/Applications` if you like.

Start at login: System Settings → General → Login Items → + → pick StandReminder.app.

Leave, holidays and work hours: use the menu "Leave / holidays" → Add… (click an entry to delete it) and "Set work hours…".
They are saved in UserDefaults, so no rebuild is needed. The initial values are at the top of `StandReminder.swift`.

Notifications are sent through `osascript`, so they appear under the name Script Editor. If they do not show up, open System Settings → Notifications → Script Editor and allow them.

## Android

Folder `android/`: plain Kotlin without dependencies, with an app and a home screen widget (status, next slot, countdown).
Same features as the Mac version: leave/holidays, work hours, pause, test notification. Notifications use AlarmManager.

```
cd android
export JAVA_HOME=<JDK 17-21>   # Gradle 8.14 cannot use Java 25 yet
./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

On the phone: allow notifications, and tap "Allow exact alarms" so reminders are not late.
Widget: long-press the home screen → Widgets → Stand Reminder.

## iOS

Folder `ios/`: SwiftUI app, no dependencies, iOS 16+. Same features as the other versions, except there is no widget.

```
cd ios
open StandReminder.xcodeproj
```

In Xcode: select the StandReminder target → Signing & Capabilities → pick your Team, then run on your iPhone.
`project.yml` is the XcodeGen spec; after editing it, run `xcodegen generate` (`brew install xcodegen`).

iOS cannot run a timer in the background, so the app schedules the next 60 reminders as local notifications
each time you open it or change a setting. iOS allows 64 pending notifications, which covers about 3 working days,
so open the app every few days. Reminders are plain notifications, so they do not appear in the menu bar or as a countdown.

## Notes

- The schedule follows the device's time zone. If you travel, reminders move with you.
- Initial leave dates in the macOS and Android code are placeholders. Change or remove them before use.

## Rebuild with Claude Code

If a build fails, run `claude` in this folder and ask: "Build this app and fix the errors until it runs."

## License

MIT, see [LICENSE](LICENSE).
