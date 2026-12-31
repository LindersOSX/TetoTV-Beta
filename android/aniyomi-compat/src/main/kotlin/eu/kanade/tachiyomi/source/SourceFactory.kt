// Aniyomi 39e9a749590b89b432f04b83725aaa12591371b2; Apache-2.0.
// TetoTV: retain the erased List ABI while permitting API 1.6 base Source results.
// See third_party/aniyomi_compat/README.md for provenance and supported scope.
package eu.kanade.tachiyomi.source

/**
 * A factory for creating sources at runtime.
 */
interface SourceFactory {
    /**
     * Create a new copy of the sources
     * @return The created sources
     */
    fun createSources(): List<Source>
}
