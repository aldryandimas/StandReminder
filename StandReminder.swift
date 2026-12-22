// Stand/sit reminder, a macOS menu bar app (AppKit + SwiftUI, no dependencies).
// Stand at minute :05, sit at minute :15, Monday-Friday, outside leave. Click the icon for details.
import Cocoa
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

// MARK: - Localization
// Texts live in JSON files in the translations folder (see translations/en-US.json).
// The built-in languages are copied into the app bundle. Users can import more languages.
// ios/StandReminder/Localization.swift has a copy of this code.

struct Language {
    let code: String // the "_locale" value, for example "de" or "zh-Hans"
    let name: String // shown in the language menu
    let fallback: String // used for keys this language does not have
    let strings: [String: String]
}

let emptyLanguage = Language(code: "en-US", name: "English (US)", fallback: "en-US", strings: [:])

let customLanguageFolder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("StandReminder/translations")

func readLanguage(from url: URL) -> Language? {
    guard let data = try? Data(contentsOf: url),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let name = json["_name"] as? String,
          let code = json["_locale"] as? String else { return nil }
    // The code becomes a file name, so only allow letters, digits and dashes.
    if code.range(of: "^[A-Za-z0-9-]+$", options: .regularExpression) == nil { return nil }
    var strings: [String: String] = [:]
    for (key, value) in json {
        if let text = value as? String { strings[key] = text }
    }
    return Language(code: code, name: name, fallback: json["_fallback"] as? String ?? "en-US", strings: strings)
}

final class Localizer {
    let builtInOrder = ["en-US", "en-GB", "id", "zh-Hans", "ru", "de"]
    var languages: [Language] = []

    init() { reload() }

    /// Reads the bundled languages, then the imported ones (an imported file replaces a bundled one with the same code).
    func reload() {
        var folders: [URL] = []
        if let bundled = Bundle.main.resourceURL { folders.append(bundled.appendingPathComponent("translations")) }
        folders.append(customLanguageFolder)

        var byCode: [String: Language] = [:]
        for folder in folders {
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.pathExtension == "json" {
                if let language = readLanguage(from: file) { byCode[language.code] = language }
            }
        }
        let builtIn = builtInOrder.compactMap { byCode[$0] }
        let imported = byCode.values.filter { !builtInOrder.contains($0.code) }.sorted { $0.name < $1.name }
        languages = builtIn + imported
    }

    /// "system" follows the Mac's language list, anything else is a language code.
    var setting: String {
        get { UserDefaults.standard.string(forKey: "language") ?? "system" }
        set { UserDefaults.standard.set(newValue, forKey: "language") }
    }

    func language(withCode code: String) -> Language? {
        return languages.first { $0.code == code }
    }

    var current: Language {
        if setting != "system", let chosen = language(withCode: setting) { return chosen }
        return languageForSystem()
    }

    func languageForSystem() -> Language {
        for tag in Locale.preferredLanguages {
            if let match = languageMatching(tag) { return match }
        }
        return language(withCode: "en-US") ?? languages.first ?? emptyLanguage
    }

    /// "de-DE" matches "de", "en-GB" matches "en-GB", "en-AU" matches the first English language.
    func languageMatching(_ tag: String) -> Language? {
        let lowered = tag.lowercased()
        for language in languages {
            let code = language.code.lowercased()
            if lowered == code || lowered.hasPrefix(code + "-") { return language }
        }
        let base = lowered.split(separator: "-").first
        return languages.first { $0.code.lowercased().split(separator: "-").first == base }
    }

