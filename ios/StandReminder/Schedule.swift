import Foundation

// Same schedule rules as the macOS and Android versions: stand at :05, sit at :15,
// Monday-Friday, outside leave.

let zone = TimeZone.autoupdatingCurrent // follows the phone, including travel

let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar
}()

func makeFormatter(_ format: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.timeZone = zone
    formatter.locale = Locale(identifier: "en_US")
    formatter.dateFormat = format
    return formatter
}

let dayKeyFormatter = makeFormatter("yyyy-MM-dd")
let dayFormatter = makeFormatter("EEE d MMM")
let clockFormatter = makeFormatter("HH:mm")

struct Slot {
    let time: Date
    let isStand: Bool

    var kind: String { isStand ? "stand" : "sit" }
}

final class Settings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var paused: Bool { didSet { defaults.set(paused, forKey: "paused") } }
    @Published var startHour: Int { didSet { defaults.set(startHour, forKey: "startHour") } }
    @Published var endHour: Int { didSet { defaults.set(endHour, forKey: "endHour") } }
    // Leave/holidays: "yyyy-MM-dd|yyyy-MM-dd" (inclusive).
    @Published var leaves: [String] { didSet { defaults.set(leaves, forKey: "leaves") } }

    init() {
        paused = defaults.bool(forKey: "paused")
        startHour = defaults.object(forKey: "startHour") as? Int ?? 9
        endHour = defaults.object(forKey: "endHour") as? Int ?? 17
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

/// The next `count` slots after `now`.
func upcomingSlots(_ settings: Settings, after now: Date, count: Int) -> [Slot] {
    var slots: [Slot] = []
    for offset in 0..<400 {
        guard let day = calendar.date(byAdding: .day, value: offset, to: now), isActiveDay(settings, day) else { continue }
        for hour in settings.startHour...settings.endHour {
            for minute in [5, 15] {
                guard let time = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), time > now else { continue }
                slots.append(Slot(time: time, isStand: minute == 5))
                if slots.count == count { return slots }
            }
        }
    }
    return slots
}

func statusText(_ settings: Settings, _ now: Date) -> String {
    if settings.paused { return "Paused" }
    if !isActiveDay(settings, now) { return "Day off today" }
    let hour = calendar.component(.hour, from: now)
    let minute = calendar.component(.minute, from: now)
    let minuteOfDay = hour * 60 + minute
    if minuteOfDay < settings.startHour * 60 + 5 || minuteOfDay >= settings.endHour * 60 + 15 {
        return "Outside work hours"
    }
    return minute >= 5 && minute < 15 ? "Standing now" : "Sitting now"
}

func slotText(_ slot: Slot) -> String {
    return "\(slot.kind) · \(dayFormatter.string(from: slot.time)), \(clockFormatter.string(from: slot.time))"
}
