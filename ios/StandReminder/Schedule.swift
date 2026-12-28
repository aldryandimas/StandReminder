import Foundation

// Same schedule rules as the macOS and Android versions: you sit for the sit time, then stand,
// and so on from work start, Monday-Friday, outside leave.

let zone = TimeZone.autoupdatingCurrent // follows the phone, including travel

let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar
}()

func makeFormatter(_ format: String, localeCode: String = "en_US") -> DateFormatter {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.timeZone = zone
    formatter.locale = Locale(identifier: localeCode)
    formatter.dateFormat = format
    return formatter
}

let dayKeyFormatter = makeFormatter("yyyy-MM-dd")
let clockFormatter = makeFormatter("HH:mm")

struct Slot {
    let time: Date
    let isStand: Bool

    var kind: String { isStand ? "stand" : "sit" }
}

final class Settings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var paused: Bool { didSet { defaults.set(paused, forKey: "paused") } }
    @Published var language: String { didSet { defaults.set(language, forKey: "language") } } // "system" or a language code
    @Published var startHour: Int { didSet { defaults.set(startHour, forKey: "startHour") } }
    @Published var endHour: Int { didSet { defaults.set(endHour, forKey: "endHour") } }
    @Published var startMinute: Int { didSet { defaults.set(startMinute, forKey: "startMinute") } }
    @Published var endMinute: Int { didSet { defaults.set(endMinute, forKey: "endMinute") } }
    // The saved key keeps its old name, so existing settings survive.
    @Published var sitMinutes: Int { didSet { defaults.set(sitMinutes, forKey: "intervalMinutes") } } // how long you sit between two stands
    @Published var standMinutes: Int { didSet { defaults.set(standMinutes, forKey: "standMinutes") } } // how long each stand lasts
    // Leave/holidays: "yyyy-MM-dd|yyyy-MM-dd" (inclusive).
    @Published var leaves: [String] { didSet { defaults.set(leaves, forKey: "leaves") } }

    init() {
        paused = defaults.bool(forKey: "paused")
        language = defaults.string(forKey: "language") ?? "system"
        startHour = defaults.object(forKey: "startHour") as? Int ?? 9
        endHour = defaults.object(forKey: "endHour") as? Int ?? 17
        startMinute = defaults.object(forKey: "startMinute") as? Int ?? 0
        endMinute = defaults.object(forKey: "endMinute") as? Int ?? 0
        sitMinutes = defaults.object(forKey: "intervalMinutes") as? Int ?? 60
        standMinutes = defaults.object(forKey: "standMinutes") as? Int ?? 10
        leaves = defaults.stringArray(forKey: "leaves") ?? []
    }
}

func isActiveDay(_ settings: Settings, _ date: Date) -> Bool {
    if settings.paused { return false }
    let weekday = calendar.component(.weekday, from: date) // 1 = Sunday ... 7 = Saturday
    if weekday == 1 || weekday == 7 { return false }
    let day = dayKeyFormatter.string(from: date)
    return !settings.leaves.contains { leave in
        let range = leave.components(separatedBy: "|")
        return range[0] <= day && day <= range[1]
    }
}

func workWindow(_ settings: Settings, on day: Date) -> (start: Date, end: Date)? {
    guard let start = calendar.date(bySettingHour: settings.startHour, minute: settings.startMinute, second: 0, of: day),
          let end = calendar.date(bySettingHour: settings.endHour, minute: settings.endMinute, second: 0, of: day) else { return nil }
    return (start, end)
}

/// Stand and sit times of one day, in order. You sit for the sit time, then stand, and so on from work start.
/// A stand is only planned when its sit still fits before work ends.
func daySlots(_ settings: Settings, on day: Date) -> [Slot] {
    guard let window = workWindow(settings, on: day) else { return [] }
    let workStart = window.start, workEnd = window.end
    let sitLength = TimeInterval(settings.sitMinutes * 60)
    let standLength = TimeInterval(settings.standMinutes * 60)
    var slots: [Slot] = []
    var stand = workStart.addingTimeInterval(sitLength)
    while stand.addingTimeInterval(standLength) <= workEnd {
        slots.append(Slot(time: stand, isStand: true))
        slots.append(Slot(time: stand.addingTimeInterval(standLength), isStand: false))
        stand = stand.addingTimeInterval(standLength + sitLength)
    }
    return slots
}

/// The next `count` slots after `now`.
func upcomingSlots(_ settings: Settings, after now: Date, count: Int) -> [Slot] {
    var slots: [Slot] = []
    for offset in 0..<400 {
        guard let day = calendar.date(byAdding: .day, value: offset, to: now), isActiveDay(settings, day) else { continue }
        for slot in daySlots(settings, on: day) where slot.time > now {
            slots.append(slot)
            if slots.count == count { return slots }
        }
    }
    return slots
}

func statusText(_ settings: Settings, _ now: Date) -> String {
    if settings.paused { return t("status_paused") }
    if !isActiveDay(settings, now) { return t("status_day_off") }
    guard let window = workWindow(settings, on: now),
          now >= window.start, now < window.end else { return t("status_outside_hours") }
    // Standing from a stand slot until the sit slot after it, sitting the rest of the time.
    let lastSlot = daySlots(settings, on: now).last { $0.time <= now }
    return lastSlot?.isStand == true ? t("status_standing") : t("status_sitting")
}

/// The weekday and date, with day and month names in the chosen language.
func dayText(_ date: Date) -> String {
    return makeFormatter("EEE d MMM", localeCode: localizer.current.code).string(from: date)
}

func slotText(_ slot: Slot) -> String {
    return t("slot_line", ["kind": t("kind_" + slot.kind), "date": dayText(slot.time), "time": clockFormatter.string(from: slot.time)])
}
