package dev.animetv.anime_tv.aniyomi.compat

import eu.kanade.tachiyomi.animesource.model.AnimeFilter

/** Advisory choices exposed by an approved source, never a title/track promise.
 * Runs only in the disposable worker, under the ordinary request deadline.
 * No language inference, reflection, arbitrary toString(), or filter mutation.
 */
object AniyomiAudioSupport {
    fun fromFilters(filters: List<AnimeFilter<*>>): String {
        var sub = false
        var dub = false
        var remaining = 128
        fun label(raw: Any?) {
            if (remaining-- <= 0) return
            val text = when (raw) {
                is String -> raw
                is Enum<*> -> raw.name
                is Pair<*, *> -> raw.first as? String ?: return
                else -> return
            }
            if (text.length > 96 || negative.containsMatchIn(text)) return
            sub = sub || subLabel.containsMatchIn(text)
            dub = dub || dubLabel.containsMatchIn(text)
        }
        fun visit(values: List<*>, depth: Int) {
            if (depth > 3 || remaining <= 0) return
            for (filter in values.take(64)) {
                if (remaining-- <= 0) break
                when (filter) {
                    is AnimeFilter.Select<*> -> filter.values.take(32).forEach(::label)
                    is AnimeFilter.CheckBox -> label(filter.name)
                    is AnimeFilter.TriState -> label(filter.name)
                    is AnimeFilter.Group<*> -> visit(filter.state, depth + 1)
                }
            }
        }
        visit(filters, 0)
        return when {
            sub && dub -> "both"
            sub -> "sub"
            dub -> "dub"
            else -> "notReported"
        }
    }

    private val negative = Regex("\\b(no|not|without|exclude|excluding|unavailable|unsupported|planned|soon|first|last|sem|sin|não|nao|kein|keine|sans)\\b", RegexOption.IGNORE_CASE)
    private val subLabel = Regex("\\b(sub|subs|subbed|subtitled|softsub|hardsub|gersub|legendado|legendada|subtitulado|subtitulada|vostfr)\\b", RegexOption.IGNORE_CASE)
    private val dubLabel = Regex("\\b(dub|dubs|dubbed|gerdub|dublado|dublada|doblado|doblada|dublagem|doblaje|doublé|synchronisiert|doppiato|doppiata)\\b", RegexOption.IGNORE_CASE)
}
