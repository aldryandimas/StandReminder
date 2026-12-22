import Foundation

// Texts live in JSON files in the translations folder (see translations/en-US.json).
// The built-in languages are copied into the app bundle. Users can import more languages.
// StandReminder.swift (the macOS app) has a copy of this code.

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

    /// "system" follows the iPhone's language list, anything else is a language code.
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

/// Copies a picked language file into the app and returns the language, or nil when it is not valid.
func importLanguageFile(from url: URL) -> Language? {
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }

    guard let language = readLanguage(from: url) else { return nil }
    let destination = customLanguageFolder.appendingPathComponent("\(language.code).json")
    try? FileManager.default.createDirectory(at: customLanguageFolder, withIntermediateDirectories: true)
    try? FileManager.default.removeItem(at: destination)
    try? FileManager.default.copyItem(at: url, to: destination)
    localizer.reload()
    return language
}
