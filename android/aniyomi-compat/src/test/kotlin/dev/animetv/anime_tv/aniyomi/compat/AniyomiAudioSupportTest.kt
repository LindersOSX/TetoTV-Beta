package dev.animetv.anime_tv.aniyomi.compat

import eu.kanade.tachiyomi.animesource.model.AnimeFilter
import org.junit.Assert.assertEquals
import org.junit.Test

class AniyomiAudioSupportTest {
    private fun select(vararg values: String): AnimeFilter<*> =
        object : AnimeFilter.Select<String>("Type", arrayOf(*values)) {}

    @Test fun `explicit choices report Sub Dub or both`() {
        assertEquals("both", AniyomiAudioSupport.fromFilters(listOf(select("All", "Sub", "Dub"))))
        assertEquals("sub", AniyomiAudioSupport.fromFilters(listOf(select("Subbed"))))
        assertEquals("dub", AniyomiAudioSupport.fromFilters(listOf(select("Dubbed"))))
        assertEquals("both", AniyomiAudioSupport.fromFilters(listOf(select("Sub & Dub"))))
        assertEquals("both", AniyomiAudioSupport.fromFilters(listOf(select("Legendado", "Dublado"))))
        assertEquals("both", AniyomiAudioSupport.fromFilters(listOf(select("Subtitulado", "Doblado"))))
        assertEquals("both", AniyomiAudioSupport.fromFilters(listOf(select("GerSub", "GerDub"))))
    }

    @Test fun `nested options and explicit checkboxes are supported without mutation`() {
        val choices = select("Softsub", "Dubbed")
        val nested = object : AnimeFilter.Group<AnimeFilter<*>>("Options", listOf(choices)) {}
        assertEquals("both", AniyomiAudioSupport.fromFilters(listOf(nested)))
        val dubbed = object : AnimeFilter.CheckBox("Include dubbed episodes", false) {}
        assertEquals("dub", AniyomiAudioSupport.fromFilters(listOf(dubbed)))
        assertEquals(false, dubbed.state)
    }

    @Test fun `language genres subtitle labels and negative claims do not guess audio`() {
        for (label in listOf("English", "Japanese", "Spanish", "English subtitles", "No Dub", "Dub first", "Exclude Sub", "Dub unavailable", "Submarine", "Dubhe", "Sem dublagem", "Sin doblaje")) {
            assertEquals(label, "notReported", AniyomiAudioSupport.fromFilters(listOf(select(label))))
        }
        assertEquals("notReported", AniyomiAudioSupport.fromFilters(emptyList()))
    }

    @Test fun `unknown object values are never stringified and lists are bounded`() {
        val opaque = object { override fun toString(): String = error("must not execute toString") }
        val choices = object : AnimeFilter.Select<Any>("Type", arrayOf(opaque)) {}
        assertEquals("notReported", AniyomiAudioSupport.fromFilters(listOf(choices)))
        val late = object : AnimeFilter.Select<String>("Type", Array(40) { if (it == 39) "Dub" else "other" }) {}
        assertEquals("notReported", AniyomiAudioSupport.fromFilters(listOf(late)))
    }
}
