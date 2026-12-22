// Pengingat berdiri/duduk, app menu bar macOS (AppKit + SwiftUI, tanpa dependensi).
// Berdiri di menit :05, duduk di menit :15, Senin-Jumat, di luar cuti. Klik ikon untuk detail.
import Cocoa
import SwiftUI

// Nilai awal saja. Setelah diubah lewat app, yang dipakai adalah yang tersimpan di UserDefaults.
// Cuti/tanggal merah: "yyyy-MM-dd|yyyy-MM-dd" (inklusif).
let defaultLeaves = ["2026-12-21|2026-12-25", "2026-12-31|2027-01-01"]
let defaultStartHour = 9
let defaultEndHour = 17

// MARK: - Tampilan

let standColors = [Color(red: 0.0, green: 0.96, blue: 0.63), Color(red: 0.0, green: 0.82, blue: 1.0)]
let sitColors = [Color(red: 1.0, green: 0.74, blue: 0.2), Color(red: 1.0, green: 0.3, blue: 0.55)]
let idleColors = [Color(red: 0.42, green: 0.48, blue: 1.0), Color(red: 0.65, green: 0.42, blue: 1.0)]

struct LeaveRow: Identifiable {
    let id: Int // posisi di daftar cuti
    let label: String
}

/// Semua yang ditampilkan popover pada satu detik tertentu.
struct Snapshot {
    let status: String
    let progress: Double
    let colors: [Color]
    let centerText: String
    let centerCaption: String
    let nextText: String
    let afterText: String
    let schedule: String
    let leaves: [LeaveRow]
    let paused: Bool
}

