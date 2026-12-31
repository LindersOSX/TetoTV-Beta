package dev.animetv.anime_tv.player

import android.content.Context
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.TextPaint
import android.text.style.CharacterStyle
import android.widget.FrameLayout
import androidx.media3.common.text.Cue
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.CaptionStyleCompat
import androidx.media3.ui.SubtitleView

/** Retains Media3 cue layout/bitmap support without relying on its fixed 2dp edge.
 * A draw-only span adjusts Media3's outline pass. It does not replace
 * text measurement, bidi, wrapping, or positioning. Authored text styles are
 * preserved unless the user deliberately customizes Caption Studio appearance.
 */
@androidx.annotation.OptIn(UnstableApi::class)
internal class TetoCaptionView(context: Context) : FrameLayout(context) {
    private val subtitles = SubtitleView(context)
    private var cues: List<Cue> = emptyList()
    private var outlineWidth = 2.5f
    private var outlineColor = Color.BLACK
    private var overrideStyles = false
    private var overridePosition = false
    private var verticalPosition = .95f
    private var verticalAnchor = Cue.ANCHOR_TYPE_END

    init {
        isFocusable = false
        isClickable = false
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        addView(subtitles, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
    }

    fun setCues(value: List<Cue>) {
        cues = value
        updateOutline()
    }

    fun configure(options: Map<String, Any?>) {
        outlineWidth = (options["subtitleOutlineWidth"] as? Number)?.toFloat() ?: 2.5f
        outlineColor = (options["subtitleOutlineColor"] as? Number)?.toInt() ?: Color.BLACK
        val typeface = if (options["subtitleBold"] == true) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        val position = (options["subtitlePosition"] as? Number)?.toFloat() ?: 92f
        val size = (options["subtitleSize"] as? Number)?.toFloat() ?: 34f
        overrideStyles = options["subtitleOverrideStyles"] == true
        overridePosition = options["subtitleOverridePosition"] == true
        verticalPosition = (position / 100f).coerceIn(.05f, .95f)
        verticalAnchor = when (options["subtitleVerticalAnchor"]) {
            "top" -> Cue.ANCHOR_TYPE_START
            "center" -> Cue.ANCHOR_TYPE_MIDDLE
            else -> Cue.ANCHOR_TYPE_END
        }
        subtitles.setApplyEmbeddedStyles(true)
        subtitles.setFixedTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, size)
        subtitles.setBottomPaddingFraction(((100f - position) / 100f).coerceIn(0f, .9f))
        subtitles.setStyle(CaptionStyleCompat(
            (options["subtitleColor"] as? Number)?.toInt() ?: Color.WHITE,
            (options["subtitleBackground"] as? Number)?.toInt() ?: Color.TRANSPARENT,
            Color.TRANSPARENT,
            if (outlineWidth > 0f) CaptionStyleCompat.EDGE_TYPE_OUTLINE else CaptionStyleCompat.EDGE_TYPE_NONE,
            outlineColor, typeface,
        ))
        updateOutline()
    }

    private fun updateOutline() {
        subtitles.setCues(cues.map { cue ->
            // Bitmap/PGS captions cannot have their baked-in lettering restyled.
            val text = cue.text ?: return@map cue
            if (cue.bitmap != null || text.isEmpty()) return@map cue
            // Apply a deliberate studio style before our draw-only span. Asking
            // SubtitleView to strip all spans afterward would strip that span too.
            val styled = SpannableStringBuilder(if (overrideStyles) text.toString() else text)
            val builder = cue.buildUpon()
            if (overridePosition) {
                builder.setLine(verticalPosition, Cue.LINE_TYPE_FRACTION)
                    .setLineAnchor(verticalAnchor)
                    .setVerticalType(Cue.TYPE_UNSET)
            }
            if (overrideStyles) {
                builder.clearWindowColor().setTextSize(Cue.DIMEN_UNSET, Cue.TYPE_UNSET)
            }
            if (outlineWidth <= 0f) return@map builder.setText(styled).build()
            styled.setSpan(
                CaptionOutlineSpan(outlineWidth * resources.displayMetrics.density),
                0, styled.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
            )
            builder.setText(styled).build()
        })
    }
}

/** Changes drawing only: the fill and outline keep identical glyph metrics. */
internal class CaptionOutlineSpan(private val widthPx: Float) : CharacterStyle() {
    override fun updateDrawState(paint: TextPaint) {
        // SubtitlePainter draws the edge with FILL_AND_STROKE, then the
        // original styled foreground with FILL. Never change the latter.
        if (paint.style == Paint.Style.FILL_AND_STROKE) {
            paint.strokeJoin = Paint.Join.ROUND
            paint.strokeWidth = widthPx
        }
    }
}
