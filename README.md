# StandReminder

A stand/sit reminder for macOS (menu bar), Android (app + home screen widget) and iOS.
Available in English (US), English (UK), Bahasa Indonesia, 简体中文, Русский and Deutsch, and you can add any other language (see [Languages](#languages)).
It reminds you to stand up at minute :05 and sit down at minute :15, 09:05–17:15 in your local time zone, Monday–Friday, outside leave.

The macOS menu bar title shows a countdown, for example "🧍 sit 7m". There is no Dock icon.

## macOS

Needs the Xcode Command Line Tools: `xcode-select --install`

```
swiftc -O StandReminder.swift -o StandReminder
mkdir -p StandReminder.app/Contents/MacOS StandReminder.app/Contents/Resources
cp StandReminder StandReminder.app/Contents/MacOS/
cp Info.plist StandReminder.app/Contents/
cp -R translations StandReminder.app/Contents/Resources/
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

## Languages

The texts of all three apps live in one set of files, `translations/*.json`.
The apps follow the language of the device. To pick another one, use the language button
(macOS: globe icon in the popover, Android: "Language" button, iOS: Language section).

Built in: English (US), English (UK), Bahasa Indonesia, 简体中文, Русский, Deutsch.

### Add a language

1. Copy `translations/en-US.json` and translate the texts. Keep the `{placeholders}` as they are.
   Set `_name` (shown in the menu) and `_locale` (the language code, also the file name).
   Texts you leave out fall back to English, or to the language in `_fallback`.
2. In the app choose "Add language file…" and pick your file. It is saved in the app, nothing else is needed.
   On macOS you can also drop it in `~/Library/Application Support/StandReminder/translations/` and restart.
3. Optional: open a pull request with the file in `translations/` to make it a built-in language.

`python3 -I tools/check_translations.py` checks the files in `translations/`.

### Translate with a provider

`tools/translate.py` creates a language file for you with a translation provider. It only needs Python 3.
Your API key is read from an environment variable, and only the English app texts are sent.

```
export GOOGLE_TRANSLATE_API_KEY=...
python3 -I tools/translate.py --provider google --to fr --name "Français"
```

| Provider | `--provider` | Environment variable | Good for |
| --- | --- | --- | --- |
| Google Cloud Translation | `google` | `GOOGLE_TRANSLATE_API_KEY` | the widest choice of languages |
| DeepL | `deepl` | `DEEPL_API_KEY` | natural wording in European languages (free keys end in `:fx`) |
| Microsoft Translator | `azure` | `AZURE_TRANSLATOR_KEY`, optional `AZURE_TRANSLATOR_REGION` | many languages, if you already use Azure |
| LibreTranslate | `libretranslate` | optional `LIBRETRANSLATE_URL`, `LIBRETRANSLATE_API_KEY` | free and open source, run it on your own machine so nothing leaves it |
| Claude | `claude` | `ANTHROPIC_API_KEY` | short UI texts that keep their meaning (stand/sit) and placeholders |

`--to` is the language as the provider names it (`fr`, `pt-BR`, `zh-Hans`; for Claude a name like `Japanese` works).
Use `--locale` when the file should have a different code. The file is written to `translations/`, then import it as above.
Machine translations should be checked by someone who speaks the language. `python3 -I tools/translate.py --self-test` runs the offline checks.

## Notes

- The schedule follows the device's time zone. If you travel, reminders move with you.
- Initial leave dates in the macOS and Android code are placeholders. Change or remove them before use.

## Rebuild with Claude Code

If a build fails, run `claude` in this folder and ask: "Build this app and fix the errors until it runs."

## License

MIT, see [LICENSE](LICENSE).
