# StandReminder

App menu bar macOS untuk pengingat berdiri (menit :05) dan duduk (menit :15), 09.05–17.15 WIB, Senin–Jumat, di luar cuti.
Judul menu bar menampilkan countdown, misalnya "🧍 duduk 7m". Tidak ada ikon Dock.

Belum pernah dikompilasi atau dijalankan. Ditulis di mesin Linux tanpa Swift untuk macOS.

## Build

Butuh Xcode Command Line Tools: `xcode-select --install`

```
cd StandReminder
swiftc -O StandReminder.swift -o StandReminder
mkdir -p StandReminder.app/Contents/MacOS
cp StandReminder StandReminder.app/Contents/MacOS/
cp Info.plist StandReminder.app/Contents/
open StandReminder.app
```

Pindahkan `StandReminder.app` ke `/Applications` kalau mau.

## Jalan otomatis setelah restart

System Settings → General → Login Items → tombol + → pilih StandReminder.app.

## Cuti, tanggal merah, jam kerja

Lewat menu: "Cuti / tanggal merah" → Tambah… (klik entri untuk menghapus), dan "Atur jam kerja…".
Tersimpan di UserDefaults, tidak perlu build ulang. Nilai awal ada di bagian atas `StandReminder.swift`.

## Notifikasi

Notifikasi dikirim lewat `osascript`, jadi muncul atas nama Script Editor. Kalau tidak muncul, buka System Settings → Notifications → Script Editor dan izinkan.

## Dibuat ulang oleh Claude Code di Mac

Kalau build gagal, jalankan `claude` di folder ini dan minta: "Build app ini dan perbaiki error-nya sampai menu bar muncul."

## Versi Android

Folder `android/`: Kotlin tanpa dependensi, ada app + widget home screen (status, slot berikutnya, countdown).
Fitur sama dengan versi Mac: cuti/tanggal merah, jam kerja, jeda, notifikasi tes. Notifikasi lewat AlarmManager.

```
cd android
export JAVA_HOME=<JDK 17-21>   # Gradle 8.14 belum bisa pakai Java 25
./gradlew assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

Di HP: izinkan notifikasi, dan tombol "Izinkan alarm tepat waktu" supaya tidak telat. Widget: tekan lama home screen → Widgets → Stand Reminder.

## Lisensi

MIT, lihat [LICENSE](LICENSE).