struct RingView: View {
    let snapshot: Snapshot

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: 16)
            Circle()
                .trim(from: 0, to: max(snapshot.progress, 0.001))
                .stroke(
                    AngularGradient(colors: snapshot.colors, center: .center,
                                    startAngle: .degrees(0), endAngle: .degrees(max(snapshot.progress * 360, 1))),
                    style: StrokeStyle(lineWidth: 16, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: (snapshot.colors.last ?? .white).opacity(0.7), radius: 12)
                .opacity(snapshot.progress > 0 ? 1 : 0)
            VStack(spacing: 4) {
                Text(snapshot.centerText)
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text(snapshot.centerCaption.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .frame(width: 210, height: 210)
        .animation(.linear(duration: 1), value: snapshot.progress)
    }
}

struct InfoCard: View {
    let symbol: String
    let title: String
    let detail: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.45))
                Text(detail)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
            }
            Spacer()
        }
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct IconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.08), in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct PopoverView: View {
    let app: AppDelegate

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 1)) { timeline in
            content(app.snapshot(timeline.date))
        }
        .frame(width: 340)
        .background(
            LinearGradient(colors: [Color(red: 0.06, green: 0.07, blue: 0.18), Color(red: 0.12, green: 0.06, blue: 0.2)],
                           startPoint: .top, endPoint: .bottom))
    }

    func content(_ snapshot: Snapshot) -> some View {
        VStack(spacing: 16) {
            header(snapshot)
            RingView(snapshot: snapshot)
            InfoCard(symbol: "arrow.right.circle.fill", title: "Berikutnya", detail: snapshot.nextText, tint: snapshot.colors[0])
            InfoCard(symbol: "forward.end.circle.fill", title: "Setelahnya", detail: snapshot.afterText, tint: snapshot.colors[1])
            scheduleRow(snapshot)
            leaveSection(snapshot)
            footer(snapshot)
        }
        .padding(20)
    }

    func header(_ snapshot: Snapshot) -> some View {
        HStack {
            Text("STAND REMINDER")
                .font(.system(size: 11, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(.white.opacity(0.5))
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(snapshot.colors[0]).frame(width: 7, height: 7)
                Text(snapshot.status)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(snapshot.colors[0].opacity(0.18), in: Capsule())
        }
    }

    func scheduleRow(_ snapshot: Snapshot) -> some View {
        HStack {
            Image(systemName: "clock.fill").foregroundStyle(.white.opacity(0.45))
            Text(snapshot.schedule)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
            Spacer()
            IconButton(symbol: "slider.horizontal.3", help: "Atur jam kerja") { app.closePopoverThen { app.editWorkHours() } }
        }
    }

    func leaveSection(_ snapshot: Snapshot) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text("CUTI / TANGGAL MERAH")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                IconButton(symbol: "plus", help: "Tambah cuti / tanggal merah") { app.closePopoverThen { app.addLeave() } }
            }
            if snapshot.leaves.isEmpty {
                Text("Belum ada")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.4))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(snapshot.leaves) { leave in
                HStack {
                    Image(systemName: "calendar").foregroundStyle(snapshot.colors[1])
                    Text(leave.label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                    Spacer()
                    Button { app.removeLeave(at: leave.id) } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                    .help("Hapus")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    func footer(_ snapshot: Snapshot) -> some View {
        HStack(spacing: 10) {
            Button { app.togglePause() } label: {
                HStack(spacing: 6) {
                    Image(systemName: snapshot.paused ? "play.fill" : "pause.fill")
                    Text(snapshot.paused ? "Lanjutkan" : "Jeda")
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color(red: 0.06, green: 0.07, blue: 0.18))
                .padding(.horizontal, 16)
                .frame(height: 30)
                .background(LinearGradient(colors: snapshot.colors, startPoint: .leading, endPoint: .trailing), in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
            IconButton(symbol: "bell.fill", help: "Kirim notifikasi tes") { app.testNotif() }
            IconButton(symbol: "power", help: "Keluar") { NSApp.terminate(nil) }
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    var item: NSStatusItem!
    var timer: Timer?
    let popover = NSPopover()
    var lastFired = ""
    var paused: Bool {
        get { UserDefaults.standard.bool(forKey: "paused") }
        set { UserDefaults.standard.set(newValue, forKey: "paused") }
    }
    var leaves: [String] {
        get { UserDefaults.standard.stringArray(forKey: "leaves") ?? defaultLeaves }
        set { UserDefaults.standard.set(newValue, forKey: "leaves") }
    }
    var startHour: Int {
        get { UserDefaults.standard.object(forKey: "startHour") as? Int ?? defaultStartHour }
        set { UserDefaults.standard.set(newValue, forKey: "startHour") }
    }
    var endHour: Int {
        get { UserDefaults.standard.object(forKey: "endHour") as? Int ?? defaultEndHour }
        set { UserDefaults.standard.set(newValue, forKey: "endHour") }
    }

    let tz = TimeZone(identifier: "Asia/Jakarta")!
    lazy var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = tz; return c }()
    lazy var dayFmt: DateFormatter = { let f = DateFormatter(); f.calendar = cal; f.timeZone = tz; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    lazy var shortFmt: DateFormatter = { let f = DateFormatter(); f.calendar = cal; f.timeZone = tz; f.locale = Locale(identifier: "id_ID"); f.dateFormat = "EEE d MMM"; return f }()
    lazy var dayMonthFmt: DateFormatter = { let f = DateFormatter(); f.calendar = cal; f.timeZone = tz; f.locale = Locale(identifier: "id_ID"); f.dateFormat = "d MMM"; return f }()
    lazy var clockFmt: DateFormatter = { let f = DateFormatter(); f.calendar = cal; f.timeZone = tz; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH.mm"; return f }()

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory) // tanpa ikon Dock
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let icon = NSImage(systemSymbolName: "figure.stand", accessibilityDescription: "Pengingat berdiri") {
            icon.isTemplate = true
            item.button?.image = icon
        } else {
            item.button?.title = "🧍"
        }
        item.button?.target = self
        item.button?.action = #selector(togglePopover)

        let hosting = NSHostingController(rootView: PopoverView(app: self))
        hosting.sizingOptions = .preferredContentSize
        popover.contentViewController = hosting
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)

        tick()
        let t = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else if let button = item.button {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    func closePopoverThen(_ action: @escaping () -> Void) {
        popover.performClose(nil)
        DispatchQueue.main.async(execute: action)
    }

    // MARK: Jadwal

    func isActive(_ date: Date) -> Bool {
        if paused { return false }
        let wd = cal.component(.weekday, from: date) // 1 = Minggu ... 7 = Sabtu
        if wd == 1 || wd == 7 { return false }
        let d = dayFmt.string(from: date)
        return !leaves.contains { leave in
            let range = leave.components(separatedBy: "|")
            return range[0] <= d && d <= range[1]
        }
    }

    /// Slot berikutnya setelah `now`: (waktu, "berdiri" atau "duduk").
    func nextSlot(after now: Date) -> (Date, String)? {
        for offset in 0..<400 {
            guard let day = cal.date(byAdding: .day, value: offset, to: now), isActive(day) else { continue }
            for h in startHour...endHour {
                for m in [5, 15] {
                    guard let slot = cal.date(bySettingHour: h, minute: m, second: 0, of: day), slot > now else { continue }
                    return (slot, m == 5 ? "berdiri" : "duduk")
                }
            }
        }
        return nil
    }

    /// Fase yang sedang berjalan (berdiri atau duduk) dan seberapa jauh jalannya, 0...1. nil kalau di luar jadwal.
    func currentPhase(_ now: Date) -> (isStanding: Bool, progress: Double)? {
        guard isActive(now) else { return nil }
        var previous: (start: Date, isStanding: Bool)? = nil
        var next: Date? = nil
        for h in startHour...endHour {
            for m in [5, 15] {
                guard let slot = cal.date(bySettingHour: h, minute: m, second: 0, of: now) else { continue }
                if slot <= now { previous = (slot, m == 5) }
                else if next == nil { next = slot }
            }
        }
        guard let start = previous, let end = next else { return nil }
        let progress = now.timeIntervalSince(start.start) / end.timeIntervalSince(start.start)
        return (start.isStanding, progress)
    }

    func statusText(_ now: Date) -> String {
        if paused { return "Dijeda" }
        if !isActive(now) { return "Libur/cuti hari ini" }
        let minuteOfDay = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let minute = cal.component(.minute, from: now)
        if minuteOfDay < startHour * 60 + 5 || minuteOfDay >= endHour * 60 + 15 { return "Di luar jam kerja" }
        return minute >= 5 && minute < 15 ? "Sedang berdiri" : "Sedang duduk"
    }

    func slotText(_ slot: Date, _ kind: String) -> String {
        return "\(kind) · \(shortFmt.string(from: slot)), \(clockFmt.string(from: slot)) WIB"
    }

    func leaveLabel(_ leave: String) -> String {
        let range = leave.components(separatedBy: "|")
        guard let from = dayFmt.date(from: range[0]), let to = dayFmt.date(from: range[1]) else { return leave }
        if range[0] == range[1] { return dayMonthFmt.string(from: from) }
        return "\(dayMonthFmt.string(from: from)) – \(dayMonthFmt.string(from: to))"
    }

    func snapshot(_ now: Date) -> Snapshot {
        let phase = currentPhase(now)
        let next = nextSlot(after: now)

        var colors = idleColors
        if let phase = phase { colors = phase.isStanding ? standColors : sitColors }

        var centerText = "--"
        var centerCaption = statusText(now)
        var nextText = "Tidak ada jadwal"
        var afterText = "-"
        if let (slot, kind) = next {
            let seconds = max(0, Int(slot.timeIntervalSince(now).rounded(.up)))
            if phase != nil && seconds < 3600 {
                centerText = String(format: "%02d:%02d", seconds / 60, seconds % 60)
                centerCaption = "menuju \(kind)"
            } else {
                centerText = clockFmt.string(from: slot)
                centerCaption = "\(kind) berikutnya"
            }
            nextText = slotText(slot, kind)
            if let (after, afterKind) = nextSlot(after: slot) { afterText = slotText(after, afterKind) }
        }

        return Snapshot(
            status: statusText(now),
            progress: phase?.progress ?? 0,
            colors: colors,
            centerText: centerText,
            centerCaption: centerCaption,
            nextText: nextText,
            afterText: afterText,
            schedule: String(format: "Sen–Jum, %02d.05–%02d.15 WIB", startHour, endHour),
            leaves: leaves.enumerated().map { LeaveRow(id: $0.offset, label: leaveLabel($0.element)) },
            paused: paused)
    }

    // MARK: Notifikasi

    func tick() {
        let now = Date()
        item.button?.appearsDisabled = !isActive(now) // ikon redup kalau tidak aktif
        item.button?.toolTip = statusText(now)
        guard isActive(now) else { return }
        let h = cal.component(.hour, from: now), m = cal.component(.minute, from: now)
        guard (startHour...endHour).contains(h) else { return }
        var kind: String? = nil, slot = 0
        if (5...7).contains(m) { kind = "berdiri"; slot = 5 }
        else if (15...17).contains(m) { kind = "duduk"; slot = 15 }
        guard let k = kind else { return }
        let key = "\(dayFmt.string(from: now)) \(h):\(slot)"
        guard key != lastFired else { return }
        lastFired = key
        if k == "berdiri" { notify(title: "Waktunya berdiri", body: "Regangkan badan, berdiri sekitar 10 menit.") }
        else { notify(title: "Duduk lagi", body: "Sudah 10 menit. Lanjut kerja!") }
    }

    func notify(title: String, body: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "display notification \"\(body)\" with title \"\(title)\" sound name \"Glass\""]
        try? p.run()
    }

    // MARK: Dialog pengaturan

    func labeledRow(_ label: String, _ control: NSView) -> NSStackView {
        let text = NSTextField(labelWithString: label)
        text.widthAnchor.constraint(equalToConstant: 60).isActive = true
        return NSStackView(views: [text, control])
    }

    func makeDatePicker() -> NSDatePicker {
        let picker = NSDatePicker()
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .yearMonthDay
        picker.calendar = cal
        picker.timeZone = tz
        picker.dateValue = Date()
        return picker
    }

    func makeHourPopup(selected: Int) -> NSPopUpButton {
        let popup = NSPopUpButton()
        for hour in 0...23 { popup.addItem(withTitle: String(format: "%02d", hour)) }
        popup.selectItem(at: selected)
        return popup
    }

    func askUser(title: String, rows: [NSView]) -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.addButton(withTitle: "Simpan")
        alert.addButton(withTitle: "Batal")
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.frame = NSRect(x: 0, y: 0, width: 240, height: 28 * rows.count)
        alert.accessoryView = stack
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    func addLeave() {
        let from = makeDatePicker(), to = makeDatePicker()
        guard askUser(title: "Tambah cuti / tanggal merah", rows: [labeledRow("Dari", from), labeledRow("Sampai", to)]) else { return }
        let fromText = dayFmt.string(from: from.dateValue), toText = dayFmt.string(from: to.dateValue)
        if toText < fromText { NSSound.beep(); return }
        leaves = (leaves + ["\(fromText)|\(toText)"]).sorted()
        tick()
    }

    func removeLeave(at index: Int) {
        var updated = leaves
        updated.remove(at: index)
        leaves = updated
        tick()
    }

    func editWorkHours() {
        let start = makeHourPopup(selected: startHour), end = makeHourPopup(selected: endHour)
        guard askUser(title: "Jam kerja (berdiri :05, duduk :15)", rows: [labeledRow("Mulai", start), labeledRow("Selesai", end)]) else { return }
        if start.indexOfSelectedItem > end.indexOfSelectedItem { NSSound.beep(); return }
        startHour = start.indexOfSelectedItem
        endHour = end.indexOfSelectedItem
        tick()
    }

    func togglePause() { paused.toggle(); tick() }
    func testNotif() { notify(title: "Tes pengingat", body: "Kalau ini muncul, notifikasi berfungsi.") }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
