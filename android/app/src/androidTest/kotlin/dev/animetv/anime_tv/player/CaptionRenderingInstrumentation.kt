package dev.animetv.anime_tv.player

import android.app.Instrumentation
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.view.View
import androidx.media3.common.text.Cue
import androidx.media3.common.util.UnstableApi

/** Pixel-level checks of the production Media3 renderer; no external media. */
@androidx.annotation.OptIn(UnstableApi::class)
object CaptionRenderingInstrumentation {
    fun run(test: Instrumentation): String {
        test.runOnMainSync {
            val view = TetoCaptionView(test.targetContext)
            fun capture(): IntArray {
                view.measure(View.MeasureSpec.makeMeasureSpec(1280, View.MeasureSpec.EXACTLY),
                    View.MeasureSpec.makeMeasureSpec(720, View.MeasureSpec.EXACTLY))
                view.layout(0, 0, 1280, 720)
                val bitmap = Bitmap.createBitmap(1280, 720, Bitmap.Config.ARGB_8888)
                view.draw(Canvas(bitmap))
                val pixels = IntArray(1280 * 720)
                bitmap.getPixels(pixels, 0, 1280, 0, 0, 1280, 720)
                bitmap.recycle()
                return pixels
            }
            fun render(width: Double, size: Double = 34.0, text: CharSequence = "Caption Studio test"): IntArray {
                view.configure(mapOf(
                    "subtitleSize" to size, "subtitlePosition" to 90,
                    "subtitleColor" to Color.WHITE, "subtitleBackground" to 0xff000044,
                    "subtitleOutlineColor" to Color.RED, "subtitleOutlineWidth" to width,
                ))
                view.setCues(listOf(Cue.Builder().setText(text).build()))
                return capture()
            }
            fun reds(pixels: IntArray) = pixels.count { Color.red(it) > 150 && Color.green(it) < 80 && Color.blue(it) < 80 && Color.alpha(it) > 100 }
            fun whites(pixels: IntArray) = pixels.count { Color.red(it) > 200 && Color.green(it) > 200 && Color.blue(it) > 200 }
            val off = render(0.0)
            val thin = render(2.0)
            val thick = render(6.0)
            check(reds(off) == 0) { "Outline Off still drew an edge" }
            check(reds(thin) > 0 && reds(thick) > reds(thin) * 1.3) { "Thickness did not change rendered pixels" }
            check(whites(thick) > 0) { "Outline replaced the foreground fill" }
            check(thick.any { Color.blue(it) == 68 && Color.red(it) == 0 }) { "Caption background was lost" }
            val small = render(2.0, 12.0)
            check(whites(small) < whites(thin) * .6) { "12-point captions did not shrink" }
            val green = SpannableString("Styled green caption").apply {
                setSpan(ForegroundColorSpan(Color.GREEN), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
            check(render(4.0, text = green).any { Color.green(it) > 200 && Color.red(it) < 80 }) { "Embedded color was lost" }
            val positionedCue = Cue.Builder().setText("Caption position test")
                .setLine(.35f, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_MIDDLE).build()
            fun positioned(percent: Int, anchor: String, enabled: Boolean = true): IntArray {
                view.configure(mapOf(
                    "subtitleSize" to 34, "subtitleColor" to Color.WHITE,
                    "subtitleOutlineWidth" to 0, "subtitleOverridePosition" to enabled,
                    "subtitlePosition" to percent, "subtitleVerticalAnchor" to anchor,
                ))
                view.setCues(listOf(positionedCue))
                return capture()
            }
            fun captionY(pixels: IntArray): Double {
                val ys = pixels.indices.filter { Color.alpha(pixels[it]) > 100 }.map { it / 1280 }
                check(ys.isNotEmpty()) { "Positioned caption disappeared" }
                return (ys.min() + ys.max()) / 2.0
            }
            val original = positioned(100, "bottom", enabled = false)
            val top = captionY(positioned(5, "top"))
            val center = captionY(positioned(50, "center"))
            val bottom = captionY(positioned(95, "bottom"))
            check(top in 30.0..150.0 && center in 300.0..420.0 && bottom in 570.0..690.0) {
                "Caption anchors did not render at the requested locations: $top/$center/$bottom"
            }
            check(captionY(positioned(82, "bottom")) < bottom - 50) { "Raised caption did not move up" }
            check(original.contentEquals(positioned(100, "bottom", enabled = false))) {
                "Original did not restore the authored cue after repositioning"
            }
            // Positioning is deliberately text-only: image captions keep authored geometry.
            positioned(5, "top")
            val image = Bitmap.createBitmap(16, 16, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.MAGENTA) }
            view.setCues(listOf(Cue.Builder().setBitmap(image)
                .setPosition(.5f).setPositionAnchor(Cue.ANCHOR_TYPE_MIDDLE)
                .setLine(.5f, Cue.LINE_TYPE_FRACTION).setLineAnchor(Cue.ANCHOR_TYPE_MIDDLE)
                .setSize(.1f).build()))
            val bitmapCue = capture()
            check(bitmapCue.any { it == Color.MAGENTA } && reds(bitmapCue) == 0) { "Bitmap caption was lost or restyled" }
            check(captionY(bitmapCue) in 300.0..420.0) { "Text positioning moved a bitmap caption" }
            view.setCues(emptyList())
            image.recycle()
            check(capture().all { Color.alpha(it) == 0 }) { "Cleared captions stayed visible" }
        }
        return "PASS: native caption outline Off/color/thickness, size, background, styled foreground, top/center/bottom/custom positions, original restoration, bitmap captions and cue clearing"
    }
}