    func text(_ key: String, _ values: [String: String] = [:]) -> String {
        var result = lookUp(key)
        for (name, value) in values {
            result = result.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return result
    }

    private func lookUp(_ key: String) -> String {
        let chosen = current
        if let found = chosen.strings[key] { return found }
        if let found = language(withCode: chosen.fallback)?.strings[key] { return found }
        return language(withCode: "en-US")?.strings[key] ?? key
    }
}

let localizer = Localizer()

func t(_ key: String, _ values: [String: String] = [:]) -> String {
    return localizer.text(key, values)
}

// Initial values only. Once changed in the app, the values saved in UserDefaults are used instead.
// Leave/holidays: "yyyy-MM-dd|yyyy-MM-dd" (inclusive).
let defaultLeaves = ["2026-12-21|2026-12-25", "2026-12-31|2027-01-01"]
let defaultStartHour = 9
let defaultEndHour = 17

// MARK: - View

let standColors = [Color(red: 0.0, green: 0.96, blue: 0.63), Color(red: 0.0, green: 0.82, blue: 1.0)]
let sitColors = [Color(red: 1.0, green: 0.74, blue: 0.2), Color(red: 1.0, green: 0.3, blue: 0.55)]
let idleColors = [Color(red: 0.42, green: 0.48, blue: 1.0), Color(red: 0.65, green: 0.42, blue: 1.0)]

struct LeaveRow: Identifiable {
    let id: Int // position in the leave list
    let label: String
}

/// Everything the popover shows at one given second.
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
            InfoCard(symbol: "arrow.right.circle.fill", title: t("label_next"), detail: snapshot.nextText, tint: snapshot.colors[0])
            InfoCard(symbol: "forward.end.circle.fill", title: t("label_after"), detail: snapshot.afterText, tint: snapshot.colors[1])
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
            IconButton(symbol: "slider.horizontal.3", help: t("set_work_hours")) { app.closePopoverThen { app.editWorkHours() } }
        }
    }

    func leaveSection(_ snapshot: Snapshot) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(t("leave_title").uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                IconButton(symbol: "plus", help: t("add_leave")) { app.closePopoverThen { app.addLeave() } }
            }
            if snapshot.leaves.isEmpty {
                Text(t("leave_none"))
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
                    .help(t("delete"))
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
                    Text(snapshot.paused ? t("resume") : t("pause"))
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color(red: 0.06, green: 0.07, blue: 0.18))
                .padding(.horizontal, 16)
                .frame(height: 30)
                .background(LinearGradient(colors: snapshot.colors, startPoint: .leading, endPoint: .trailing), in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
            languageMenu
            IconButton(symbol: "bell.fill", help: t("send_test")) { app.testNotif() }
            IconButton(symbol: "power", help: t("quit")) { NSApp.terminate(nil) }
        }
    }

    var languageMenu: some View {
        Menu {
            Button((localizer.setting == "system" ? "✓ " : "") + t("language_system")) { app.setLanguage("system") }
            ForEach(localizer.languages, id: \.code) { language in
                Button((localizer.setting == language.code ? "✓ " : "") + language.name) { app.setLanguage(language.code) }
            }
            Divider()
            Button(t("language_add")) { app.closePopoverThen { app.importLanguage() } }
        } label: {
            Image(systemName: "globe")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 30, height: 30)
                .background(Color.white.opacity(0.08), in: Circle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(t("language"))
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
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

    let tz = TimeZone.autoupdatingCurrent // follows the Mac, including travel
    lazy var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = tz; return c }()
    lazy var dayFmt: DateFormatter = { let f = DateFormatter(); f.calendar = cal; f.timeZone = tz; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    // Day and month names follow the chosen language, so these are built on every use.
    var shortFmt: DateFormatter { localizedFormatter("EEE d MMM") }
    var dayMonthFmt: DateFormatter { localizedFormatter("d MMM") }
    lazy var clockFmt: DateFormatter = { let f = DateFormatter(); f.calendar = cal; f.timeZone = tz; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"; return f }()

    func localizedFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = cal
        f.timeZone = tz
        f.locale = Locale(identifier: localizer.current.code)
        f.dateFormat = format
        return f
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory) // no Dock icon
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { _, _ in }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let icon = NSImage(systemSymbolName: "figure.stand", accessibilityDescription: "Stand reminder") {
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

    // MARK: Schedule

    func isActive(_ date: Date) -> Bool {
        if paused { return false }
        let wd = cal.component(.weekday, from: date) // 1 = Sunday ... 7 = Saturday
        if wd == 1 || wd == 7 { return false }
        let d = dayFmt.string(from: date)
        return !leaves.contains { leave in
            let range = leave.components(separatedBy: "|")
            return range[0] <= d && d <= range[1]
        }
    }

    /// Next slot after `now`: (time, "stand" or "sit").
    func nextSlot(after now: Date) -> (Date, String)? {
        for offset in 0..<400 {
            guard let day = cal.date(byAdding: .day, value: offset, to: now), isActive(day) else { continue }
            for h in startHour...endHour {
                for m in [5, 15] {
                    guard let slot = cal.date(bySettingHour: h, minute: m, second: 0, of: day), slot > now else { continue }
                    return (slot, m == 5 ? "stand" : "sit")
                }
            }
        }
        return nil
    }

    /// The phase currently running (standing or sitting) and how far along it is, 0...1. nil when outside the schedule.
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
        if paused { return t("status_paused") }
        if !isActive(now) { return t("status_day_off") }
        let minuteOfDay = cal.component(.hour, from: now) * 60 + cal.component(.minute, from: now)
        let minute = cal.component(.minute, from: now)
        if minuteOfDay < startHour * 60 + 5 || minuteOfDay >= endHour * 60 + 15 { return t("status_outside_hours") }
        return minute >= 5 && minute < 15 ? t("status_standing") : t("status_sitting")
    }

    func slotText(_ slot: Date, _ kind: String) -> String {
        return t("slot_line", ["kind": t("kind_" + kind), "date": shortFmt.string(from: slot), "time": clockFmt.string(from: slot)])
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
        var nextText = t("no_schedule")
        var afterText = "-"
        if let (slot, kind) = next {
            let seconds = max(0, Int(slot.timeIntervalSince(now).rounded(.up)))
            if phase != nil && seconds < 3600 {
                centerText = String(format: "%02d:%02d", seconds / 60, seconds % 60)
                centerCaption = t("caption_to_" + kind)
            } else {
                centerText = clockFmt.string(from: slot)
                centerCaption = t("caption_next_" + kind)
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
            schedule: t("schedule_short", ["start": String(format: "%02d:05", startHour), "end": String(format: "%02d:15", endHour)]),
            leaves: leaves.enumerated().map { LeaveRow(id: $0.offset, label: leaveLabel($0.element)) },
            paused: paused)
    }

    func tooltipText(_ now: Date) -> String {
        return t("tooltip", ["status": statusText(now)])
    }

    // MARK: Notifications

    func tick() {
        let now = Date()
        item.button?.appearsDisabled = !isActive(now) // dim the icon when inactive
        item.button?.toolTip = tooltipText(now)
        guard isActive(now) else { return }
        let h = cal.component(.hour, from: now), m = cal.component(.minute, from: now)
        guard (startHour...endHour).contains(h) else { return }
        var kind: String? = nil, slot = 0
        if (5...7).contains(m) { kind = "stand"; slot = 5 }
        else if (15...17).contains(m) { kind = "sit"; slot = 15 }
        guard let k = kind else { return }
        let key = "\(dayFmt.string(from: now)) \(h):\(slot)"
        guard key != lastFired else { return }
        lastFired = key
        if k == "stand" { notify(title: t("notif_stand_title"), body: t("notif_stand_body")) }
        else { notify(title: t("notif_sit_title"), body: t("notif_sit_body")) }
    }

    func notify(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        NSSound(named: "Glass")?.play()
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // Without this, macOS hides the notification while the app counts as active.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }

    // MARK: Settings dialogs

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
        alert.addButton(withTitle: t("save"))
        alert.addButton(withTitle: t("cancel"))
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
        guard askUser(title: t("add_leave"), rows: [labeledRow(t("from"), from), labeledRow(t("to"), to)]) else { return }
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
        guard askUser(title: t("work_hours_title"), rows: [labeledRow(t("start"), start), labeledRow(t("end"), end)]) else { return }
        if start.indexOfSelectedItem > end.indexOfSelectedItem { NSSound.beep(); return }
        startHour = start.indexOfSelectedItem
        endHour = end.indexOfSelectedItem
        tick()
    }

    func setLanguage(_ code: String) {
        localizer.setting = code // the popover redraws every second
        item.button?.toolTip = tooltipText(Date())
    }

    func importLanguage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let file = panel.url else { return }
        guard let language = readLanguage(from: file) else {
            let alert = NSAlert()
            alert.messageText = t("language_add_failed")
            alert.runModal()
            return
        }
        let destination = customLanguageFolder.appendingPathComponent("\(language.code).json")
        try? FileManager.default.createDirectory(at: customLanguageFolder, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: destination)
        try? FileManager.default.copyItem(at: file, to: destination)
        localizer.reload()
        setLanguage(language.code)
    }

    func togglePause() { paused.toggle(); tick() }
    func testNotif() { notify(title: t("notif_test_title"), body: t("notif_test_body")) }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
