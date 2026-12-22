package local.standreminder

import android.content.Context
import android.os.LocaleList
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.util.Locale

// Texts live in JSON files in the repo's translations folder (see translations/en-US.json),
// which Gradle packages as assets. Users can import more languages, they are saved in filesDir.

class Language(val code: String, val name: String, val fallback: String, val strings: Map<String, String>)

const val LANGUAGE_SYSTEM = "system"
private val BUILT_IN_ORDER = listOf("en-US", "en-GB", "id", "zh-Hans", "ru", "de")
private var cachedLanguages: List<Language>? = null

fun customLanguageFolder(context: Context): File = File(context.filesDir, "translations")

/** Returns null when the text is not a valid language file. */
fun parseLanguage(content: String): Language? {
    try {
        val root = JSONObject(content)
        val name = root.optString("_name")
        val code = root.optString("_locale")
        if (name.isEmpty() || code.isEmpty()) return null
        // The code becomes a file name, so only allow letters, digits and dashes.
        if (!Regex("^[A-Za-z0-9-]+$").matches(code)) return null
        val strings = mutableMapOf<String, String>()
        for (key in root.keys()) {
            val value = root.get(key)
            if (value is String) strings[key] = value
        }
        return Language(code, name, root.optString("_fallback", "en-US"), strings)
    } catch (error: JSONException) {
        return null
    }
}

/** Bundled languages first, then imported ones (an imported file replaces a bundled one with the same code). */
fun languages(context: Context): List<Language> {
    val cached = cachedLanguages
    if (cached != null) return cached

    val byCode = mutableMapOf<String, Language>()
    for (fileName in context.assets.list("") ?: emptyArray()) {
        if (!fileName.endsWith(".json")) continue
        val content = context.assets.open(fileName).bufferedReader().use { it.readText() }
        val language = parseLanguage(content)
        if (language != null) byCode[language.code] = language
    }
    for (file in customLanguageFolder(context).listFiles() ?: emptyArray()) {
        if (file.extension != "json") continue
        val language = parseLanguage(file.readText())
        if (language != null) byCode[language.code] = language
    }

    val builtIn = BUILT_IN_ORDER.mapNotNull { byCode[it] }
    val imported = byCode.values.filter { it.code !in BUILT_IN_ORDER }.sortedBy { it.name }
    val all = builtIn + imported
    cachedLanguages = all
    return all
}

fun saveCustomLanguage(context: Context, language: Language, content: String) {
    val folder = customLanguageFolder(context)
    folder.mkdirs()
    File(folder, "${language.code}.json").writeText(content)
    cachedLanguages = null
}

fun currentLanguage(context: Context): Language {
    val all = languages(context)
    val setting = Settings(context).language
    val chosen = all.firstOrNull { it.code == setting }
    if (setting != LANGUAGE_SYSTEM && chosen != null) return chosen
    return languageForSystem(all)
}

private fun languageForSystem(all: List<Language>): Language {
    val preferred = LocaleList.getDefault()
    for (index in 0 until preferred.size()) {
        val match = languageMatching(all, preferred[index].toLanguageTag())
        if (match != null) return match
    }
    return all.firstOrNull { it.code == "en-US" } ?: all.firstOrNull() ?: Language("en-US", "English (US)", "en-US", emptyMap())
}

/** "de-DE" matches "de", "en-GB" matches "en-GB", "en-AU" matches the first English language. */
private fun languageMatching(all: List<Language>, tag: String): Language? {
    val lowered = tag.lowercase()
    for (language in all) {
        val code = language.code.lowercase()
        if (lowered == code || lowered.startsWith("$code-")) return language
    }
    val base = lowered.substringBefore("-")
    return all.firstOrNull { it.code.lowercase().substringBefore("-") == base }
}

fun t(context: Context, key: String, vararg values: Pair<String, String>): String {
    var result = lookUp(context, key)
    for ((name, value) in values) {
        result = result.replace("{$name}", value)
    }
    return result
}

private fun lookUp(context: Context, key: String): String {
    val chosen = currentLanguage(context)
    val all = languages(context)
    val inChosen = chosen.strings[key]
    if (inChosen != null) return inChosen
    val inFallback = all.firstOrNull { it.code == chosen.fallback }?.strings?.get(key)
    if (inFallback != null) return inFallback
    return all.firstOrNull { it.code == "en-US" }?.strings?.get(key) ?: key
}

fun dateLocale(context: Context): Locale = Locale.forLanguageTag(currentLanguage(context).code)
