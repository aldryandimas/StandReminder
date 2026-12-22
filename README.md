<div align="center">

# 🧍 StandReminder

**Stop sitting for 8 hours straight.**<br>
A tiny app that nudges you to stand up every so often and sit back down a few minutes later. You choose how often and for how long.

![Platforms](https://img.shields.io/badge/macOS-menu%20bar-black?logo=apple)
![Platforms](https://img.shields.io/badge/Android-app%20%2B%20widget-3DDC84?logo=android&logoColor=white)
![Platforms](https://img.shields.io/badge/iOS-16%2B-0A84FF?logo=apple&logoColor=white)
![License](https://img.shields.io/badge/license-MIT-blue)
![Dependencies](https://img.shields.io/badge/dependencies-none-brightgreen)

<br>

<img src="docs/macos.png" alt="StandReminder on macOS" width="300">
&nbsp;&nbsp;&nbsp;&nbsp;
<img src="docs/android.png" alt="StandReminder on Android" width="280">

<sub>macOS menu bar popover (left) and the Android app (right). Both show the countdown ring, what comes next, and your leave days.</sub>

</div>

---

## ✨ What it does

- 🔔 **Stand up, then sit down.** One notification each. You set how often (default every 60 minutes) and how long you stand (default 10 minutes). The first stand comes one interval after your work start, so if you start at 10:00 the first stand is at 11:00 (start 10:30 and it is 11:30).
- ⏳ **Live countdown ring.** See how long until the next stand or sit, at a glance.
- 📅 **Knows your days off.** Weekends are skipped. Add leave and holidays and it stays quiet.
- 🌍 **Follows your time zone.** Travel and the reminders move with you.
- 🗣 **Speaks your language.** English (US and UK), Bahasa Indonesia, 简体中文, Русский and Deutsch are built in, and you can [add any other language](#-languages).
- ⏸️ **Pause any time** when you are in a meeting or just need a break from the reminders.
- 🪶 **Small and private.** No account, no internet, no tracking, no third-party libraries.

| | macOS | Android | iOS |
|---|---|---|---|
| Where it lives | Menu bar icon | App + home screen widget | App |
| Countdown | ✅ | ✅ | ❌ (notifications only) |
| Leave / holidays | ✅ | ✅ | ✅ |
| Schedule (hours, interval, stand time), pause, test notification | ✅ | ✅ | ✅ |

---

## 🍎 Install on macOS

### The easy way: Homebrew

You need a Mac and about 5 minutes. No programming knowledge required, you only copy and paste.

**1. Open Terminal.** Press `⌘ Space`, type `Terminal`, press `Enter`.

**2. Check for Homebrew.** Paste this and press `Enter`:

```bash
brew --version
```

If you see a version number, go to step 3. If you see `command not found`, install Homebrew first by pasting the one line from [brew.sh](https://brew.sh), then come back.

**3. Install StandReminder.** Paste these two lines (press `Enter` after each):

```bash
brew tap aldryandimas/standreminder https://github.com/aldryandimas/StandReminder
brew install standreminder
```

The first time, this takes about a minute because the app is built on your own Mac. If macOS asks to install the *Command Line Tools*, click **Install**, wait, then run the second line again.

> **If Homebrew says `Refusing to load formula ... from untrusted tap`:** newer versions of Homebrew ask you to confirm third-party sources. Run this once, then run `brew install standreminder` again:
>
> ```bash
> brew trust --formula aldryandimas/standreminder/standreminder
> ```

**4. Start it.**

```bash
standreminder
```

You will see a little standing figure 🧍 appear in your menu bar (top right of the screen). There is no Dock icon on purpose.

**5. Allow notifications.** macOS asks *"StandReminder would like to send you notifications"*. Click **Allow**.

**6. Make the notifications stay on screen** (recommended). By default macOS hides a notification after a few seconds, which is easy to miss. To keep it until you click it:

> System Settings → **Notifications** → **StandReminder** → set the style to **Alerts**

**7. Start it automatically when you log in** (recommended), so you never have to think about it again:

```bash
brew services start standreminder
```

**8. Test it.** Click the menu bar icon, then the 🔔 bell button. A test notification should appear.

That is it. To update later: `brew upgrade standreminder`. To remove: `brew uninstall standreminder`.

### Build it yourself (no Homebrew)

<details>
<summary>Click to expand</summary>

You need the Xcode Command Line Tools. Install them once with `xcode-select --install`.

Then download this project (green **Code** button → **Download ZIP**, or `git clone`), open Terminal in that folder, and run:

```bash
swiftc -O StandReminder.swift -o StandReminder
mkdir -p StandReminder.app/Contents/MacOS StandReminder.app/Contents/Resources
cp StandReminder StandReminder.app/Contents/MacOS/
cp Info.plist StandReminder.app/Contents/
cp AppIcon.icns StandReminder.app/Contents/Resources/
cp -R translations StandReminder.app/Contents/Resources/
codesign --force --sign - StandReminder.app
open StandReminder.app
```

The `codesign` line matters: without it macOS may refuse to show the notifications. Repeat it every time you rebuild.

Move `StandReminder.app` to `/Applications` if you like. To start it at login: System Settings → General → **Login Items** → **+** → pick StandReminder.app.

</details>

### Using it on the Mac

Click the menu bar icon to open the popover:

| Button | What it does |
|---|---|
| **Pause / Resume** | Stops or restarts all reminders |
| 🎚 slider icon | Set your work start and end time (hours and minutes), how often to stand (minutes) and how long to stand (minutes) |
| **+** next to *Leave / holidays* | Add a leave or holiday period |
| ✕ next to a leave | Remove it |
| 🔔 bell | Send a test notification |
| 🌐 globe | Change the language |
| ⏻ power | Quit the app |

Hover over the menu bar icon for a quick status. Your choices are saved automatically, no rebuild needed. The starting values live at the top of `StandReminder.swift`.

---

## 🤖 Install on Android

Folder `android/`. Plain Kotlin, no libraries. You build it on a computer and install it over a USB cable.

**1. On the phone:** Settings → About phone → tap **Build number** 7 times to unlock Developer options. Then Settings → Developer options → turn on **USB debugging**. Plug the phone into your computer and tap **Allow** on the phone.

**2. On the computer:** install [Android Studio](https://developer.android.com/studio) (it brings the Android tools) and a JDK between 17 and 21. Gradle 8.14 cannot use Java 25 yet.

**3. Build and install:**

```bash
cd android
export JAVA_HOME=<path to your JDK 17-21>
./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

**4. On the phone:** open **Stand Reminder**, allow notifications, and tap **Allow exact alarms** if the button shows up, so reminders are not late.

**5. Optional widget:** long-press the home screen → Widgets → **Stand Reminder**.

---

## 📱 Install on iOS

Folder `ios/`. SwiftUI, no libraries, iOS 16 or newer. You need a Mac with Xcode and a free Apple ID.

```bash
cd ios
open StandReminder.xcodeproj
```

In Xcode: pick the **StandReminder** target → **Signing & Capabilities** → choose your Team → press ▶ to run on your iPhone.

`project.yml` is the XcodeGen spec. After editing it, run `xcodegen generate` (`brew install xcodegen`).

> **Good to know:** iOS does not let apps run timers in the background. The app schedules the next 60 reminders as local notifications each time you open it or change a setting. iOS allows 64 pending notifications, which covers about 3 working days, so **open the app every few days**. There is no widget and no live countdown on iOS.

---

## 🌍 Languages

All three apps read their texts from one set of files, `translations/*.json`. They follow the language of your device. To pick another one, use the language button (macOS: globe icon in the popover, Android: **Language** button, iOS: Language section).

Built in: English (US), English (UK), Bahasa Indonesia, 简体中文, Русский, Deutsch.

**Add your own language**

1. Copy `translations/en-US.json` and translate the texts. Keep the `{placeholders}` as they are. Set `_name` (shown in the menu) and `_locale` (the language code, also the file name). Texts you leave out fall back to English, or to the language in `_fallback`.
2. In the app choose **Add language file…** and pick your file. It is saved in the app, nothing else is needed. On macOS you can also drop it in `~/Library/Application Support/StandReminder/translations/` and restart.
3. Optional: open a pull request with the file in `translations/` to make it a built-in language.

`python3 -I tools/check_translations.py` checks the files in `translations/`.

---

## 🛠 Troubleshooting

<details>
<summary><b>I do not see any notification on the Mac</b></summary>

macOS only asks for permission once. If you clicked *Don't Allow* (or the question disappeared), turn it back on: System Settings → Notifications → **StandReminder** → **Allow Notifications**. If StandReminder is not in the list, quit the app, start it again, and click the 🔔 bell.

</details>

<details>
<summary><b>The notification icon is blank or still says "Script Editor"</b></summary>

Older versions sent notifications through Script Editor. Update the app, then restart it. macOS caches notification icons, so if the old one sticks, log out and log in again.

</details>

<details>
<summary><b>The notification disappears before I can read it</b></summary>

Change the style to **Alerts** (step 6 of the install above). Banners always hide on their own, Alerts wait for you.

</details>

<details>
<summary><b>"Day off today" but it is a normal workday</b></summary>

The leave dates in the code are only examples. Open the popover and remove them with ✕, or add your own.

</details>

<details>
<summary><b>Reminders on Android are late or missing</b></summary>

Tap **Allow exact alarms** in the app. Also set the app's battery usage to *Unrestricted* (Settings → Apps → Stand Reminder → Battery), because some phone makers stop background apps aggressively.

</details>

<details>
<summary><b>The build fails</b></summary>

If you use Claude Code, run `claude` in this folder and ask: *"Build this app and fix the errors until it runs."*

</details>

---

## 🧩 How it works

- **Schedule:** the first stand is one interval after your start hour, then one stand every interval (and a sit when the stand time is over), until your end hour, Monday to Friday, skipping leave. A stand is only planned if its sit still fits before the end hour. The time zone is the device's, read live.
- **macOS:** a menu bar app (AppKit + SwiftUI) that checks the clock every 15 seconds and sends notifications through the system notification center. One Swift file, `StandReminder.swift`.
- **Android:** reminders use `AlarmManager`, the countdown uses a `Chronometer`, and the widget redraws once a minute. Alarms do not wake the phone just to move the widget ring, so there is no extra battery drain.
- **iOS:** local notifications only, rescheduled whenever you open the app.

## 📝 Notes

- The schedule follows the device's time zone. If you travel, reminders move with you.
- The example leave dates in the code are placeholders. Change or remove them before use.

## 📄 License

MIT, see [LICENSE](LICENSE).
